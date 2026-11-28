import Foundation
import Combine
import CoreBluetooth

final class BluetoothManager: NSObject, ObservableObject {

    @Published private(set) var stateText = "Не подключено"
    @Published private(set) var adapterName = "Адаптер не выбран"
    @Published private(set) var isConnected = false
    @Published private(set) var discoveredNames: [String] = []
    @Published private(set) var gattDetails: [String] = []

    @Published private(set) var obdReady = false
    @Published private(set) var obdLog: [String] = []
    @Published private(set) var obdTestRunning = false

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?

    private var obdWriteCharacteristic: CBCharacteristic?
    private var obdNotifyCharacteristic: CBCharacteristic?

    private let obdServiceUUID = CBUUID(string: "18F0")
    private let obdWriteUUID = CBUUID(string: "2AF1")
    private let obdNotifyUUID = CBUUID(string: "2AF0")

    private var testTask: Task<Void, Never>?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Bluetooth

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

    func disconnect() {
        testTask?.cancel()
        testTask = nil

        guard let peripheral = connectedPeripheral else {
            return
        }

        central.cancelPeripheralConnection(peripheral)
    }

    // MARK: - OBD

    // Существующая кнопка идентификации теперь запускает
    // настройку ELM327 и проверку связи с автомобилем.

    func identifyOBDAdapter() {
        guard obdReady else {
            obdLog.append("Ошибка: OBD-канал ещё не готов")
            return
        }

        guard !obdTestRunning else {
            obdLog.append("Проверка уже выполняется")
            return
        }

        guard let peripheral = connectedPeripheral,
              let characteristic = obdWriteCharacteristic else {
            obdLog.append("Ошибка: канал отправки не найден")
            return
        }

        obdTestRunning = true
        obdLog.append("Начинаю проверку связи с автомобилем…")

        let commands = [
            ("ATZ", 2_000_000_000),
            ("ATE0", 600_000_000),
            ("ATL0", 600_000_000),
            ("ATS0", 600_000_000),
            ("ATH0", 600_000_000),
            ("ATSP0", 800_000_000),
            ("ATDP", 800_000_000),
            ("ATDPN", 800_000_000),
            ("0100", 3_000_000_000)
        ]

        testTask = Task { @MainActor [weak self] in
            guard let self else { return }

            for (command, delay) in commands {
                if Task.isCancelled {
                    break
                }

                guard peripheral.state == .connected else {
                    self.obdLog.append("Ошибка: соединение потеряно")
                    break
                }

                let data = Data((command + "\r").utf8)

                self.obdLog.append("TX: \(command)")

                let writeType: CBCharacteristicWriteType
                if characteristic.properties.contains(.write) {
                    writeType = .withResponse
                } else {
                    writeType = .withoutResponse
                }

                peripheral.writeValue(
                    data,
                    for: characteristic,
                    type: writeType
                )

                try? await Task.sleep(
                    nanoseconds: UInt64(delay)
                )
            }

            self.obdTestRunning = false
            self.testTask = nil
            self.obdLog.append("Последовательность завершена")
        }
    }

    // MARK: - OBD response

    private func processOBDResponse(_ text: String) {
        let response = text
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !response.isEmpty else {
            return
        }

        obdLog.append("RX: \(response)")

        let normalized = response
            .uppercased()
            .replacingOccurrences(of: " ", with: "")

        if normalized.contains("4100") {
            stateText = "Связь с ЭБУ автомобиля подтверждена"
        } else if normalized.contains("NODATA") {
            stateText = "Адаптер отвечает, ЭБУ не ответил"
        } else if normalized.contains("UNABLETOCONNECT") {
            stateText = "Не удалось подключиться к ЭБУ"
        } else if normalized.contains("CANERROR") {
            stateText = "Ошибка CAN-соединения"
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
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

        gattDetails = [
            "Соединение BLE установлено",
            "Запрашиваю список сервисов…"
        ]

        stateText = "BLE подключён. Изучаю сервисы…"

        peripheral.discoverServices(nil)
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        isConnected = false
        connectedPeripheral = nil

        stateText = "Ошибка подключения: \(error?.localizedDescription ?? "неизвестно")"
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        testTask?.cancel()
        testTask = nil

        isConnected = false
        obdReady = false
        obdTestRunning = false

        connectedPeripheral = nil
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil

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
            stateText = "BLE подключён, сервисы не обнаружены"
            return
        }

        gattDetails = ["Найдено сервисов: \(services.count)"]

        for service in services {
            gattDetails.append("Сервис: \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        if let error {
            gattDetails.append(
                "Ошибка характеристик: \(error.localizedDescription)"
            )
            return
        }

        guard let characteristics = service.characteristics else {
            return
        }

        for characteristic in characteristics {
            let properties = characteristic.properties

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

            gattDetails.append(
                "• \(characteristic.uuid.uuidString) [\(flags.joined(separator: ", "))]"
            )
        }

        guard service.uuid == obdServiceUUID else {
            return
        }

        for characteristic in characteristics {
            if characteristic.uuid == obdWriteUUID {
                obdWriteCharacteristic = characteristic
                gattDetails.append("Канал отправки 2AF1 найден")
            }

            if characteristic.uuid == obdNotifyUUID {
                obdNotifyCharacteristic = characteristic

                gattDetails.append("Включаю уведомления 2AF0")
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            obdReady = false
            stateText = "Ошибка уведомлений: \(error.localizedDescription)"
            obdLog.append("Ошибка уведомлений: \(error.localizedDescription)")
            return
        }

        guard characteristic.uuid == obdNotifyUUID else {
            return
        }

        if characteristic.isNotifying,
           obdWriteCharacteristic != nil {
            obdReady = true
            stateText = "BLE подключён. OBD-канал готов"
            gattDetails.append("Уведомления 2AF0 включены")
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            obdLog.append("Ошибка RX: \(error.localizedDescription)")
            return
        }

        guard characteristic.uuid == obdNotifyUUID,
              let data = characteristic.value,
              let text = String(data: data, encoding: .utf8) else {
            return
        }

        processOBDResponse(text)
        }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            obdLog.append("Ошибка TX: \(error.localizedDescription)")
        }
    }
}
