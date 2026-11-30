import Foundation

/// Weeks run Monday to Sunday (Settings.weekStartsOn). All functions take the
/// calendar explicitly so tests can pin the time zone.
public enum WeekMath {
    public static func calendar(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        calendar.timeZone = timeZone
        return calendar
    }

    public static func weekStart(for date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: -dayOffset(of: day, calendar: calendar), to: day) ?? day
    }

    /// 0 for Monday through 6 for Sunday.
    public static func dayOffset(of date: Date, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    public static func days(ofWeekStarting start: Date, calendar: Calendar) -> [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// Which week of a repeating plan template a date falls in. Dates before the
    /// plan starts use the first week.
    public static func templateWeekIndex(planStart: Date, date: Date, weekCount: Int, calendar: Calendar) -> Int {
        guard weekCount > 0 else { return 0 }
        let first = weekStart(for: planStart, calendar: calendar)
        let this = weekStart(for: date, calendar: calendar)
        let weeks = calendar.dateComponents([.day], from: first, to: this).day.map { $0 / 7 } ?? 0
        return weeks <= 0 ? 0 : weeks % weekCount
    }
}
