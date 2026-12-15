import ChalkKit
import CryptoKit
import Foundation
import Observation
import Security
import SwiftData

/// Two-way sync with chalk-server (ARCHITECTURE.md section 6).
///
/// The outbox is derived rather than recorded: every record's fields are hashed, and a
/// record whose hash differs from the one last sent or received is pushed. Nothing a view
/// changes can be missed, and an interrupted sync simply runs again. Each push carries the
/// revision the phone last saw, so the server can settle conflicts by ownership; its answer
/// (applied, merged, or the server's copy) is written straight back. Then everything newer
/// than the cursor is pulled.
///
/// Empty fields don't count toward the hash, so a field this build has and an older one
/// didn't never makes a record look edited. When the fields this build sends change (an
/// update), records unchanged since the last sync take the new hash without being sent,
/// and everything is pulled again so the new fields fill in from the server
/// (`catchUpAfterUpdate`). Without both, an older build's pull drops fields it doesn't know,
/// and the update pushes them back empty (FIELD_NOTES.md, 15 December 2026).
@Observable
@MainActor
final class SyncEngine {
    static let shared = SyncEngine()

    enum Phase: Equatable { case idle, syncing }

    private(set) var phase: Phase = .idle
    private(set) var lastSyncAt: Date?
    private(set) var lastError: String?
    private(set) var lastSummary: String?

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var state = SyncState.load()
    /// Records by entity and id for the length of one sync, so applying a page is not a scan per record.
    @ObservationIgnored private var cache: [String: [UUID: any PersistentModel]] = [:]

    func configure(_ container: ModelContainer) {
        self.container = container
        lastSyncAt = state.lastSyncAt
    }

    var isConfigured: Bool { SyncSettings.url != nil && SyncSettings.token != nil }

    /// Runs one push then pull. Safe to call often; overlapping calls are skipped.
    func sync() async {
        guard phase == .idle, let container, let url = SyncSettings.url, let token = SyncSettings.token else { return }
        #if DEBUG
        // Made-up history must never reach the real server. Delete the app to clear it.
        if DemoHistory.isPresent {
            lastError = "This device holds demo history, so it doesn't sync. Delete the app to clear it."
            return
        }
        #endif
        phase = .syncing
        defer { phase = .idle }
        let context = container.mainContext
        let client = SyncClient(base: url, token: token)
        cache = [:]
        defer { cache = [:] }
        do {
            try await joinIfFirstSync(context, client)
            catchUpAfterUpdate(context)
            let pushed = try await push(context, client)
            let pulled = try await pull(context, client)
            dedupeScheduled(context)
            try context.save()
            state.lastSyncAt = .now
            state.save()
            lastSyncAt = state.lastSyncAt
            lastError = nil
            lastSummary = "Sent \(pushed), received \(pulled)."
        } catch {
            try? context.save()
            state.save()
            lastError = (error as? SyncError)?.message ?? error.localizedDescription
        }
    }

    /// Forgets what has been sent, so the next sync pushes everything and pulls from the start.
    /// For a new or reset server.
    func resetState() {
        state = SyncState()
        state.save()
        lastSyncAt = nil
    }

    // MARK: First sync

    /// A fresh install seeds its own plan and library. When it first meets a server that
    /// already has a plan, and nothing has been logged on this device, the seed is thrown
    /// away and the server's data is pulled instead, so a second device joins rather than
    /// duplicating everything.
    private func joinIfFirstSync(_ context: ModelContext, _ client: SyncClient) async throws {
        guard state.cursor == 0, state.hashes.isEmpty else { return }
        let hasHistory = ((try? context.fetchCount(FetchDescriptor<WorkoutLog>())) ?? 0) > 0
        guard !hasHistory else { return }
        var since = 0
        var serverHasPlan = false
        repeat {
            let page = try await client.pull(since: since)
            serverHasPlan = page.records.contains { ($0["entity"] as? String) == Plan.entity && $0["deletedAt"] is NSNull }
            if serverHasPlan || !page.more || page.records.isEmpty { break }
            since = page.cursor
        } while true
        guard serverHasPlan else { return }
        for type in SyncTypes.all { discardUnsynced(type, context: context) }
        try context.save()
    }

