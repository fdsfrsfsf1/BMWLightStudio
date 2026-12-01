import Foundation

// MARK: - BMW KWP2000 frame

struct BMWKWPFrame {
    let format: UInt8
    let target: UInt8
    let source: UInt8
    let payload: [UInt8]
    let raw: [UInt8]
}

enum BMWKWPCodecError: Error {
    case emptyPayload
    case payloadTooLong
    case frameTooShort
    case invalidLength
    case invalidChecksum

    var description: String {
        switch self {
        case .emptyPayload:
            return "Пустой KWP2000 payload"
        case .payloadTooLong:
            return "Payload превышает допустимую длину"
        case .frameTooShort:
            return "Кадр слишком короткий"
        case .invalidLength:
            return "Неверная длина KWP2000-кадра"
        case .invalidChecksum:
            return "Неверная контрольная сумма"
        }
    }
}

enum BMWKWPCodec {

    static let testerAddress: UInt8 = 0xF1

    static func makeRequest(
        payload: [UInt8],
        target: UInt8,
        tester: UInt8 = testerAddress
    ) throws -> [UInt8] {

        guard !payload.isEmpty else {
            throw BMWKWPCodecError.emptyPayload
        }

        guard payload.count <= 0x3F else {
            throw BMWKWPCodecError.payloadTooLong
        }

        let format = UInt8(0x80 | payload.count)

        var frame: [UInt8] = [
            format,
            target,
            tester
        ]

        frame.append(contentsOf: payload)
        frame.append(calculateChecksum(frame))

        return frame
    }

    static func calculateChecksum(_ bytes: [UInt8]) -> UInt8 {
        UInt8(
            bytes.reduce(0) {
                ($0 + Int($1)) & 0xFF
            }
        )
    }

    static func parseFrame(_ bytes: [UInt8]) throws -> BMWKWPFrame {

        guard bytes.count >= 5 else {
            throw BMWKWPCodecError.frameTooShort
        }

        let format = bytes[0]
        let addressMode = format & 0xC0

        // This transport currently implements only the standard 3-byte KWP
        // header used by the captured vLinker session. Do not misparse
        // extended/functional addressing as the same frame layout.
        guard addressMode == 0x80 else {
            throw BMWKWPCodecError.invalidLength
        }

        let payloadLength = Int(format & 0x3F)

        guard payloadLength > 0 else {
            throw BMWKWPCodecError.invalidLength
        }

        let expectedLength = 4 + payloadLength

        guard bytes.count == expectedLength else {
            throw BMWKWPCodecError.invalidLength
        }

        let receivedChecksum = bytes[bytes.count - 1]
        let calculatedChecksum = calculateChecksum(
            Array(bytes.dropLast())
        )

        guard receivedChecksum == calculatedChecksum else {
            throw BMWKWPCodecError.invalidChecksum
        }

        return BMWKWPFrame(
            format: format,
            target: bytes[1],
            source: bytes[2],
            payload: Array(bytes[3..<(3 + payloadLength)]),
            raw: bytes
        )
    }

    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")
    }

    /// Извлекает полные KWP-кадры из строк ELM327.
    static func extractFrames(from response: String) -> [BMWKWPFrame] {
        var result: [BMWKWPFrame] = []

        for line in response.uppercased().components(separatedBy: .newlines) {
            let tokens = line.split(whereSeparator: { !$0.isHexDigit }).map(String.init)
            let compact: String

            if !tokens.isEmpty && tokens.allSatisfy({ $0.count == 2 }) {
                compact = tokens.joined()
            } else if tokens.count == 1,
                      tokens[0].count >= 10,
                      tokens[0].count.isMultiple(of: 2) {
                compact = tokens[0]
            } else {
                continue
            }

            guard compact.count >= 10,
                  compact.count.isMultiple(of: 2),
                  compact.allSatisfy({ $0.isHexDigit }) else {
                continue
            }

            var bytes: [UInt8] = []
            var index = compact.startIndex
            while index < compact.endIndex {
                let next = compact.index(index, offsetBy: 2)
                guard let byte = UInt8(compact[index..<next], radix: 16) else {
                    bytes.removeAll()
                    break
                }
                bytes.append(byte)
                index = next
            }

            var offset = 0
            while offset + 4 < bytes.count {
                let format = bytes[offset]
                let mode = format & 0xC0
                guard mode == 0x80 else {
                    offset += 1
                    continue
                }

                let payloadLength = Int(format & 0x3F)
                guard payloadLength > 0 else {
                    offset += 1
                    continue
                }

                let frameLength = payloadLength + 4
                guard offset + frameLength <= bytes.count else {
                    break
                }

                let candidate = Array(bytes[offset..<(offset + frameLength)])
                if let frame = try? parseFrame(candidate) {
                    result.append(frame)
                    offset += frameLength
                } else {
                    offset += 1
                }
            }
        }

        return result
    }
}
