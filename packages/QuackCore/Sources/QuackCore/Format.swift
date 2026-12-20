import Foundation

public enum QuackFormat {
    private static func formatter(_ format: String, timeZone: TimeZone = .current) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = format
        return f
    }

    public static func time(_ d: Date) -> String { formatter("HH:mm").string(from: d) }

    public static func dayMonth(_ d: Date) -> String { formatter("d MMM").string(from: d) }

    public static func dayMonthYear(_ d: Date) -> String { formatter("d MMMM yyyy").string(from: d) }

    public static func weekdayShort(_ d: Date) -> String { formatter("EEE").string(from: d) }

    /// "2024-05-01T07:30:00Z" (Strava), with or without fractions.
    public static func parseISO(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }

    /// "1.234 km", "12,3 km".
    public static func km(_ v: Double) -> String {
        let n = NumberFormatter()
        n.locale = Locale(identifier: "it_IT")
        n.numberStyle = .decimal
        n.maximumFractionDigits = v >= 100 ? 0 : 1
        n.minimumFractionDigits = 0
        return (n.string(from: NSNumber(value: v)) ?? String(format: "%.1f", v)) + " km"
    }

    /// "3 ore fa", "ieri", "2 giorni fa".
    public static func ago(_ d: Date, now: Date) -> String {
        let s = now.timeIntervalSince(d)
        if s < 60 * 60 { return s < 120 ? "adesso" : "\(Int(s / 60)) minuti fa" }
        if s < 24 * 3600 { let h = Int(s / 3600); return h == 1 ? "un'ora fa" : "\(h) ore fa" }
        let days = Int(s / 86_400)
        return days == 1 ? "ieri" : "\(days) giorni fa"
    }
}
