
import Foundation

// MARK: - Multi-generation FRM profile registry

enum BMWFRMGeneration: String, CaseIterable {
    case frm1 = "FRM1"
    case frm2 = "FRM2"
    case frm3 = "FRM3"
    case frm2Or3 = "FRM2 / FRM3"
    case unknown = "Поколение не определено"
}

enum BMWFRMProfileReadiness: String {
    case verifiedReadOnly = "Идентификация и чтение подтверждены"
    case referenceOnly = "Есть справочные данные, протокол не подтверждён"
    case unprofiled = "Профиль ещё не исследован"
}

struct BMWFRMProfileDescriptor: Identifiable {
    let id: String
    let title: String
    let generation: BMWFRMGeneration
    let sgbdIdentifiers: [String]
    let manufacturerPartNumbers: [String]
    let readiness: BMWFRMProfileReadiness
    let diagnosticAddress: UInt8?
    let evidence: String
    let outputControlVerified: Bool

    var canReadLiveStatus: Bool {
        readiness == .verifiedReadOnly
    }
}

/// Central registry for E-series FRM variants.
/// A profile is selected only by an exact, documented identifier.
/// Model year, chassis, ECU address, and a guessed SGBD name are not enough.
enum BMWFRMProfileCatalog {
    static let profiles: [BMWFRMProfileDescriptor] = [
        BMWFRMProfileDescriptor(
            id: "frm1-frm87-9128184",
            title: "FRM1 · FRM_87",
            generation: .frm1,
            sgbdIdentifiers: ["FRM_87"],
            manufacturerPartNumbers: ["9128184"],
            readiness: .verifiedReadOnly,
            diagnosticAddress: 0x72,
            evidence: "Повторяющийся номер 1A 91 = 9128184; подтверждены адресный KWP-ответ и чтение трёх статусов на эталонном E90.",
            outputControlVerified: false
        ),
        BMWFRMProfileDescriptor(
            id: "frm70-reference",
            title: "FRM_70 · справочный профиль",
            generation: .unknown,
            sgbdIdentifiers: ["FRM_70"],
            manufacturerPartNumbers: [],
            readiness: .referenceOnly,
            diagnosticAddress: nil,
            evidence: "Есть публичный пример Tool32 job STEUERN_LAMPEN_DIGITAL для FRM_70. Байты KWP, варианты ПО и безопасная последовательность возврата управления не подтверждены.",
            outputControlVerified: false
        ),
        BMWFRMProfileDescriptor(
            id: "frm2-pending",
            title: "FRM2 · профиль ожидает данных",
            generation: .frm2,
            sgbdIdentifiers: [],
            manufacturerPartNumbers: [],
            readiness: .unprofiled,
            diagnosticAddress: nil,
            evidence: "Нет подтверждённой пары идентификаторов и диагностических ответов для отдельного профиля FRM2.",
            outputControlVerified: false
        ),
        BMWFRMProfileDescriptor(
            id: "frm3-pending",
            title: "FRM3 · профиль ожидает данных",
            generation: .frm3,
            sgbdIdentifiers: [],
            manufacturerPartNumbers: [],
            readiness: .unprofiled,
            diagnosticAddress: nil,
            evidence: "Нет подтверждённой пары идентификаторов и диагностических ответов для отдельного профиля FRM3.",
            outputControlVerified: false
        )
    ]

    static func profile(
        manufacturerPartNumber: String?,
        sgbdIdentifier: String? = nil
    ) -> BMWFRMProfileDescriptor? {
        let normalizedPartNumber = manufacturerPartNumber?.trimmingCharacters(in: .whitespacesAndNewlines)

        if let normalizedPartNumber, !normalizedPartNumber.isEmpty {
            let matches = profiles.filter {
                $0.manufacturerPartNumbers.contains(normalizedPartNumber)
            }
            return matches.count == 1 ? matches[0] : nil
        }

        guard let sgbdIdentifier else { return nil }
        let normalizedSGBD = sgbdIdentifier.uppercased()
        let matches = profiles.filter {
            $0.sgbdIdentifiers.contains(normalizedSGBD)
        }
        return matches.count == 1 ? matches[0] : nil
    }
}


