import Foundation

/// Dates in files, written the way the other apps write them: UTC with a spelled out offset.
enum Timestamp {
    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    /// Such as "2026-12-15T13:00:00+00:00". Milliseconds appear only when there are any.
    static func text(_ date: Date) -> String {
        let milliseconds = Int((date.timeIntervalSince1970 * 1_000).rounded())
        let (seconds, fraction) = milliseconds.quotientAndRemainder(dividingBy: 1_000)
        let base = dateAndTime(Date(timeIntervalSince1970: TimeInterval(fraction < 0 ? seconds - 1 : seconds)))
        guard fraction != 0 else { return base + "+00:00" }
        return base + String(format: ".%03d+00:00", fraction < 0 ? fraction + 1_000 : fraction)
    }

    /// Such as "2026-12-15T13:00:00", in UTC and without an offset.
    static func dateAndTime(_ date: Date) -> String {
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0
        )
    }

    /// Such as "2026-12-15", in UTC.
    static func day(_ date: Date) -> String {
        String(dateAndTime(date).prefix(10))
    }

    /// Accepts any number of decimal places, because the other apps write seven of them.
    static func date(_ text: String) -> Date? {
        guard let dot = text.firstIndex(of: ".") else { return ISO8601DateFormatter().date(from: text) }
        let digits = text[text.index(after: dot)...].prefix(while: \.isNumber)
        let whole = String(text[..<dot]) + String(text[digits.endIndex...])
        guard let fraction = Double("0." + digits), let date = ISO8601DateFormatter().date(from: whole) else { return nil }
        return date.addingTimeInterval(fraction)
    }
}
