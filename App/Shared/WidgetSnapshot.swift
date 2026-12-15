import Foundation

/// What the widgets show, written by the app into the App Group whenever Today
/// refreshes. The widgets never open the SwiftData store; they read this file, which
/// covers today and the next six days so they can roll over at midnight on their own.
/// See docs/DECISIONS.md, Phase 5.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// A session still to do.
        case session
        /// Today's session is logged.
        case done
        /// Nothing planned.
        case rest
    }

    struct Day: Codable, Equatable, Sendable {
        /// Start of the local day.
        var date: Date
        var kind: Kind
        var name: String
        var detail: String
        /// The clock time Claude booked, if any.
        var startAt: Date?
        var minutes: Int
        var place: String
        /// First sentence of today's adjustment, such as "Eased back a little."
        var note: String?
        /// Up to three exercises, in order.
        var exercises: [String]
        /// The session kind's raw value ("lift", "climb", "swim", "prehab", "minimum").
        /// Optional so snapshots written before it existed still load.
        var session: String? = nil
    }

    struct Recovery: Codable, Equatable, Sendable {
        /// Start of the day the reading belongs to.
        var date: Date
        var score: Int
        /// "green", "yellow" or "red".
        var band: String
        var source: String
    }

    /// Chip's state from one moment until the next, written as if the app is never opened
    /// again: the mood worsens through an unanswered day and the count falls at 4 am. The app
    /// rewrites them whenever something is logged (Phase 11, Track B).
    struct Moment: Codable, Equatable, Sendable {
        var at: Date
        /// A `ChipMood` raw value.
        var mood: String
        var count: Int
        /// Chip speaking.
        var line: String

        var chipMood: ChipMood { ChipMood(rawValue: mood) ?? .ready }
    }

    var generatedAt: Date
    var recovery: Recovery?
    var days: [Day]
    /// Optional so snapshots written before the streak reached the widget still load.
    var moments: [Moment]? = nil

    static let appGroup = "group.co.connor.chalk"
    static let widgetKind = "co.connor.chalk.today"
    static let recoveryKind = "co.connor.chalk.recovery"
    static let streakKind = "co.connor.chalk.streak"

    private static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("widget.json")
    }

    static func load() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    /// Writes the snapshot. Returns false when nothing but the time it was made changed,
    /// so the caller can skip reloading the widgets.
    @discardableResult
    func save() -> Bool {
        guard let url = Self.fileURL else { return false }
        if var old = Self.load() {
            old.generatedAt = generatedAt
            if old == self { return false }
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(self) else { return false }
        try? data.write(to: url, options: .atomic)
        return true
    }

    /// The entry for a given day, if the snapshot reaches that far.
    func day(containing date: Date, calendar: Calendar = .current) -> Day? {
        let start = calendar.startOfDay(for: date)
        return days.first { $0.date == start }
    }

    /// Chip's state at a time: the last moment at or before it.
    func moment(at date: Date) -> Moment? {
        moments?.last { $0.at <= date }
    }

    /// The first session after a day, for "Rest day. Next: ..." lines.
    func next(after date: Date, calendar: Calendar = .current) -> Day? {
        let start = calendar.startOfDay(for: date)
        return days.first { $0.date > start && $0.kind == .session }
    }
}