struct BMWFRMVehicleProfileDescriptor: Identifiable {
    let id: String
    let chassis: String
    let lightingModule: String
    let frmGeneration: BMWFRMGeneration
    let sgbd: String
    let diagnosticBus: String
    let profileID: String
    let sourceNote: String
    let liveControlVerified: Bool
}

/// Public compatibility matrix transcribed as reference metadata.
/// It does not claim that BMW Light Studio has verified these vehicles or commands.
enum BMWFRMVehicleProfileCatalog {
    static let profiles: [BMWFRMVehicleProfileDescriptor] = [
        .init(
            id: "e8x-frm1",
            chassis: "E81 / E82 / E87 / E88",
            lightingModule: "FRM1",
            frmGeneration: .frm1,
            sgbd: "FRM_87",
            diagnosticBus: "BMW K-Line",
            profileID: "frm1-frm87-9128184",
            sourceNote: "Справочная матрица совместимости BimGlow; независимая проверка BMW Light Studio не выполнена.",
            liveControlVerified: false
        ),
        .init(
            id: "e8x-frm23",
            chassis: "E81 / E82 / E87 / E88",
            lightingModule: "FRM2 / FRM3",
            frmGeneration: .frm2Or3,
            sgbd: "FRM_70",
            diagnosticBus: "D-CAN",
            profileID: "frm70-reference",
            sourceNote: "Справочная матрица совместимости BimGlow; команды FRM_70 не перенесены без проверки.",
            liveControlVerified: false
        ),
        .init(
            id: "e9x-frm1",
            chassis: "E90 / E91 / E92 / E93",
            lightingModule: "FRM1",
            frmGeneration: .frm1,
            sgbd: "FRM_87",
            diagnosticBus: "BMW K-Line",
            profileID: "frm1-frm87-9128184",
            sourceNote: "Справочная матрица совместимости BimGlow; идентификатор 9128184 подтверждён только на эталонном E90.",
            liveControlVerified: false
        ),
        .init(
            id: "e9x-frm23",
            chassis: "E90 / E91 / E92 / E93",
            lightingModule: "FRM2 / FRM3",
            frmGeneration: .frm2Or3,
            sgbd: "FRM_70",
            diagnosticBus: "D-CAN",
            profileID: "frm70-reference",
            sourceNote: "Справочная матрица совместимости BimGlow; команды FRM_70 не перенесены без проверки.",
            liveControlVerified: false
        )
    ]
}



enum BMWLightingModuleEvidence: String {
    case referenceOnly = "Справочная совместимость"
    case identificationVerified = "Идентификация подтверждена"
    case liveControlVerified = "Управление проверено"
}

struct BMWLightingModuleVehicleProfile: Identifiable {
    let id: String
    let chassis: String
    let module: String
    let sgbd: String
    let diagnosticBus: String
    let evidence: BMWLightingModuleEvidence
    let note: String
    let outputControlEnabled: Bool
}

