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

    /// A cancelled share sheet must not erase a previously completed export.
    /// A missing or changed file invalidates completion; a successful activity
    /// marks the current snapshot as exported.
    static func shareCompletionAfterActivity(
        previousCompletion: Bool,
        activityCompleted: Bool,
        reportStillMatches: Bool
    ) -> Bool {
        guard reportStillMatches else { return false }
        guard activityCompleted else { return previousCompletion }
        return true
    }
}
