import Foundation

enum Format {
    // The API sends calendar dates as "YYYY-MM-DD" with no time zone.
    // Parsed and shown in GMT, so the day never shifts with the phone's time zone.
    static func calendarDate(_ iso: String) -> Date? {
        try? Date(iso, strategy: .iso8601.year().month().day())
    }

    static func day(_ iso: String) -> String {
        guard let date = calendarDate(iso) else { return iso }
        return date.formatted(gmt(.dateTime.month(.abbreviated).day().year()))
    }

    static func monthYear(_ iso: String) -> String? {
        calendarDate(iso)?.formatted(gmt(.dateTime.month(.abbreviated).year()))
    }

    // Timeline times are midnight UTC, so they're shown in GMT like calendar dates.
    static func day(_ date: Date) -> String {
        date.formatted(gmt(.dateTime.month(.abbreviated).day().year()))
    }

    private static func gmt(_ style: Date.FormatStyle) -> Date.FormatStyle {
        var style = style
        style.timeZone = .gmt
        return style
    }

    // The day as the person sees it on their phone, for sending as "YYYY-MM-DD".
    static func isoDay(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // A "YYYY-MM-DD" date as midnight on the phone, for a DatePicker to edit.
    static func localDate(_ iso: String, calendar: Calendar = .current) -> Date? {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func miles(_ value: Int) -> String {
        "\(value.formatted()) mi"
    }

    // Money arrives as a decimal string, like "49.99".
    static func money(_ amount: String) -> String {
        guard let value = Decimal(string: amount) else { return amount }
        return value.formatted(.currency(code: "USD"))
    }

    static func dollars(_ value: Decimal) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    static func sum(_ amounts: [String?]) -> Decimal {
        amounts.compactMap { $0.flatMap { Decimal(string: $0) } }.reduce(0, +)
    }
}