/// Reference matrix from BimGlow's public App 0.50 compatibility page.
/// These rows are catalogued for coverage planning only; no output command is enabled.
enum BMWLightingModuleVehicleCatalog {
    static let profiles: [BMWLightingModuleVehicleProfile] = [
        .init(id: "e60-e61-vfl-lm1", chassis: "E60 / E61 · VFL", module: "LM1 / LM_AHL", sgbd: "LM_OLD", diagnosticBus: "BMW K-Line", evidence: .referenceOnly, note: "Профиль другого поколения светового блока. Нужна отдельная идентификация и проверка транспорта.", outputControlEnabled: false),
        .init(id: "e60-e61-lci-lm2", chassis: "E60 / E61 · LCI", module: "LM2", sgbd: "LM2", diagnosticBus: "D-CAN", evidence: .referenceOnly, note: "Профиль LM2 из справочной матрицы BimGlow; реализация BMW Light Studio отсутствует.", outputControlEnabled: false),
        .init(id: "e63-e64-vfl-lm1", chassis: "E63 / E64 · VFL", module: "LM1 / LM_AHL", sgbd: "LM_OLD", diagnosticBus: "BMW K-Line", evidence: .referenceOnly, note: "Профиль LM1/LM_AHL из справочной матрицы; адреса и команды не подтверждены.", outputControlEnabled: false),
        .init(id: "e63-e64-lci-lm2", chassis: "E63 / E64 · LCI", module: "LM2 / LM_AHL_2", sgbd: "LM2", diagnosticBus: "D-CAN", evidence: .referenceOnly, note: "Профиль LM2/LM_AHL_2 из справочной матрицы; реализация отсутствует.", outputControlEnabled: false),
        .init(id: "e65-e66-lme65", chassis: "E65 / E66", module: "LM_E65_2", sgbd: "LM_E65_2", diagnosticBus: "BMW K-Line", evidence: .referenceOnly, note: "Отдельная архитектура светового блока E65/E66; нельзя использовать команды FRM или LM2 без проверки.", outputControlEnabled: false),
        .init(id: "e8x-frm1", chassis: "E81 / E82 / E87 / E88", module: "FRM1 / FRM_87", sgbd: "FRM_87", diagnosticBus: "BMW K-Line", evidence: .referenceOnly, note: "Справочная совместимость BimGlow; аппаратная идентификация подтверждена только для одного эталонного номера 9128184.", outputControlEnabled: false),
        .init(id: "e8x-frm23", chassis: "E81 / E82 / E87 / E88", module: "FRM2 / FRM3 / FRM_70", sgbd: "FRM_70", diagnosticBus: "D-CAN", evidence: .referenceOnly, note: "FRM2 и FRM3 объединены в справочной строке; конкретные варианты ПО и команды не подтверждены.", outputControlEnabled: false),
        .init(id: "e9x-frm1", chassis: "E90 / E91 / E92 / E93", module: "FRM1 / FRM_87", sgbd: "FRM_87", diagnosticBus: "BMW K-Line", evidence: .referenceOnly, note: "Справочная совместимость BimGlow; аппаратная идентификация подтверждена только для одного эталонного номера 9128184.", outputControlEnabled: false),
        .init(id: "e9x-frm23", chassis: "E90 / E91 / E92 / E93", module: "FRM2 / FRM3 / FRM_70", sgbd: "FRM_70", diagnosticBus: "D-CAN", evidence: .referenceOnly, note: "FRM2 и FRM3 объединены в справочной строке; конкретные варианты ПО и команды не подтверждены.", outputControlEnabled: false)
    ]
}

// MARK: - BMW K-Line transport

protocol BMWKLineTransport {
    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8]
}

enum BMWKLineTransportError: LocalizedError {
    case emptyRequest
    case realTransportNotConfigured
    case timeout
    case cancelled

    var errorDescription: String? {
        switch self {
        case .emptyRequest:
            return "Пустой диагностический запрос"
        case .realTransportNotConfigured:
            return "Диагностический транспорт не настроен"
        case .timeout:
            return "Истекло время ожидания ответа"
        case .cancelled:
            return "Диагностический запрос отменён"
        }
    }
}

// MARK: - FRM1 diagnostic profile

enum BMWFRM1Diagnostic {

    // Адресный байт FRM в диагностике BMW E-серии.
    // Для конкретного автомобиля подтверждается только ответом блока.
    static let targetAddress: UInt8 = 0x72

    static let testerAddress: UInt8 = 0xF1

    // KWP2000: Read ECU Identification.
    // Только чтение, без изменения кодировок.
    static let identificationPayload: [UInt8] = [
        0x1A,
        0x80
    ]

    // Заголовок для ELM327 при KWP Fast Init.
    static let elmHeaderCommand = "ATSH8272F1"

    static let elmRequestCommand = "1A80"

    // Полный ожидаемый KWP-запрос:
    // 82 72 F1 1A 80 checksum
    static func makeIdentificationFrame() -> [UInt8] {
        var frame: [UInt8] = [
            0x82,
            targetAddress,
            testerAddress
        ]

        frame.append(contentsOf: identificationPayload)

        let checksum = UInt8(
            frame.reduce(0) {
                ($0 + Int($1)) & 0xFF
            }
        )

        frame.append(checksum)

        return frame
    }

    static func isFRMAddressResponse(
        _ frame: [UInt8]
    ) -> Bool {

        guard frame.count >= 6 else {
            return false
        }

        let format = frame[0]
        let addressMode = format & 0xC0

        // Accept both standard and extended-length KWP frames, but always
        // require the shared parser to validate exact length and checksum.
        guard (addressMode == 0x80 || addressMode == 0xC0),
              let parsed = try? BMWKWPCodec.parseFrame(frame) else {
            return false
        }

        return parsed.target == testerAddress
            && parsed.source == targetAddress
    }

