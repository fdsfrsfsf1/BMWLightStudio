
import Foundation
import Combine

// MARK: - Light show step

struct BMWLightShowStep: Identifiable {
    let id = UUID()
    let enabledLights: Set<BMWLightElement>
    let durationMilliseconds: UInt64

    init(
        enabledLights: Set<BMWLightElement>,
        durationMilliseconds: UInt64
    ) {
        self.enabledLights = enabledLights
        self.durationMilliseconds = durationMilliseconds
    }
}

// MARK: - Light show preset

struct BMWLightShowPreset: Identifiable {
    let id = UUID()
    let name: String
    let steps: [BMWLightShowStep]

    var totalDurationMilliseconds: UInt64 {
        steps.reduce(0) {
            $0 + $1.durationMilliseconds
        }
    }

    static let frontStrobe = BMWLightShowPreset(
        name: "Front Strobe",
        steps: [
            BMWLightShowStep(
                enabledLights: [.angelEyes, .leftTurnSignal],
                durationMilliseconds: 150
            ),
            BMWLightShowStep(
                enabledLights: [.angelEyes, .rightTurnSignal],
                durationMilliseconds: 150
            ),
            BMWLightShowStep(
                enabledLights: [.leftTurnSignal],
                durationMilliseconds: 150
            ),
            BMWLightShowStep(
                enabledLights: [.rightTurnSignal],
                durationMilliseconds: 150
            ),
            BMWLightShowStep(
                enabledLights: [],
                durationMilliseconds: 250
            )
        ]
    )

    static let alternatingFog = BMWLightShowPreset(
        name: "Fog Alternation",
        steps: [
            BMWLightShowStep(
                enabledLights: [.fogLights],
                durationMilliseconds: 300
            ),
            BMWLightShowStep(
                enabledLights: [],
                durationMilliseconds: 200
            ),
            BMWLightShowStep(
                enabledLights: [.fogLights, .angelEyes],
                durationMilliseconds: 300
            ),
            BMWLightShowStep(
                enabledLights: [],
                durationMilliseconds: 200
            )
        ]
    )

    static let allPresets: [BMWLightShowPreset] = [
        .frontStrobe,
        .alternatingFog
    ]
}

// MARK: - Light show engine

@MainActor
final class BMWLightShowEngine: ObservableObject {

    @Published private(set) var isPlaying = false
    @Published private(set) var currentStep = 0
    @Published private(set) var currentPresetName = ""
    @Published private(set) var status = "Готов"
    @Published private(set) var completedCycles = 0

    private let lightController: BMWVirtualLightController
    private var playbackTask: Task<Void, Never>?

    init(lightController: BMWVirtualLightController) {
        self.lightController = lightController
    }

    func play(
        _ preset: BMWLightShowPreset,
        repeatCount: Int = 1
    ) {
        stop()

        guard !preset.steps.isEmpty else {
            status = "Нет шагов сценария"
            return
        }

        guard repeatCount > 0 else {
            status = "Некорректное количество повторов"
            return
        }

        currentPresetName = preset.name
        currentStep = 0
        completedCycles = 0
        isPlaying = true
        status = "Воспроизведение"

        playbackTask = Task { [weak self] in
            guard let self else { return }

            for cycle in 0..<repeatCount {
                for (index, step) in preset.steps.enumerated() {
                    if Task.isCancelled {
                        return
                    }

                    self.currentStep = index + 1

                    self.apply(step)

                    do {
                        try await Task.sleep(
                            nanoseconds: step.durationMilliseconds * 1_000_000
                        )
                    } catch {
                        return
                    }
                }

                self.completedCycles = cycle + 1
            }

            self.lightController.turnEverythingOff()
            self.isPlaying = false
            self.status = "Завершено"
            self.playbackTask = nil
        }
    }

    func stop() {
        playbackTask?.cancel()
        playbackTask = nil

        lightController.turnEverythingOff()

        isPlaying = false
        currentStep = 0
        status = "Остановлено"
    }

    private func apply(_ step: BMWLightShowStep) {
        for element in BMWLightElement.allCases {
            lightController.setLight(
                element,
                enabled: step.enabledLights.contains(element)
            )
        }
    }
}