    private func discardUnsynced<T: Syncable>(_ type: T.Type, context: ModelContext) {
        for record in (try? context.fetch(FetchDescriptor<T>())) ?? [] where record.rev == nil {
            context.delete(record)
        }
    }

    // MARK: After an update

    /// The field names this build sends for each entity. A change means the app was updated
    /// to one that sends more (or fewer) fields than the build that last synced.
    static var fieldNames: String {
        func names<T: Syncable>(_ type: T.Type) -> String {
            "\(T.entity):" + wireFields(T.make(id: UUID())).keys.sorted().joined(separator: ",")
        }
        return hash(["names": SyncTypes.all.map { names($0) }.joined(separator: ";")])
    }

    /// After an update, takes every record that hasn't changed here since the last sync as
    /// already sent, under this build's hash, and pulls from the start so fields an older build
    /// dropped come back from the server. Records changed since the last sync, and records the
    /// server has never had, are still sent.
    private func catchUpAfterUpdate(_ context: ModelContext) {
        let current = Self.fieldNames
        guard state.fieldNames != current else { return }
        defer { state.fieldNames = current }
        guard state.cursor > 0 || !state.hashes.isEmpty else { return }
        for type in SyncTypes.all { rebaseline(type, context: context) }
        state.cursor = 0
    }

    private func rebaseline<T: Syncable>(_ type: T.Type, context: ModelContext) {
        for record in (try? context.fetch(FetchDescriptor<T>())) ?? [] {
            let key = "\(T.entity):\(record.id.uuidString)"
            guard state.hashes[key] != nil else { continue }
            if let last = state.lastSyncAt, record.updatedAt > last { continue }
            state.hashes[key] = Self.hash(Self.wireFields(record))
        }
    }

    static func wireFields<T: Syncable>(_ record: T) -> [String: Any] {
        var fields = record.encode()
        fields["updatedAt"] = Wire.string(record.updatedAt)
        fields["deletedAt"] = Wire.any(record.deletedAt)
        return fields
    }

    // MARK: Push

    private func push(_ context: ModelContext, _ client: SyncClient) async throws -> Int {
        var mutations: [[String: Any]] = []
        for type in SyncTypes.all {
            collect(type, context: context, into: &mutations)
        }
        guard !mutations.isEmpty else { return 0 }
        var sent = 0
        for batch in stride(from: 0, to: mutations.count, by: 400).map({ Array(mutations[$0..<min($0 + 400, mutations.count)]) }) {
            let results = try await client.push(batch)
            for result in results {
                guard let record = result["record"] as? [String: Any] else { continue }
                apply(record: record, context: context)
            }
            // Records the server rejected keep their old hash and are retried next time.
            sent += results.filter { ($0["status"] as? String) != "rejected" }.count
        }
        return sent
    }

    private func collect<T: Syncable>(_ type: T.Type, context: ModelContext, into mutations: inout [[String: Any]]) {
        let records = (try? context.fetch(FetchDescriptor<T>())) ?? []
        for record in records {
            let fields = Self.wireFields(record)
            let hash = Self.hash(fields)
            let key = "\(T.entity):\(record.id.uuidString)"
            guard state.hashes[key] != hash else { continue }
            mutations.append([
                "mutationId": "\(key):\(hash.prefix(20))",
                "entity": T.entity,
                "id": record.id.uuidString,
                "baseRev": Wire.any(record.rev),
                "updatedAt": Wire.string(record.updatedAt),
                "data": fields
            ])
        }
    }

    // MARK: Pull

    private func pull(_ context: ModelContext, _ client: SyncClient) async throws -> Int {
        var count = 0
        var more = true
        while more {
            let page = try await client.pull(since: state.cursor)
            for record in page.records { apply(record: record, context: context) }
            count += page.records.count
            state.cursor = max(state.cursor, page.cursor)
            more = page.more && !page.records.isEmpty
            try context.save()
            state.save()
        }
        return count
    }

    // MARK: Apply

