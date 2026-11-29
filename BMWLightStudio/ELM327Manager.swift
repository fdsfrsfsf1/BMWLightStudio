import Foundation

final class ELM327Manager {

    private var responseBuffer = ""
    private let maximumBufferLength = 16_384

    // MARK: - Buffer

    func reset() {
        responseBuffer = ""
    }

    // MARK: - Receive

    func receive(_ text: String) {
        responseBuffer += text

        if responseBuffer.count > maximumBufferLength {
            responseBuffer = String(responseBuffer.suffix(maximumBufferLength / 2))
        }
    }

    // MARK: - Prompt

    func takeCompletedResponse() -> String? {
        guard let promptIndex = responseBuffer.firstIndex(of: ">") else {
            return nil
        }

        let endIndex = responseBuffer.index(
            after: promptIndex
        )

        let response = String(
            responseBuffer[..<endIndex]
        )

        responseBuffer = String(
            responseBuffer[endIndex...]
        )

        return response
    }

    // MARK: - Partial response

    func takePartialResponse() -> String {
        let result = responseBuffer
        responseBuffer = ""
        return result
    }

    // MARK: - Normalize

    func normalize(_ text: String) -> String {
        text
            .uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: ">", with: "")
    }
}
