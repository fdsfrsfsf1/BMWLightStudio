
import Foundation

// MARK: - Light Function

struct LightFunction: Identifiable {
    let id: String
    let title: String
    let subtitle: String
}

// MARK: - Light Catalog

enum LightCatalog {

    // MARK: Front Lighting

    static let front: [LightFunction] = [

        LightFunction(
            id: "front_low_beam",
            title: "Ближний свет",
            subtitle: "Основной ближний свет фар"
        ),

        LightFunction(
            id: "front_high_beam",
            title: "Дальний свет",
            subtitle: "Основной дальний свет"
        ),

        LightFunction(
            id: "front_daytime_running",
            title: "Дневные ходовые огни",
            subtitle: "DRL"
        ),

        LightFunction(
            id: "front_angel_eyes",
            title: "Ангельские глазки",
            subtitle: "Кольца передней оптики"
        ),

        LightFunction(
            id: "front_position",
            title: "Габаритные огни",
            subtitle: "Передние габариты"
        ),

        LightFunction(
            id: "front_turn_left",
            title: "Левый поворотник",
            subtitle: "Левый передний указатель поворота"
        ),

        LightFunction(
            id: "front_turn_right",
            title: "Правый поворотник",
            subtitle: "Правый передний указатель поворота"
        ),

        LightFunction(
            id: "front_hazard",
            title: "Аварийная сигнализация",
            subtitle: "Одновременная работа поворотников"
        ),

        LightFunction(
            id: "front_fog",
            title: "Передние противотуманные фары",
            subtitle: "ПТФ"
        ),

        LightFunction(
            id: "front_cornering",
            title: "Подсветка поворотов",
            subtitle: "Cornering Lights"
        ),

        LightFunction(
            id: "front_flash",
            title: "Моргание дальним",
            subtitle: "Кратковременная световая сигнализация"
        )
    ]

    // MARK: Rear Lighting

    static let rear: [LightFunction] = [

        LightFunction(
            id: "rear_position",
            title: "Задние габариты",
            subtitle: "Задние стояночные огни"
        ),

        LightFunction(
            id: "rear_brake",
            title: "Стоп-сигналы",
            subtitle: "Основные стоп-сигналы"
        ),

        LightFunction(
            id: "rear_third_brake",
            title: "Дополнительный стоп-сигнал",
            subtitle: "Третий стоп-сигнал"
        ),

        LightFunction(
            id: "rear_turn_left",
            title: "Левый поворотник",
            subtitle: "Левый задний указатель поворота"
        ),

        LightFunction(
            id: "rear_turn_right",
            title: "Правый поворотник",
            subtitle: "Правый задний указатель поворота"
        ),

        LightFunction(
            id: "rear_hazard",
            title: "Аварийная сигнализация",
            subtitle: "Задние указатели поворота"
        ),

        LightFunction(
            id: "rear_reverse",
            title: "Фонари заднего хода",
            subtitle: "Белый свет заднего хода"
        ),

        LightFunction(
            id: "rear_fog",
            title: "Задний противотуманный фонарь",
            subtitle: "Задняя ПТФ"
        ),

        LightFunction(
            id: "rear_license_plate",
            title: "Подсветка номера",
            subtitle: "Освещение заднего номерного знака"
        )
    ]
}