    /// Writes a server record into the store and remembers its hash, so it is not sent back.
    private func apply(record: [String: Any], context: ModelContext) {
        guard let entity = record["entity"] as? String, let type = SyncTypes.type(named: entity) else { return }
        applyTyped(type, record: record, context: context)
    }

    private func applyTyped<T: Syncable>(_ type: T.Type, record: [String: Any], context: ModelContext) {
        guard let idString = record["id"] as? String, let id = UUID(uuidString: idString),
              let data = record["data"] as? [String: Any] else { return }
        if cache[T.entity] == nil {
            cache[T.entity] = Dictionary(((try? context.fetch(FetchDescriptor<T>())) ?? []).map { ($0.id, $0 as any PersistentModel) },
                                         uniquingKeysWith: { a, _ in a })
        }
        let model = (cache[T.entity]?[id] as? T) ?? {
            let m = T.make(id: id)
            context.insert(m)
            cache[T.entity]?[id] = m
            return m
        }()
        let fields = Fields(raw: data)
        model.apply(fields)
        model.rev = (record["rev"] as? NSNumber)?.intValue
        if let updated = (record["updatedAt"] as? String).flatMap(Wire.date) { model.updatedAt = updated }
        model.deletedAt = (record["deletedAt"] as? String).flatMap(Wire.date)

        state.hashes["\(T.entity):\(id.uuidString)"] = Self.hash(Self.wireFields(model))
    }

