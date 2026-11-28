import Foundation
import Combine
import CoreBluetooth

@MainActor
final class BluetoothManager: NSObject, ObservableObject {
    @Published private(set) var stateText = "Не подключено"
    @Published private(set) var adapterName = "Адаптер не выбран"
    @Published private(set) var isConnected = false
    @Published private(set) var discoveredNames: [String] = []

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]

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
        central.connect(match, options: nil)
    }

    func disconnect() {
        guard let peripheral = peripherals.values.first(where: { $0.state == .connected }) else { return }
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
        adapterName = peripheral.name ?? "vLinker"
        stateText = "Подключено. Протокол ещё не настроен."
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        stateText = "Ошибка подключения: \(error?.localizedDescription ?? "неизвестно")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        stateText = "Соединение разорвано"
    }
}
