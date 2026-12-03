import Foundation

struct LightFunction: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    var enabled: Bool = false
}

enum LightCatalog {
    static let front: [LightFunction] = [
        .init(id: "low_beam", title: "Ближний свет", subtitle: "Основной свет"),
        .init(id: "high_beam", title: "Дальний свет", subtitle: "Основной свет"),
        .init(id: "angel_eyes", title: "Ангельские глазки", subtitle: "Габаритный свет"),
        .init(id: "front_position", title: "Передние габариты", subtitle: "Габаритный свет"),
        .init(id: "left_turn", title: "Передний левый поворотник", subtitle: "Указатели поворота"),
        .init(id: "right_turn", title: "Передний правый поворотник", subtitle: "Указатели поворота"),
        .init(id: "hazard", title: "Передняя аварийная сигнализация", subtitle: "Указатели поворота"),
        .init(id: "front_fog", title: "Передние ПТФ", subtitle: "Дополнительный свет"),
        .init(id: "cornering", title: "Подсветка поворотов", subtitle: "Дополнительный свет"),
        .init(id: "welcome", title: "Welcome Light (передняя оптика)", subtitle: "Сценарии освещения"),
        .init(id: "follow_me", title: "Follow Me Home", subtitle: "Сценарии освещения"),
        .init(id: "flash", title: "Моргание дальним", subtitle: "Ручное управление"),
        .init(id: "parking_left", title: "Стояночный свет слева", subtitle: "Стояночный свет"),
        .init(id: "parking_right", title: "Стояночный свет справа", subtitle: "Стояночный свет")
    ]

    static let rear: [LightFunction] = [
        .init(id: "rear_position", title: "Задние габариты", subtitle: "Основной свет"),
        .init(id: "brake", title: "Стоп-сигналы", subtitle: "Основной свет"),
        .init(id: "third_brake", title: "Дополнительный стоп-сигнал", subtitle: "Основной свет"),
        .init(id: "rear_fog", title: "Задний противотуманный", subtitle: "Дополнительный свет"),
        .init(id: "reverse", title: "Фонари заднего хода", subtitle: "Дополнительный свет"),
        .init(id: "rear_left_turn", title: "Задний левый поворотник", subtitle: "Указатели поворота"),
        .init(id: "rear_right_turn", title: "Задний правый поворотник", subtitle: "Указатели поворота"),
        .init(id: "rear_hazard", title: "Задняя аварийная сигнализация", subtitle: "Указатели поворота"),
        .init(id: "inner_left", title: "Внутренний левый фонарь", subtitle: "Задняя оптика"),
        .init(id: "inner_right", title: "Внутренний правый фонарь", subtitle: "Задняя оптика"),
        .init(id: "license", title: "Подсветка номера", subtitle: "Дополнительный свет"),
        .init(id: "welcome_rear", title: "Welcome Light (задняя оптика)", subtitle: "Сценарии освещения")
    ]
}
