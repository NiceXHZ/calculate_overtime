import Foundation

enum PresentationMath {
    static func dial(at date: Date) -> (hour: Double, minute: Double, period: PunchPeriod) {
        let parts = WorkTime.calendar.dateComponents([.hour, .minute, .second], from: date)
        let hour = parts.hour ?? 0
        let minute = Double(parts.minute ?? 0) + Double(parts.second ?? 0) / 60
        return (Double(hour % 12) * 30 + minute / 2, minute * 6, PunchPeriod(hour: hour))
    }

    static func week(at position: Double, height: Double, count: Int) -> Int? {
        guard count > 0, height > 0, position.isFinite else { return nil }
        let fraction = min(1, max(0, position / height))
        return min(count - 1, Int(fraction * Double(count)))
    }
}
