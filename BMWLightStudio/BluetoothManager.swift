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

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private weak var connectedPeripheral: CBPeripheral?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func scan() {
        guard central.state == .poweredOn else {
            stateText = "Включи Bluetooth"
            return
        }
        discoveredNames.removeAll()
        peripherals.removeAll()
        gattDetails.removeAll()
        stateText = "Поиск адаптеров…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func connectFirstVLinker() {
        guard let match = peripherals.values.first(where: {
            ($0.name ?? "").localizedCaseInsensitiveContains("vLinker") || ($0.name ?? "").localizedCaseInsensitiveContains("V-LINK")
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
        guard let peripheral = connectedPeripheral else { return }
        central.cancelPeripheralConnection(peripheral)
    }
}

extension BluetoothManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: stateText = "Bluetooth готов"
        case .poweredOff: stateText = "Bluetooth выключен"
        case .unauthorized: stateText = "Нет разрешения Bluetooth"
        case .unsupported: stateText = "Bluetooth недоступен"
        case .resetting: stateText = "Перезапуск Bluetooth…"
        case .unknown: stateText = "Состояние неизвестно"
        @unknown default: stateText = "Неизвестное состояние"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        peripherals[peripheral.identifier] = peripheral
        let name = peripheral.name ?? "Неизвестное устройство"
        if !discoveredNames.contains(name) { discoveredNames.append(name) }
        if name.localizedCaseInsensitiveContains("vLinker") || name.localizedCaseInsensitiveContains("V-LINK") {
            adapterName = name
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        connectedPeripheral = peripheral
        adapterName = peripheral.name ?? "vLinker"
        peripheral.delegate = self
        gattDetails = ["Соединение BLE установлено", "Запрашиваю список сервисов…"]
        stateText = "BLE подключён. Изучаю сервисы адаптера…"
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        connectedPeripheral = nil
        stateText = "Ошибка подключения: \(error?.localizedDescription ?? "неизвестно")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        connectedPeripheral = nil
        gattDetails.removeAll()
        stateText = "Соединение разорвано"
    }
}

extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            stateText = "Ошибка чтения BLE-сервисов: \(error.localizedDescription)"
            gattDetails.append("Ошибка: \(error.localizedDescription)")
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            stateText = "BLE подключён, но сервисы не обнаружены"
            gattDetails.append("Сервисы не обнаружены")
            return
        }
        gattDetails = ["Найдено сервисов: \(services.count)"]
        stateText = "Найдены BLE-сервисы. Читаю характеристики…"
        for service in services {
            gattDetails.append("Сервис: \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error {
            gattDetails.append("\(service.uuid.uuidString): ошибка характеристик: \(error.localizedDescription)")
            return
        }
        guard let characteristics = service.characteristics, !characteristics.isEmpty else {
            gattDetails.append("\(service.uuid.uuidString): характеристик нет")
            return
        }
        for characteristic in characteristics {
            let properties = characteristic.properties
            var flags: [String] = []
            if properties.contains(.read) { flags.append("read") }
            if properties.contains(.write) { flags.append("write") }
            if properties.contains(.writeWithoutResponse) { flags.append("writeWithoutResponse") }
            if properties.contains(.notify) { flags.append("notify") }
            if properties.contains(.indicate) { flags.append("indicate") }
            let suffix = flags.isEmpty ? "без известных операций" : flags.joined(separator: ", ")
            gattDetails.append("  • \(characteristic.uuid.uuidString) [\(suffix)]")
        }
        stateText = "BLE подключён. GATT-структура получена; OBD-протокол ещё не настроен."
    }
}
