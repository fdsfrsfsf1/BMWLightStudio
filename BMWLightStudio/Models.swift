import Foundation

struct LightFunction: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    var enabled: Bool = false
    /// FRM_87 LampNrTexte IDs used as documented Tool32 ORT arguments.
    /// The app exposes a guarded one-second ON/OFF test, not a persistent toggle.
    var frm87LampReferenceIDs: [UInt8] = []
}

enum LightCatalog {
    static let front: [LightFunction] = [
        .init(id: "front_low_beam", title: "Ближний свет", subtitle: "Основной ближний свет фар", frm87LampReferenceIDs: [0x02, 0x03]),
        .init(id: "front_high_beam", title: "Дальний свет", subtitle: "Основной дальний свет", frm87LampReferenceIDs: [0x00, 0x01]),
        .init(id: "front_daytime_running", title: "Дневные ходовые огни", subtitle: "DRL"),
        .init(id: "front_angel_eyes", title: "Ангельские глазки", subtitle: "Кольца передней оптики"),
        .init(id: "front_position", title: "Габаритные огни", subtitle: "Передние габариты", frm87LampReferenceIDs: [0x04, 0x05]),
        .init(id: "front_turn_left", title: "Левый поворотник", subtitle: "Левый передний указатель поворота", frm87LampReferenceIDs: [0x08]),
        .init(id: "front_turn_right", title: "Правый поворотник", subtitle: "Правый передний указатель поворота", frm87LampReferenceIDs: [0x09]),
        .init(id: "front_hazard", title: "Аварийная сигнализация", subtitle: "Одновременная работа поворотников", frm87LampReferenceIDs: [0x08, 0x09, 0x0A, 0x0B]),
        .init(id: "front_fog", title: "Передние противотуманные фары", subtitle: "ПТФ", frm87LampReferenceIDs: [0x06, 0x07]),
        .init(id: "front_cornering", title: "Подсветка поворотов", subtitle: "Cornering Lights"),
        .init(id: "front_flash", title: "Моргание дальним", subtitle: "Кратковременная световая сигнализация", frm87LampReferenceIDs: [0x00, 0x01])
    ]

    static let auxiliary: [LightFunction] = [
        .init(id: "aux_wbl_button", title: "Подсветка кнопки WBL", subtitle: "Освещение кнопки WBL", frm87LampReferenceIDs: [0x0D]),
        .init(id: "aux_interior", title: "Салонное освещение", subtitle: "Выход внутреннего освещения", frm87LampReferenceIDs: [0x16]),
        .init(id: "aux_terminal_58g", title: "Клемма 58g", subtitle: "Управляемая подсветка приборов и органов управления", frm87LampReferenceIDs: [0x1D]),
        .init(id: "aux_flc_led", title: "Индикатор FLC", subtitle: "Светодиод системы управления дальним светом", frm87LampReferenceIDs: [0x1E]),
        .init(id: "aux_approach", title: "Подсветка зоны перед автомобилем", subtitle: "Vorfeld illumination", frm87LampReferenceIDs: [0x1F])
    ]

    static var all: [LightFunction] {
        front + rear + auxiliary
    }

    static let rear: [LightFunction] = [
        .init(id: "rear_position", title: "Задние габариты", subtitle: "Задние стояночные огни", frm87LampReferenceIDs: [0x11, 0x12, 0x13, 0x14]),
        .init(id: "rear_brake", title: "Стоп-сигналы", subtitle: "Основные стоп-сигналы", frm87LampReferenceIDs: [0x0E, 0x0F]),
        .init(id: "rear_third_brake", title: "Дополнительный стоп-сигнал", subtitle: "Третий стоп-сигнал", frm87LampReferenceIDs: [0x10]),
        .init(id: "rear_turn_left", title: "Левый задний поворотник", subtitle: "Левый задний указатель поворота", frm87LampReferenceIDs: [0x0A]),
        .init(id: "rear_turn_right", title: "Правый задний поворотник", subtitle: "Правый задний указатель поворота", frm87LampReferenceIDs: [0x0B]),
        .init(id: "rear_hazard", title: "Задняя аварийная сигнализация", subtitle: "Задние указатели поворота", frm87LampReferenceIDs: [0x0A, 0x0B]),
        .init(id: "rear_reverse", title: "Фонари заднего хода", subtitle: "Белый свет заднего хода", frm87LampReferenceIDs: [0x19, 0x1A]),
        .init(id: "rear_fog", title: "Задний противотуманный фонарь", subtitle: "Задняя ПТФ", frm87LampReferenceIDs: [0x17, 0x18]),
        .init(id: "rear_license_plate", title: "Подсветка номера", subtitle: "Освещение заднего номерного знака", frm87LampReferenceIDs: [0x15]),
        .init(id: "rear_brake_force_display", title: "Brake Force Display", subtitle: "Дополнительные стоп-сигналы при экстренном торможении, если предусмотрены комплектацией", frm87LampReferenceIDs: [0x1B, 0x1C])
    ]
}
