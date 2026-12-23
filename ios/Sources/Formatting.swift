import Foundation

enum Format {
    static func month(_ key: UInt32) -> String {
        let parts = DateComponents(year: Int(key / 100), month: Int(key % 100))
        guard key != 0, let date = Calendar.current.date(from: parts) else {
            return "Ohne Datum"
        }
        return date.formatted(.dateTime.month(.wide).year())
    }

    static func bytes(_ count: UInt64) -> String {
        Int64(clamping: count).formatted(.byteCount(style: .file))
    }

    static func size(_ summary: MarkedSummary) -> String {
        if summary.unknownSizes == 0 { return bytes(summary.bytes) }
        if summary.unknownSizes == summary.count { return "Größe unbekannt" }
        return "mindestens \(bytes(summary.bytes))"
    }

    static func items(_ count: UInt64) -> String {
        count == 1 ? "1 Aufnahme" : "\(count.formatted()) Aufnahmen"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded()).formatted(.time(pattern: .minuteSecond))
    }
}