    /// The phone and Claude can each create the entry for a template session on a day before
    /// seeing the other's. Ids are shared from Phase 3, but older entries had random ids: keep
    /// the one the server knows, carry over anything the phone recorded, and retire the other.
    private func dedupeScheduled(_ context: ModelContext) {
        let all = ((try? context.fetch(FetchDescriptor<ScheduledSession>())) ?? []).filter { $0.deletedAt == nil && $0.originRaw != SessionOrigin.engine.rawValue }
        let groups = Dictionary(grouping: all) { "\($0.plannedSessionId.uuidString)|\($0.date.timeIntervalSince1970)" }
        for (_, group) in groups where group.count > 1 {
            let keep = group.first { $0.rev != nil } ?? group[0]
            for extra in group where extra.id != keep.id {
                if keep.status == .planned, extra.status != .planned { keep.status = extra.status }
                if keep.startAt == nil, let start = extra.startAt { keep.startAt = start; keep.endAt = extra.endAt }
                // Workouts and events pointing at the retired entry follow the kept one.
                let extraId = extra.id
                for log in (try? context.fetch(FetchDescriptor<WorkoutLog>(predicate: #Predicate { $0.scheduledSessionId == extraId }))) ?? [] {
                    log.scheduledSessionId = keep.id
                    log.updatedAt = .now
                }
                for event in (try? context.fetch(FetchDescriptor<AdaptationEvent>(predicate: #Predicate { $0.scheduledSessionId == extraId }))) ?? [] {
                    event.scheduledSessionId = keep.id
                    event.updatedAt = .now
                }
                extra.deletedAt = .now
                extra.updatedAt = .now
            }
            keep.updatedAt = .now
        }
    }

    /// Empty fields are left out, so a record hashes the same whether a field is empty or
    /// unknown to the build that encoded it.
    static func hash(_ fields: [String: Any]) -> String {
        let present = fields.filter { !($0.value is NSNull) }
        let data = (try? JSONSerialization.data(withJSONObject: present, options: [.sortedKeys])) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - State on disk

/// What was last sent and received. Kept beside the store, outside SwiftData, so sync
/// bookkeeping never touches the schema.
struct SyncState: Codable {
    var cursor = 0
    var hashes: [String: String] = [:]
    var lastSyncAt: Date?
    /// `SyncEngine.fieldNames` as of the last sync; nil before the update that added it.
    var fieldNames: String?

    static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("chalk-sync-state.json")
    }

    static func load() -> SyncState {
        (try? JSONDecoder().decode(SyncState.self, from: Data(contentsOf: url))) ?? SyncState()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { try? data.write(to: Self.url, options: .atomic) }
    }
}

// MARK: - Server address and token

enum SyncSettings {
    private static let urlKey = "ChalkServerURL"
    private static let account = "chalk-device-token"

    static var url: URL? {
        get { UserDefaults.standard.string(forKey: urlKey).flatMap(URL.init(string:)) }
        set { UserDefaults.standard.set(newValue?.absoluteString, forKey: urlKey) }
    }

    /// In the Keychain, this device only.
    static var token: String? {
        get {
            let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account,
                                        kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
            var out: AnyObject?
            guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
            SecItemDelete(base as CFDictionary)
            guard let newValue, !newValue.isEmpty else { return }
            var add = base
            add[kSecValueData as String] = Data(newValue.utf8)
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

// MARK: - HTTP

struct SyncError: Error {
    let message: String
}

/// Main-actor isolated: it only ever runs from the engine, and the JSON it passes around is
/// plain dictionaries. The network waits suspend rather than block.
@MainActor
struct SyncClient {
    let base: URL
    let token: String

    struct Page {
        let records: [[String: Any]]
        let cursor: Int
        let more: Bool
    }

    func pull(since: Int) async throws -> Page {
        var components = URLComponents(url: base.appendingPathComponent("api/sync"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "since", value: String(since)), URLQueryItem(name: "limit", value: "500")]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let json = try await send(request)
        return Page(records: json["records"] as? [[String: Any]] ?? [], cursor: (json["cursor"] as? NSNumber)?.intValue ?? since,
                    more: (json["more"] as? NSNumber)?.boolValue ?? false)
    }

    func push(_ mutations: [[String: Any]]) async throws -> [[String: Any]] {
        var request = URLRequest(url: base.appendingPathComponent("api/sync"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["mutations": mutations])
        return try await send(request)["results"] as? [[String: Any]] ?? []
    }

    // MARK: Whoop and Strava, connected on the server

    func integrations() async throws -> [IntegrationStatus] {
        try await IntegrationStatus.list(from: send(request("api/integrations")))
    }

    /// A one-time sign-in link to open in Safari.
    func link(_ provider: String) async throws -> URL {
        let json = try await send(request("api/integrations/\(provider)/link", method: "POST"))
        guard let url = (json["url"] as? String).flatMap(URL.init(string:)) else { throw SyncError(message: "The server sent no sign-in link.") }
        return url
    }

    func disconnect(_ provider: String) async throws -> [IntegrationStatus] {
        try await IntegrationStatus.list(from: send(request("api/integrations/\(provider)", method: "DELETE")))
    }

    func importNow() async throws {
        var r = request("api/integrations/poll", method: "POST")
        r.timeoutInterval = 120
        _ = try await send(r, timeout: 120)
    }

    private func request(_ path: String, method: String = "GET") -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func send(_ request: URLRequest, timeout: TimeInterval = 20) async throws -> [String: Any] {
        var request = request
        request.timeoutInterval = timeout
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            throw SyncError(message: error.code == .notConnectedToInternet || error.code == .cannotFindHost || error.code == .timedOut
                            ? "Can't reach the server. Check that Tailscale is on."
                            : error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            throw SyncError(message: status == 401 ? "The server didn't accept the device token." : (json["error"] as? String ?? "Server error \(status)."))
        }
        return json
    }
}

/// Whoop or Strava as the server reports it.
struct IntegrationStatus: Identifiable, Equatable {
    let provider: String
    let name: String
    let configured: Bool
    let connected: Bool
    let athlete: String?
    let lastSuccessAt: Date?
    let lastError: String?
    let redirectUri: String
    var id: String { provider }

    static func list(from json: [String: Any]) -> [IntegrationStatus] {
        (json["integrations"] as? [[String: Any]] ?? []).map { i in
            IntegrationStatus(provider: i["provider"] as? String ?? "", name: i["name"] as? String ?? "",
                              configured: i["configured"] as? Bool ?? false, connected: i["connected"] as? Bool ?? false,
                              athlete: i["athlete"] as? String, lastSuccessAt: (i["lastSuccessAt"] as? String).flatMap(Wire.date),
                              lastError: i["lastError"] as? String, redirectUri: i["redirectUri"] as? String ?? "")
        }
    }
}
