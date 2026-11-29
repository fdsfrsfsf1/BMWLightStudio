
import SwiftUI

struct BMWLightStudioHubView: View {

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

                header

                VStack(spacing: 12) {
                    NavigationLink {
                        BMWLightPanelView()
                    } label: {
                        hubTile(
                            title: "Управление светом",
                            subtitle: "Переключение световых элементов",
                            symbol: "light.beacon.max.fill"
                        )
                    }

                    NavigationLink {
                        BMWLightShowBuilderView()
                    } label: {
                        hubTile(
                            title: "Создать сценарий",
                            subtitle: "Настройка последовательности света",
                            symbol: "slider.horizontal.3"
                        )
                    }

                    NavigationLink {
                        BMWLightShowLibraryView()
                    } label: {
                        hubTile(
                            title: "Мои сценарии",
                            subtitle: "Сохранённые световые шоу",
                            symbol: "square.stack.3d.up.fill"
                        )
                    }
                }

                statusCard
            }
            .padding(20)
        }
        .background(Color.black)
        .foregroundStyle(.white)
        .navigationTitle("Light Studio")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("BMW LIGHT")
                .font(.system(size: 12, weight: .bold))
                .tracking(3)
                .foregroundStyle(.orange)

            Text("Studio")
                .font(.system(size: 36, weight: .bold))

            Text("Световые функции и сценарии BMW E90")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    private func hubTile(
        title: String,
        subtitle: String,
        symbol: String
    ) -> some View {
        HStack(spacing: 15) {
            Image(systemName: symbol)
                .font(.system(size: 22))
                .foregroundStyle(.orange)
                .frame(width: 48, height: 48)
                .background(
                    Color.orange.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 14)
                )

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.gray)
        }
        .padding(16)
        .background(
            Color.white.opacity(0.06),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("СОСТОЯНИЕ ПРОЕКТА")
                .font(.caption.bold())
                .tracking(1.5)
                .foregroundStyle(.secondary)

            statusRow(
                title: "Интерфейс",
                value: "Готов",
                color: .green
            )

            statusRow(
                title: "Сценарии",
                value: "Эмуляция",
                color: .orange
            )

            statusRow(
                title: "BMW FRM1",
                value: "Не подключён",
                color: .red
            )

            Divider()
                .overlay(Color.white.opacity(0.1))

            Text("Реальное управление светом будет активировано после подтверждения протокола связи с FRM1.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(
            Color.white.opacity(0.045),
            in: RoundedRectangle(cornerRadius: 18)
        )
    }

    private func statusRow(
        title: String,
        value: String,
        color: Color
    ) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)

            Spacer()

            Circle()
                .fill(color)
                .frame(width: 7, height: 7)

            Text(value)
                .font(.caption.weight(.medium))
                .foregroundStyle(color)
        }
    }
}
