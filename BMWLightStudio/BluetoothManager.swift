import Foundation
import Combine
import CoreBluetooth

@MainActor
final class BluetoothManager: NSObject, ObservableObject {

    @Published private(set) var stateText = "Не подключено"
    @Published private(set) var adapterName = "Адаптер не выбран"
    @Published private(set) var isConnected = false
    @Published private(set) var discoveredNames: [String] = []
    @Published private(set) var gattDetails: [String] = []

    @Published private(set) var obdReady = false
    @Published private(set) var obdLog: [String] = []

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]

    private weak var connectedPeripheral: CBPeripheral?

    private var obdWriteCharacteristic: CBCharacteristic?
    private var obdNotifyCharacteristic: CBCharacteristic?

    private let obdServiceUUID = CBUUID(string: "18F0")
    private let obdWriteUUID = CBUUID(string: "2AF1")
    private let obdNotifyUUID = CBUUID(string: "2AF0")

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Bluetooth scan

    func scan() {
        guard central.state == .poweredOn else {
            stateText = "Включи Bluetooth"
            return
        }

        discoveredNames.removeAll()
        peripherals.removeAll()
        gattDetails.removeAll()

        stateText = "Поиск адаптеров…"

        central.scanForPeripherals(
            withServices: nil,
            options: [
                CBCentralManagerScanOptionAllowDuplicatesKey: false
            ]
        )
    }

    // MARK: - Connect

    func connectFirstVLinker() {
        guard let match = peripherals.values.first(where: {
            let name = $0.name ?? ""

            return name.localizedCaseInsensitiveContains("vLinker")
                || name.localizedCaseInsensitiveContains("V-LINK")
        }) else {
            stateText = "vLinker не найден. Запусти поиск."
            return
        }

        stateText = "Подключение…"

        central.stopScan()

        match.delegate = self
        central.connect(match, options: nil)
    }

    // MARK: - Disconnect

    func disconnect() {
        guard let peripheral = connectedPeripheral else {
            return
        }

        central.cancelPeripheralConnection(peripheral)
    }

    // MARK: - OBD identification

    func identifyOBDAdapter() {
        guard obdReady else {
            obdLog.append("OBD-канал ещё не готов")
            return
        }

        guard let peripheral = connectedPeripheral,
              let characteristic = obdWriteCharacteristic else {
            obdLog.append("Нет канала отправки")
            return
        }

        obdLog.append("TX: ATI")

        let command = Data("ATI\r".utf8)

        if characteristic.properties.contains(.write) {
            peripheral.writeValue(
                command,
                for: characteristic,
                type: .withResponse
            )
        } else if characteristic.properties.contains(.writeWithoutResponse) {
            peripheral.writeValue(
                command,
                for: characteristic,
                type: .withoutResponse
            )
        } else {
            obdLog.append("Характеристика не поддерживает запись")
        }
    }

    // MARK: - OBD log

    private func appendOBDLog(_ message: String) {
        obdLog.append(message)

        if obdLog.count > 50 {
            obdLog.removeFirst()
        }
    }

    private func updateOBDReady() {
        obdReady =
            obdWriteCharacteristic != nil &&
            obdNotifyCharacteristic?.isNotifying == true
    }

    private func resetOBD() {
        obdReady = false
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        obdLog.removeAll()
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {switch central.state {
        case .poweredOn:
            stateText = "Bluetooth готов"

        case .poweredOff:
            stateText = "Bluetooth выключен"

        case .unauthorized:
            stateText = "Нет разрешения Bluetooth"

        case .unsupported:
            stateText = "Bluetooth недоступен"

        case .resetting:
            stateText = "Перезапуск Bluetooth…"

        case .unknown:
            stateText = "Состояние неизвестно"

        @unknown default:
            stateText = "Неизвестное состояние"
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        peripherals[peripheral.identifier] = peripheral

        let name = peripheral.name ?? "Неизвестное устройство"

        if !discoveredNames.contains(name) {
            discoveredNames.append(name)
        }

        if name.localizedCaseInsensitiveContains("vLinker")
            || name.localizedCaseInsensitiveContains("V-LINK") {
            adapterName = name
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didConnect peripheral: CBPeripheral
    ) {
        isConnected = true
        connectedPeripheral = peripheral

        adapterName = peripheral.name ?? "vLinker"

        peripheral.delegate = self

        resetOBD()

        gattDetails = [
            "Соединение BLE установлено",
            "Запрашиваю список сервисов…"
        ]

        stateText = "BLE подключён. Изучаю сервисы адаптера…"

        peripheral.discoverServices(nil)
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        isConnected = false
        connectedPeripheral = nil

        resetOBD()

        stateText = "Ошибка подключения: \(error?.localizedDescription ?? "неизвестно")"
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        isConnected = false
        connectedPeripheral = nil

        resetOBD()

        gattDetails.removeAll()

        stateText = "Соединение разорвано"
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {
        if let error {
            stateText = "Ошибка чтения BLE-сервисов: \(error.localizedDescription)"
            gattDetails.append("Ошибка: \(error.localizedDescription)")
            return
        }

        guard let services = peripheral.services,
              !services.isEmpty else {
            stateText = "BLE подключён, но сервисы не обнаружены"
            gattDetails.append("Сервисы не обнаружены")
            return
        }

        gattDetails = ["Найдено сервисов: \(services.count)"]

        stateText = "Найдены BLE-сервисы. Читаю характеристики…"

        for service in services {
            gattDetails.append(
                "Сервис: \(service.uuid.uuidString)"
            )

            peripheral.discoverCharacteristics(
                nil,
                for: service
            )
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        if let error {
            gattDetails.append(
                "\(service.uuid.uuidString): ошибка характеристик: \(error.localizedDescription)"
            )
            return
        }

        guard let characteristics = service.characteristics,
              !characteristics.isEmpty else {
            gattDetails.append(
                "\(service.uuid.uuidString): характеристик нет"
            )
            return
        }

        for characteristic in characteristics {let properties = characteristic.properties

            var flags: [String] = []

            if properties.contains(.read) {
                flags.append("read")
            }

            if properties.contains(.write) {
                flags.append("write")
            }

            if properties.contains(.writeWithoutResponse) {
                flags.append("writeWithoutResponse")
            }

            if properties.contains(.notify) {
                flags.append("notify")
            }

            if properties.contains(.indicate) {
                flags.append("indicate")
            }

            let suffix = flags.isEmpty
                ? "без известных операций"
                : flags.joined(separator: ", ")

            gattDetails.append(
                "  • \(characteristic.uuid.uuidString) [\(suffix)]"
            )

            // OBD service 18F0

            if service.uuid == obdServiceUUID {

                if characteristic.uuid == obdWriteUUID {
                    obdWriteCharacteristic = characteristic
                    appendOBDLog("Канал отправки 2AF1 найден")
                }

                if characteristic.uuid == obdNotifyUUID {
                    obdNotifyCharacteristic = characteristic

                    if properties.contains(.notify)
                        || properties.contains(.indicate) {

                        peripheral.setNotifyValue(
                            true,
                            for: characteristic
                        )

                        appendOBDLog("Включаю уведомления 2AF0")
                    }
                }
            }
        }

        updateOBDReady()

        if obdReady {
            stateText = "BLE подключён. OBD-канал готов."
        } else {
            stateText = "BLE подключён. GATT-структура получена."
        }
    }

    // MARK: - Notification state

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            appendOBDLog(
                "Ошибка уведомлений: \(error.localizedDescription)"
            )

            updateOBDReady()
            return
        }

        if characteristic.uuid == obdNotifyUUID {
            if characteristic.isNotifying {
                appendOBDLog("Уведомления 2AF0 включены")
            } else {
                appendOBDLog("Уведомления 2AF0 выключены")
            }
        }

        updateOBDReady()

        if obdReady {
            stateText = "BLE подключён. OBD-канал готов."
        }
    }

    // MARK: - Incoming OBD data

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            appendOBDLog(
                "Ошибка получения данных: \(error.localizedDescription)"
            )
            return
        }

        guard characteristic.uuid == obdNotifyUUID,
              let data = characteristic.value else {
            return
        }

        let response = String(
            decoding: data,
            as: UTF8.self
        )

        let cleanedResponse = response.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if !cleanedResponse.isEmpty {
            appendOBDLog("RX: \(cleanedResponse)")
        }
    }

    // MARK: - Write confirmation

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            appendOBDLog(
                "Ошибка отправки: \(error.localizedDescription)"
            )
        } else {
            appendOBDLog("Команда отправлена")
        }
    }
}
