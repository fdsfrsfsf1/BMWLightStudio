import Foundation

struct LightFunction: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    var enabled: Bool = false
}

enum LightCatalog {
    static let front: [LightFunction] = [
        .init(id: "front_low_beam", title: "Ближний свет", subtitle: "Основной ближний свет фар"),
        .init(id: "front_high_beam", title: "Дальний свет", subtitle: "Основной дальний свет"),
        .init(id: "front_daytime_running", title: "Дневные ходовые огни", subtitle: "DRL"),
        .init(id: "front_angel_eyes", title: "Ангельские глазки", subtitle: "Кольца передней оптики"),
        .init(id: "front_position", title: "Габаритные огни", subtitle: "Передние габариты"),
        .init(id: "front_turn_left", title: "Левый поворотник", subtitle: "Левый передний указатель поворота"),
        .init(id: "front_turn_right", title: "Правый поворотник", subtitle: "Правый передний указатель поворота"),
        .init(id: "front_hazard", title: "Аварийная сигнализация", subtitle: "Одновременная работа поворотников"),
        .init(id: "front_fog", title: "Передние противотуманные фары", subtitle: "ПТФ"),
        .init(id: "front_cornering", title: "Подсветка поворотов", subtitle: "Cornering Lights"),
        .init(id: "front_flash", title: "Моргание дальним", subtitle: "Кратковременная световая сигнализация")
    ]

    static var all: [LightFunction] {
        front + rear
    }

    static let rear: [LightFunction] = [
        .init(id: "rear_position", title: "Задние габариты", subtitle: "Задние стояночные огни"),
        .init(id: "rear_brake", title: "Стоп-сигналы", subtitle: "Основные стоп-сигналы"),
        .init(id: "rear_third_brake", title: "Дополнительный стоп-сигнал", subtitle: "Третий стоп-сигнал"),
        .init(id: "rear_turn_left", title: "Левый задний поворотник", subtitle: "Левый задний указатель поворота"),
        .init(id: "rear_turn_right", title: "Правый задний поворотник", subtitle: "Правый задний указатель поворота"),
        .init(id: "rear_hazard", title: "Задняя аварийная сигнализация", subtitle: "Задние указатели поворота"),
        .init(id: "rear_reverse", title: "Фонари заднего хода", subtitle: "Белый свет заднего хода"),
        .init(id: "rear_fog", title: "Задний противотуманный фонарь", subtitle: "Задняя ПТФ"),
        .init(id: "rear_license_plate", title: "Подсветка номера", subtitle: "Освещение заднего номерного знака")
    ]
}