    static func isPositiveIdentificationResponse(
        _ frame: [UInt8],
        option: UInt8 = 0x80
    ) -> Bool {

        guard isFRMAddressResponse(frame) else {
            return false
        }

        let payload = Array(frame[3..<(frame.count - 1)])

        // Positive response service must echo the exact requested option.
        return payload.starts(with: [0x5A, option])
    }
}

// MARK: - Structured BMW ECU identification payload

/// Conservatively decodes only layouts observed in the captured E90 session.
/// Unknown bytes remain available as raw HEX and never become a guessed part number.
struct BMWECUIdentificationPayload {
    let option: UInt8
    let data: [UInt8]

    var title: String {
        switch option {
        case 0x80: return "Данные идентификации ECU · 1A 80"
        case 0x87: return "Аппаратный номер ECU · 1A 87"
        case 0x89: return "Серийный номер ECU поставщика · 1A 89"
        case 0x91: return "Аппаратный номер производителя · 1A 91"
        default: return String(format: "Идентификатор 1A %02X", option)
        }
    }

    var byteCount: Int { data.count }

    var hex: String { data.map { String(format: "%02X", $0) }.joined(separator: " ") }

    var printableASCII: String {
        String(data.map { byte in
            (0x20...0x7E).contains(byte) ? Character(UnicodeScalar(byte)) : "."
        })
    }

    private func partNumber(from field: [UInt8]) -> String? {
        guard field.count == 6,
              field[0] == 0x00,
              field[1] == 0x00,
              field.dropFirst(2).allSatisfy({
                  ($0 >> 4) <= 9 && ($0 & 0x0F) <= 9
              }) else {
            return nil
        }
        let digits = field.dropFirst(2)
            .map { String(format: "%02X", $0) }
            .joined()
        let normalized = String(digits.drop(while: { $0 == "0" }))
        return normalized.isEmpty ? nil : normalized
    }

    /// The 1A 80 field is a candidate only; it is not sufficient on its own
    /// to confirm the ECU family.
    var leadingBMWPartNumberCandidate: String? {
        guard option == 0x80 else { return nil }
        return partNumber(from: Array(data.prefix(6)))
    }

    /// 1A 87 hardware number: decode only the captured three-group BCD layout.
    var decodedECUHardwareNumber: String? {
        guard option == 0x87, data.count == 18 else { return nil }
        let groups = stride(from: 0, to: data.count, by: 6).map {
            Array(data[$0..<($0 + 6)])
        }
        guard let first = groups.first,
              groups.allSatisfy({ $0 == first }) else {
            return nil
        }
        return partNumber(from: first)
    }

    /// Supplier serial is exposed only as printable ASCII; no numeric
    /// interpretation is inferred from it.
    var decodedSupplierSerial: String? {
        guard option == 0x89,
              !data.isEmpty,
              data.allSatisfy({ (0x20...0x7E).contains($0) }) else {
            return nil
        }
        return printableASCII
    }

    /// 1A 91 is accepted only when the same valid six-byte BCD field is
    /// repeated exactly three times, as in the captured response.
    var decodedBMWManufacturerPartNumber: String? {
        guard option == 0x91, data.count == 18 else { return nil }
        let groups = stride(from: 0, to: data.count, by: 6).map {
            Array(data[$0..<($0 + 6)])
        }
        guard let first = groups.first,
              groups.allSatisfy({ $0 == first }) else {
            return nil
        }
        return partNumber(from: first)
    }

    var hasRecognizedPayloadStructure: Bool {
        switch option {
        case 0x80:
            return leadingBMWPartNumberCandidate != nil
        case 0x87:
            return decodedECUHardwareNumber != nil
        case 0x89:
            return !data.isEmpty && data.allSatisfy { (0x20...0x7E).contains($0) }
        case 0x91:
            return decodedBMWManufacturerPartNumber != nil
        default:
            return false
        }
    }

    var confirmsKnownBMWFRMPartNumber: Bool {
        decodedBMWManufacturerPartNumber == "9128184"
    }

