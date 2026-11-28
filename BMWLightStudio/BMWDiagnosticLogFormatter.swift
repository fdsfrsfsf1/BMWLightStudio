
import Foundation

extension BluetoothManager {

    func appendAnalyzedDiagnosticResponse(_ response: String) {
        let analysis = BMWDiagnosticResponseAnalyzer.analyze(response)

        let label: String

        switch analysis.type {
        case .empty:
            label = "EMPTY"

        case .adapterMessage:
            label = "ADAPTER"

        case .obdResponse:
            label = "OBD"

        case .possibleBMWFrame:
            label = "POSSIBLE BMW FRAME"

        case .unknown:
            label = "UNKNOWN"
        }

        let value = analysis.normalizedResponse.isEmpty
            ? response
            : analysis.normalizedResponse

        obdLog.append("[\(label)] \(value)")
        obdLog.append(analysis.explanation)

        // Ограничиваем размер журнала, чтобы он не рос бесконечно.
        if obdLog.count > 200 {
            obdLog.removeFirst(obdLog.count - 200)
        }
    }
}
