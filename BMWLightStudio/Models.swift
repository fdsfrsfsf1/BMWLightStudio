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

    static let individualChannels: [LightFunction] = [
        .init(id: "frm87_channel_00", title: "Канал 00 · Дальний свет · левый канал", subtitle: "LampNrTexte 0x00 · AUSGANG_FL_LINKS", frm87LampReferenceIDs: [0x00]),
        .init(id: "frm87_channel_01", title: "Канал 01 · Дальний свет · правый канал", subtitle: "LampNrTexte 0x01 · AUSGANG_FL_RECHTS", frm87LampReferenceIDs: [0x01]),
        .init(id: "frm87_channel_02", title: "Канал 02 · Ближний свет · левый канал", subtitle: "LampNrTexte 0x02 · AUSGANG_AL_LINKS", frm87LampReferenceIDs: [0x02]),
        .init(id: "frm87_channel_03", title: "Канал 03 · Ближний свет · правый канал", subtitle: "LampNrTexte 0x03 · AUSGANG_AL_RECHTS", frm87LampReferenceIDs: [0x03]),
        .init(id: "frm87_channel_04", title: "Канал 04 · Габарит · левый канал", subtitle: "LampNrTexte 0x04 · AUSGANG_BEGRL_LINKS", frm87LampReferenceIDs: [0x04]),
        .init(id: "frm87_channel_05", title: "Канал 05 · Габарит · правый канал", subtitle: "LampNrTexte 0x05 · AUSGANG_BEGRL_RECHTS", frm87LampReferenceIDs: [0x05]),
        .init(id: "frm87_channel_06", title: "Канал 06 · Передняя ПТФ · левый канал", subtitle: "LampNrTexte 0x06 · AUSGANG_NSW_LINKS", frm87LampReferenceIDs: [0x06]),
        .init(id: "frm87_channel_07", title: "Канал 07 · Передняя ПТФ · правый канал", subtitle: "LampNrTexte 0x07 · AUSGANG_NSW_RECHTS", frm87LampReferenceIDs: [0x07]),
        .init(id: "frm87_channel_08", title: "Канал 08 · Передний поворотник · левый", subtitle: "LampNrTexte 0x08", frm87LampReferenceIDs: [0x08]),
        .init(id: "frm87_channel_09", title: "Канал 09 · Передний поворотник · правый", subtitle: "LampNrTexte 0x09", frm87LampReferenceIDs: [0x09]),
        .init(id: "frm87_channel_0A", title: "Канал 0A · Задний поворотник · левый", subtitle: "LampNrTexte 0x0A", frm87LampReferenceIDs: [0x0A]),
        .init(id: "frm87_channel_0B", title: "Канал 0B · Задний поворотник · правый", subtitle: "LampNrTexte 0x0B", frm87LampReferenceIDs: [0x0B]),
        .init(id: "frm87_channel_0D", title: "Канал 0D · Подсветка кнопки WBL", subtitle: "LampNrTexte 0x0D · AUSGANG_BEL_WBL_TASTE", frm87LampReferenceIDs: [0x0D]),
        .init(id: "frm87_channel_0E", title: "Канал 0E · Стоп-сигнал · левый", subtitle: "LampNrTexte 0x0E", frm87LampReferenceIDs: [0x0E]),
        .init(id: "frm87_channel_0F", title: "Канал 0F · Стоп-сигнал · правый", subtitle: "LampNrTexte 0x0F", frm87LampReferenceIDs: [0x0F]),
        .init(id: "frm87_channel_10", title: "Канал 10 · Третий стоп-сигнал", subtitle: "LampNrTexte 0x10 · AUSGANG_BREMSLICHT_MITTE", frm87LampReferenceIDs: [0x10]),
        .init(id: "frm87_channel_11", title: "Канал 11 · Задний световой контур 1", subtitle: "LampNrTexte 0x11 · AUSGANG_SL_BL", frm87LampReferenceIDs: [0x11]),
        .init(id: "frm87_channel_12", title: "Канал 12 · Задний световой контур 2", subtitle: "LampNrTexte 0x12 · AUSGANG_SL_BL", frm87LampReferenceIDs: [0x12]),
        .init(id: "frm87_channel_13", title: "Канал 13 · Задний световой контур 3", subtitle: "LampNrTexte 0x13 · AUSGANG_SL_BL", frm87LampReferenceIDs: [0x13]),
        .init(id: "frm87_channel_14", title: "Канал 14 · Задний световой контур 4", subtitle: "LampNrTexte 0x14 · AUSGANG_SL_BL", frm87LampReferenceIDs: [0x14]),
        .init(id: "frm87_channel_15", title: "Канал 15 · Подсветка номера", subtitle: "LampNrTexte 0x15 · AUSGANG_KZL", frm87LampReferenceIDs: [0x15]),
        .init(id: "frm87_channel_16", title: "Канал 16 · Салонное освещение", subtitle: "LampNrTexte 0x16 · AUSGANG_INNENBELEUCHTUNG", frm87LampReferenceIDs: [0x16]),
        .init(id: "frm87_channel_17", title: "Канал 17 · Задняя ПТФ · левый канал", subtitle: "LampNrTexte 0x17 · AUSGANG_NSL_LINKS", frm87LampReferenceIDs: [0x17]),
        .init(id: "frm87_channel_18", title: "Канал 18 · Задняя ПТФ · правый канал", subtitle: "LampNrTexte 0x18 · AUSGANG_NSL_RECHTS", frm87LampReferenceIDs: [0x18]),
        .init(id: "frm87_channel_19", title: "Канал 19 · Фонарь заднего хода · левый", subtitle: "LampNrTexte 0x19 · AUSGANG_RFL_LINKS", frm87LampReferenceIDs: [0x19]),
        .init(id: "frm87_channel_1A", title: "Канал 1A · Фонарь заднего хода · правый", subtitle: "LampNrTexte 0x1A · AUSGANG_RFL_RECHTS", frm87LampReferenceIDs: [0x1A]),
        .init(id: "frm87_channel_1B", title: "Канал 1B · BFD · левый канал", subtitle: "LampNrTexte 0x1B · AUSGANG_BFD_LINKS", frm87LampReferenceIDs: [0x1B]),
        .init(id: "frm87_channel_1C", title: "Канал 1C · BFD · правый канал", subtitle: "LampNrTexte 0x1C · AUSGANG_BFD_RECHTS", frm87LampReferenceIDs: [0x1C]),
        .init(id: "frm87_channel_1D", title: "Канал 1D · Клемма 58g", subtitle: "LampNrTexte 0x1D · AUSGANG_KL_58G", frm87LampReferenceIDs: [0x1D]),
        .init(id: "frm87_channel_1E", title: "Канал 1E · Индикатор FLC", subtitle: "LampNrTexte 0x1E · AUSGANG_FLC_LED", frm87LampReferenceIDs: [0x1E]),
        .init(id: "frm87_channel_1F", title: "Канал 1F · Подсветка зоны перед автомобилем", subtitle: "LampNrTexte 0x1F · AUSGANG_VORFELD_BEL", frm87LampReferenceIDs: [0x1F])
    ]

    static var all: [LightFunction] {
        front + rear + auxiliary + individualChannels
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
