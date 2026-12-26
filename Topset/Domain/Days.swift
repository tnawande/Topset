import Foundation

/// Days and weeks as the phone's own calendar and time zone see them.
enum Days {
    static func weekStart(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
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
