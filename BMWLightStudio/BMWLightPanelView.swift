
import SwiftUI

struct BMWLightPanelView: View {

    @StateObject private var controller = BMWVirtualLightController()

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

                header

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(BMWLightElement.allCases) { element in
                        lightCard(element)
                    }
                }

                Button {
                    controller.turnEverythingOff()
                } label: {
                    HStack {
                        Image(systemName: "power")
                        Text("ВЫКЛЮЧИТЬ ВСЁ")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .background(Color.red.opacity(0.13))
                    .foregroundStyle(.red)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                logSection
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("Управление светом")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("BMW LIGHT CONTROL")
                .font(.system(size: 11, weight: .bold))
                .tracking(2)
                .foregroundStyle(.secondary)

            Text("Световые элементы")
                .font(.system(size: 25, weight: .bold))

            HStack(spacing: 7) {
                Circle()
                    .fill(.orange)
                    .frame(width: 7, height: 7)

                Text("РЕЖИМ ЭМУЛЯЦИИ")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lightCard(_ element: BMWLightElement) -> some View {
        let enabled = controller.isEnabled(element)

        return Button {
            controller.toggle(element)
        } label: {
            VStack(alignment: .leading, spacing: 16) {

                HStack {
                    Image(systemName: icon(for: element))
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(enabled ? .yellow : .secondary)

                    Spacer()

                    Circle()
                        .fill(enabled ? Color.green : Color.gray.opacity(0.4))
                        .frame(width: 8, height: 8)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(element.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)

                    Text(enabled ? "ВКЛЮЧЕНО" : "ВЫКЛЮЧЕНО")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(enabled ? .green : .secondary)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, minHeight: 105, alignment: .leading)
            .background(
                enabled
                ? Color.green.opacity(0.09)
                : Color.secondary.opacity(0.07)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        enabled ? Color.green.opacity(0.35) : Color.clear,
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
    }

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ЖУРНАЛ")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.5)

                Spacer()

                Text("\(controller.log.count) событий")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(controller.log.prefix(10).enumerated()), id: \.offset) { _, entry in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(Color.secondary.opacity(0.5))
                        .frame(width: 5, height: 5)
                        .padding(.top, 5)

                    Text(entry)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    Spacer()
                }
            }
        }
        .padding(.top, 5)
    }

    private func icon(for element: BMWLightElement) -> String {
        switch element {
        case .angelEyes:
            return "circle.dotted"
        case .lowBeam:
            return "light.lowbeam"
        case .highBeam, .daytimeRunningLights, .headlightFlash:
            return "light.highbeam"
        case .frontPositionLights, .rearPositionLights, .licensePlateLight:
            return "lightbulb"
        case .leftTurnSignal, .rearLeftTurnSignal:
            return "arrow.left"
        case .rightTurnSignal, .rearRightTurnSignal:
            return "arrow.right"
        case .hazardLights, .rearHazardLights:
            return "arrow.left.arrow.right"
        case .fogLights, .rearFogLight:
            return "light.fog"
        case .corneringLights:
            return "arrow.turn.up.left"
        case .brakeLights, .thirdBrakeLight, .brakeForceDisplay:
            return "stoplight"
        case .reverseLights:
            return "arrow.down"
        }
    }
}
