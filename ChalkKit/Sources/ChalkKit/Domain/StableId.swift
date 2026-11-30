import Foundation
import CryptoKit

/// Ids the phone and the server derive the same way, so a record both create is one
/// record. Mirrors `scheduledId` in server/src/time.ts; both are checked against
/// shared/vectors/ids.json. (CryptoKit is the one framework beyond Foundation that
/// ChalkKit uses: it is pure computation.)
public enum StableId {
    /// The scheduled entry of a template session on a local day, "yyyy-MM-dd".
    public static func scheduled(plannedSessionId: String, day: String) -> UUID {
        named("scheduled|\(plannedSessionId.uppercased())|\(day)")
    }

    /// A UUID derived from a key, e.g. "source|health|<workout uuid>". Mirrors `stableId`.
    public static func named(_ key: String) -> UUID {
        let digest = Array(SHA256.hash(data: Data(key.utf8)))
        var b = Array(digest.prefix(16))
        b[6] = (b[6] & 0x0f) | 0x50
        b[8] = (b[8] & 0x3f) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    public static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
