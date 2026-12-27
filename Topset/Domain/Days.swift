import Foundation

/// Days as the phone's own calendar and time zone see them, in weeks that start on Monday.
///
/// Everything that turns a moment into a day goes through here. Dates are stored as moments, so 9 PM in Toronto
/// is already the next day in UTC, which is what some formatters use unless told otherwise.
enum Days {
    /// "2026-12-25", for file names.
    static func stamp(_ date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// "Friday, December 25"
    static func long(_ date: Date, calendar: Calendar = .current) -> String {
        date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).month(.wide).day())
    }

    /// "Friday, December 25, 2026 at 9:03 PM"
    static func full(_ date: Date, calendar: Calendar = .current) -> String {
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style.weekday(.wide).month(.wide).day().year()) + " at " + date.formatted(style.hour().minute())
    }

    /// "Today", "Yesterday" or "3 days ago", counting midnights rather than hours.
    static func ago(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return days <= 0 ? "Today" : days == 1 ? "Yesterday" : "\(days) days ago"
    }

    /// "Last: yesterday" or "Not done yet", for one of your days.
    static func last(_ date: Date?, now: Date = .now, calendar: Calendar = .current) -> String {
        date.map { "Last: " + ago($0, now: now, calendar: calendar).lowercased() } ?? "Not done yet"
    }

    /// Midnight on Monday, whatever day the phone's region starts its weeks on.
    static func weekStart(of date: Date, calendar: Calendar = .current) -> Date {
        var calendar = calendar
        calendar.firstWeekday = 2
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// "This week", "Last week", or its dates.
    static func weekTitle(_ start: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let current = weekStart(of: now, calendar: calendar)
        if start == current { return "This week" }
        if start == calendar.date(byAdding: .weekOfYear, value: -1, to: current) { return "Last week" }
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        var style = Date.IntervalFormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated)
        if !calendar.isDate(start, equalTo: now, toGranularity: .year) { style = style.year() }
        return (start..<end).formatted(style)
    }
}
