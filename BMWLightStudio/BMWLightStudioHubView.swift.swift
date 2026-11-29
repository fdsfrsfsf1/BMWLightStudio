
import SwiftUI

struct BMWLightStudioHubView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header

                    NavigationLink {
                        BMWLightPanelView()
                    } label: {
                        hubCard(
                            title: "Управление светом",
                            subtitle: "Отдельные световые элементы",
                            symbol: "lightbulb"
                        )
                    }

                    NavigationLink {
                        BMWLightShowBuilderView()
                    } label: {
                        hubCard(
                            title: "Конструктор сценариев",
                            subtitle: "Создание собственных световых эффектов",
                            symbol: "slider.horizontal.3"
                        )
                    }

                    NavigationLink {
                        BMWLightShowLibraryView()
                    } label: {
                        hubCard(
                            title: "Мои сценарии",
                            subtitle: "Сохранённые световые последовательности",
                            symbol: "square.stack"
                        )
                    }

                    statusCard
                }
                .padding()
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("BMW Light Studio")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("BMW LIGHT")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("STUDIO")
                .font(.system(size: 14, weight: .medium))
                .tracking(5)
                .foregroundStyle(.orange)

            Text("Световые функции и сценарии для BMW")
                .font(.subheadline)
                .foregroundStyle(.gray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
    }

    private func hubCard(
        title: String,
        subtitle: String,
        symbol: String
    ) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(.orange)
                .frame(width: 48, height: 48)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.gray)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundStyle(.gray)
        }
        .padding(16)
        .background(Color(white: 0.10))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("СОСТОЯНИЕ ПРОЕКТА")
                .font(.caption.weight(.bold))
                .tracking(1.5)
                .foregroundStyle(.gray)

            statusRow("Интерфейс", value: "Готов", color: .green)
            statusRow("Сценарии", value: "Эмуляция", color: .orange)
            statusRow("BMW FRM1", value: "Не подключён", color: .red)

            Text("Управление светом автомобиля пока не активировано. Переключатели работают в режиме симуляции.")
                .font(.caption)
                .foregroundStyle(.gray)
                .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.10))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func statusRow(
        _ title: String,
        value: String,
        color: Color
    ) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.white)

            Spacer()

            Text(value)
                .foregroundStyle(color)
                .font(.subheadline.weight(.medium))
        }
    }
}
