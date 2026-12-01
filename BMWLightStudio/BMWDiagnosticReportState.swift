import Foundation

enum BMWDiagnosticReportState {
    /// Preserve export completion when the report is unchanged; invalidate it
    /// only when a genuinely new report snapshot replaces the previous one.
    static func exportCompletionAfterUpdate(
        previousReport: String?,
        newReport: String,
        previousCompletion: Bool
    ) -> Bool {
        guard previousReport != newReport else {
            return previousCompletion
        }
        return false
    }
}
