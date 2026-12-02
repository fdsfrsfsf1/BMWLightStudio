import Foundation

enum BMWDiagnosticReportState {
    /// Compare the exact UTF-8 bytes, not only the file size or decoded text.
    static func reportDataMatches(_ data: Data, report: String) -> Bool {
        data == Data(report.utf8)
    }

    /// Recreate the shareable TXT from the durable UserDefaults snapshot on app launch.
    /// An absent or empty snapshot must not create an empty report file.
    @discardableResult
    static func restoreReportFile(_ report: String?, to url: URL) -> Bool {
        guard let report, !report.isEmpty else { return false }
        return writeReport(report, to: url)
    }

    /// Atomically persist a report and verify the bytes read back from disk.
    static func writeReport(_ report: String, to url: URL) -> Bool {
        do {
            try Data(report.utf8).write(to: url, options: .atomic)
            return fileMatches(url, report: report)
        } catch {
            return false
        }
    }

    /// Verify that a persisted report still matches the exact saved snapshot.
    static func fileMatches(_ url: URL, report: String) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        return reportDataMatches(data, report: report)
    }

    /// Scanning, reconnecting, and incomplete probes must never persist transient state.
    static func canPersistDiagnosticSnapshot(
        sessionActive: Bool,
        commitAllowed: Bool,
        hasDiagnosticContent: Bool
    ) -> Bool {
        sessionActive && commitAllowed && hasDiagnosticContent
    }

    /// A report may replace the last known-good snapshot only after the entire
    /// read-only identification sequence returned valid ECU frames.
    static func shouldCommitDiagnosticReport(
        primaryIdentificationReceived: Bool,
        additionalResponsesReceived: Int,
        additionalFailures: Int,
        additionalResponsesRecognized: Bool,
        expectedAdditionalResponses: Int
    ) -> Bool {
        primaryIdentificationReceived &&
            additionalResponsesReceived == expectedAdditionalResponses &&
            additionalFailures == 0 &&
            additionalResponsesRecognized
    }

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

    /// A new adapter connection is allowed only after the current saved report
    /// has been exported and its local TXT still matches the durable snapshot.
    static func canStartDiagnosticConnection(
        hasSavedReport: Bool,
        shareCompleted: Bool,
        reportFileMatches: Bool
    ) -> Bool {
        !hasSavedReport || (shareCompleted && reportFileMatches)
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
