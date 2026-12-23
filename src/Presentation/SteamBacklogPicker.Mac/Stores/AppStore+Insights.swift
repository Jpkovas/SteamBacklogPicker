import Foundation

extension AppStore {
    /// Walks the whole library, so views should only build it while someone is looking at it.
    func makeReport() -> BacklogReport {
        BacklogReport(
            BacklogAnalyzer.analyze(library, isSettled: { status(of: $0).isSettled }),
            followThrough: BacklogAnalyzer.followThrough(of: decisions.draws, in: library),
            formatter: formatter
        )
    }
}
