import Foundation

enum RelativeAge {
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Parses Prowlarr's ISO-8601 `publishDate` (with or without fractional seconds).
    static func parse(_ string: String) -> Date? {
        var s = string.trimmingCharacters(in: .whitespaces)
        if let range = s.range(of: #"\.\d+"#, options: .regularExpression) {
            s.removeSubrange(range)
        }
        if let d = isoFormatter.date(from: s) { return d }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: s)
    }

    /// "just now", "5 min ago", "2 hrs ago", "1 day ago", "3 mos ago", "2 yrs ago"
    static func string(from date: Date, now: Date = Date()) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 0 { return "just now" }
        if seconds < 60 { return seconds < 10 ? "just now" : "\(seconds) sec ago" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) min ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) \(hours == 1 ? "hr" : "hrs") ago" }
        let days = hours / 24
        if days < 30 { return "\(days) \(days == 1 ? "day" : "days") ago" }
        let months = days / 30
        if months < 12 { return "\(months) \(months == 1 ? "mo" : "mos") ago" }
        let years = days / 365
        return "\(years) \(years == 1 ? "yr" : "yrs") ago"
    }

    static func string(fromPublishDate raw: String, now: Date = Date()) -> String? {
        guard let date = parse(raw) else { return nil }
        return string(from: date, now: now)
    }
}
