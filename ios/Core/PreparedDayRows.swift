struct PreparedDayRows: Sendable {
    enum Mode: Equatable, Sendable { case preview, detail }

    struct Input: Equatable, Sendable {
        let day: String
        let timestamps: [Int64]
        let mode: Mode
    }

    static let previewLimit = 10
    private let input: Input
    private let rows: DayDetailRows

    init(_ input: Input) {
        self.input = input
        let times = input.timestamps
        switch input.mode {
        case .detail:
            rows = DayDetailRows(timestamps: times)
        case .preview:
            // The log is sorted. Include the entire oldest visible run before formatting.
            var start = times.endIndex
            for _ in 0..<Self.previewLimit {
                guard start > 0 else { break }
                let time = times[start - 1]
                repeat { start -= 1 } while start > 0 && times[start - 1] == time
            }
            rows = DayDetailRows(timestamps: Array(times[start...]))
        }
    }

    func rows(for current: Input) -> DayDetailRows? {
        input == current ? rows : nil
    }

    static func prepare(_ input: Input) async -> Self {
        await Task.detached(priority: .userInitiated) { Self(input) }.value
    }
}
