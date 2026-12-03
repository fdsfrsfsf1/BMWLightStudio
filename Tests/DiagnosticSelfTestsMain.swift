import Foundation

@main
struct DiagnosticSelfTestsMain {
    static func main() async {
        let sessionResults = await BMWDiagnosticSelfTestSuite.sessionResults()
        let lightSafetyResults = await BMWDiagnosticSelfTestSuite.lightOutputSafetyResults()
        let results = BMWDiagnosticSelfTestSuite.results + sessionResults + lightSafetyResults
        for result in results {
            print("\(result.passed ? "PASS" : "FAIL"): \(result.title) — \(result.detail)")
        }

        let passed = results.filter(\.passed).count
        let failed = results.count - passed
        print("RESULT: \(passed)/\(results.count) passed; \(failed) failed")
        if failed > 0 {
            exit(EXIT_FAILURE)
        }
    }
}