    static func parse(payload: [UInt8], option: UInt8) -> BMWECUIdentificationPayload? {
        guard payload.count >= 2,
              payload[0] == 0x5A,
              payload[1] == option else {
            return nil
        }
        return BMWECUIdentificationPayload(
            option: option,
            data: Array(payload.dropFirst(2))
        )
    }
}

// MARK: - FRM_87 raw indexed status evidence

/// One indexed record from an FRM_87 status payload. The bytes are retained
/// exactly as received; they are not interpreted as ON/OFF or fault values.
struct BMWFRM87RawIndexedRecord: Identifiable, Equatable {
    let recordIndex: UInt8
    let bytes: [UInt8]

    var id: UInt8 { recordIndex }

    var hex: String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

/// A structural description of a captured status payload. It deliberately
/// separates verified record boundaries from the still-unknown byte meanings.
struct BMWFRM87RawStatusEvidence: Equatable {
    let leadingByte: UInt8?
    let indexedRecords: [BMWFRM87RawIndexedRecord]
    let opaqueBytes: [UInt8]
    let structureDescription: String

    var indexedRecordsSummary: String {
        indexedRecords.map {
            String(format: "%02X: %@", $0.recordIndex, $0.hex)
        }.joined(separator: " · ")
    }

    var opaqueBytesHex: String {
        opaqueBytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

enum BMWFRM87RawStatusDecoder {
    static func decode(
        payload: [UInt8],
        localIdentifier: UInt8
    ) -> BMWFRM87RawStatusEvidence? {
        guard [0x02, 0x14, 0x16].contains(localIdentifier),
              payload.count >= 2,
              payload[0] == 0x70,
              payload[1] == localIdentifier else {
            return nil
        }

        guard payload.count >= 3 else {
            return BMWFRM87RawStatusEvidence(
                leadingByte: nil,
                indexedRecords: [],
                opaqueBytes: [],
                structureDescription: "Положительный заголовок без дополнительных данных"
            )
        }

        let leadingByte = payload[2]
        let tail = Array(payload.dropFirst(3))

        switch localIdentifier {
        case 0x02:
            // Captured payload: one leading byte, then 32 records of
            // [index, raw-byte-1, raw-byte-2]. No meaning is assigned.
            guard leadingByte == 0x01, tail.count == 32 * 3 else {
                return opaqueEvidence(leadingByte: leadingByte, bytes: tail)
            }
            let records = stride(from: 0, to: tail.count, by: 3).map { offset in
                BMWFRM87RawIndexedRecord(
                    recordIndex: tail[offset],
                    bytes: Array(tail[(offset + 1)..<(offset + 3)])
                )
            }
            guard records.map(\.recordIndex) == Array(UInt8(0)...UInt8(31)) else {
                return opaqueEvidence(leadingByte: leadingByte, bytes: tail)
            }
            return BMWFRM87RawStatusEvidence(
                leadingByte: leadingByte,
                indexedRecords: records,
                opaqueBytes: [],
                structureDescription: "32 индексированные записи по 2 байта; значения не расшифрованы"
            )

        case 0x16:
            // Captured payload: one leading byte, then 35 records of
            // [index, raw-byte]. The byte meaning remains unknown.
            guard leadingByte == 0x01, tail.count == 35 * 2 else {
                return opaqueEvidence(leadingByte: leadingByte, bytes: tail)
            }
            let records = stride(from: 0, to: tail.count, by: 2).map { offset in
                BMWFRM87RawIndexedRecord(
                    recordIndex: tail[offset],
                    bytes: [tail[offset + 1]]
                )
            }
            guard records.map(\.recordIndex) == Array(UInt8(0)...UInt8(0x22)) else {
                return opaqueEvidence(leadingByte: leadingByte, bytes: tail)
            }
            return BMWFRM87RawStatusEvidence(
                leadingByte: leadingByte,
                indexedRecords: records,
                opaqueBytes: [],
                structureDescription: "35 индексированных записей по 1 байту; значения не расшифрованы"
            )

        default:
            return opaqueEvidence(leadingByte: leadingByte, bytes: tail)
        }
    }

    /// Regression fixtures mirror the user's checksum-valid E90 captures.
    /// They validate only record boundaries and exact raw bytes, not semantics.
    static func capturedFixtureSelfTest() -> Bool {
        var digitalPayload: [UInt8] = [0x70, 0x02, 0x01]
        for index in UInt8(0)...UInt8(31) {
            digitalPayload.append(index)
            digitalPayload.append(contentsOf: index == 0x0D ? [0x11, 0xE4] : [0x00, 0x00])
        }

        var counterPayload: [UInt8] = [0x70, 0x16, 0x01]
        for index in UInt8(0)...UInt8(0x22) {
            counterPayload.append(contentsOf: [index, 0x00])
        }

        let shortCircuitPayload: [UInt8] = [
            0x70, 0x14, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00
        ]

        // Exact raw values from the user's latest checksum-valid capture:
        // front and rear fog lights enabled together. This fixture verifies
        // byte preservation only; indexes 0x17/0x18 are not semantically
        // named as rear-fog outputs by this test.
        var frontAndRearFogPayload: [UInt8] = [0x70, 0x02, 0x01]
        let capturedFogRecords: [UInt8: [UInt8]] = [
            0x04: [0xD9, 0x8C],
            0x05: [0xD9, 0x8C],
            0x06: [0xD9, 0x8C],
            0x07: [0xD6, 0x94],
            0x0D: [0x11, 0xE4],
            0x11: [0x9F, 0x99],
            0x12: [0x9F, 0x99],
            0x13: [0x83, 0x56],
            0x14: [0x83, 0x56],
            0x15: [0xD5, 0xFC],
            0x17: [0xD5, 0x83],
            0x18: [0xD5, 0x83],
            0x1D: [0xF4, 0x24]
        ]
        for index in UInt8(0)...UInt8(31) {
            frontAndRearFogPayload.append(index)
            frontAndRearFogPayload.append(contentsOf: capturedFogRecords[index] ?? [0x00, 0x00])
        }

        guard let digital = decode(payload: digitalPayload, localIdentifier: 0x02),
              digital.indexedRecords.count == 32,
              digital.indexedRecords.first?.recordIndex == 0x00,
              digital.indexedRecords.last?.recordIndex == 0x1F,
              digital.indexedRecords.first(where: { $0.recordIndex == 0x0D })?.bytes == [0x11, 0xE4],
              let counters = decode(payload: counterPayload, localIdentifier: 0x16),
              counters.indexedRecords.count == 35,
              counters.indexedRecords.last?.recordIndex == 0x22,
              let shortCircuit = decode(payload: shortCircuitPayload, localIdentifier: 0x14),
              shortCircuit.indexedRecords.isEmpty,
              shortCircuit.opaqueBytes == [0x00, 0x00, 0x00, 0x00, 0x00],
              let fogCapture = decode(payload: frontAndRearFogPayload, localIdentifier: 0x02),
              fogCapture.indexedRecords.count == 32,
              fogCapture.indexedRecords.first(where: { $0.recordIndex == 0x17 })?.bytes == [0xD5, 0x83],
              fogCapture.indexedRecords.first(where: { $0.recordIndex == 0x18 })?.bytes == [0xD5, 0x83],
              fogCapture.indexedRecords.first(where: { $0.recordIndex == 0x0D })?.bytes == [0x11, 0xE4] else {
            return false
        }

        return decode(payload: digitalPayload, localIdentifier: 0x16) == nil
    }

    private static func opaqueEvidence(
        leadingByte: UInt8,
        bytes: [UInt8]
    ) -> BMWFRM87RawStatusEvidence {
        BMWFRM87RawStatusEvidence(
            leadingByte: leadingByte,
            indexedRecords: [],
            opaqueBytes: bytes,
            structureDescription: "Структура не подтверждена; данные сохранены как RAW"
        )
    }
}

// MARK: - FRM_87 lamp status snapshots

/// Placeholder for future semantic FRM_87 status decoding.
/// Raw record boundaries are extracted separately, but field meanings and mapping
/// to LampNrTexte are unverified, so these semantic state arrays remain nil.
struct BMWFRM87LampSnapshot {
    var digitalStates: [UInt8]?
    var shortCircuitFlags: [UInt8]?
    var shortCircuitCounters: [UInt8]?

    static let empty = BMWFRM87LampSnapshot(
        digitalStates: nil,
        shortCircuitFlags: nil,
        shortCircuitCounters: nil
    )

    /// Captured E90 replies have indexed raw record structures, not verified
    /// flat state arrays: 0x02 has two raw bytes per record, 0x14 is opaque,
    /// and 0x16 has one raw byte per record. Preserve semantic fields as nil.
    static func parse(payload: [UInt8], localIdentifier: UInt8) -> [UInt8]? {
        return nil
    }

    /// Deliberately does not populate semantic status fields until byte meanings
    /// and LampNrTexte alignment are verified against the exact FRM_87 SGBD.
    mutating func update(localIdentifier: UInt8, values: [UInt8]) {
        // Raw response bytes are retained in BMWFRM87ServiceRecord instead.
    }

    mutating func clear(localIdentifier: UInt8) {
        switch localIdentifier {
        case 0x02: digitalStates = nil
        case 0x14: shortCircuitFlags = nil
        case 0x16: shortCircuitCounters = nil
        default: break
        }
    }

    private func statusIndex(for channel: UInt8, valueCount: Int) -> Int? {
        guard channel < 32 else { return nil }
        if valueCount == 32 {
            return Int(channel)
        }
        if valueCount == 31 {
            guard channel != 0x0C else { return nil }
            return Int(channel) - (channel > 0x0C ? 1 : 0)
        }
        return nil
    }

    func digitalState(for channel: UInt8) -> UInt8? {
        guard let digitalStates,
              let index = statusIndex(for: channel, valueCount: digitalStates.count) else {
            return nil
        }
        return digitalStates[index]
    }

    func shortCircuitFlag(for channel: UInt8) -> UInt8? {
        guard let shortCircuitFlags,
              let index = statusIndex(for: channel, valueCount: shortCircuitFlags.count) else {
            return nil
        }
        return shortCircuitFlags[index]
    }

    func shortCircuitCounter(for channel: UInt8) -> UInt8? {
        guard let shortCircuitCounters,
              let index = statusIndex(for: channel, valueCount: shortCircuitCounters.count) else {
            return nil
        }
        return shortCircuitCounters[index]
    }
}

// MARK: - FRM_87 short-term lamp output control

/// UNVERIFIED candidate only. Do not send to a vehicle.
/// Public Tool32 examples show STEUERN_LAMPEN_DIGITAL with arguments
/// AUSGANG_FL_LINKS;ein / AUSGANG_FL_RECHTS;ein on FRM_70, but do not
/// disclose the underlying KWP bytes. No FRM_87.prg job definition or
/// matching on/off/return-control trace has been verified for this ECU.
/// The byte layout below is therefore a research placeholder, not a
/// confirmed implementation. The runtime safety gate remains hard-disabled.
enum BMWFRM87OutputControl {
    static func makeLampDigitalRequest(channelID: UInt8, enabled: Bool) -> [UInt8] {
        [0x30, 0x01, 0x07, channelID, enabled ? 0x01 : 0x00]
    }

    static let returnControlRequest: [UInt8] = [0x30, 0x01, 0x00]
    static let stopDiagnosticSessionRequest: [UInt8] = [0x20]

    static func negativeResponseCode(_ payload: [UInt8], service: UInt8) -> UInt8? {
        guard payload.count >= 3, payload[0] == 0x7F, payload[1] == service else {
            return nil
        }
        return payload[2]
    }

    static func hexCommand(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined()
    }
}

// MARK: - Unavailable transport

struct BMWKLineUnavailableTransport: BMWKLineTransport {

    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8] {

        guard !frame.isEmpty else {
            throw BMWKLineTransportError.emptyRequest
        }

        try Task.checkCancellation()

        throw BMWKLineTransportError.realTransportNotConfigured
    }
}

// MARK: - Offline test

enum BMWKLineOfflineTest {

    static func run() -> String {
        let frame = BMWFRM1Diagnostic.makeIdentificationFrame()

        let hex = frame.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")

        return """
        BMW KWP2000 OFFLINE TEST
        Expected FRM request: \(hex)
        Target address: 0x72
        Tester address: 0xF1
        Service: 1A 80
        Vehicle communication: NOT TESTED
        FRM1 response: NOT CONFIRMED
        """
    }
}
