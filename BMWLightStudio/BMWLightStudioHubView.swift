
import SwiftUI

struct BMWLightStudioHubView: View {

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

                header

                navigationSection

                statusSection
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("BMW Light Studio")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("BMW E90 · FRM1")
                .font(.system(size: 10, weight: .bold))
                .tracking(2)
                .foregroundStyle(.secondary)

            Text("Light Studio")
                .font(.system(size: 30, weight: .bold))

            Text("Управление светом и создание световых сценариев.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    // MARK: - Navigation

    private var navigationSection: some View {
        VStack(spacing: 10) {

            NavigationLink {
                BMWLightPanelView()
            } label: {
                menuItem(
                    title: "Управление светом",
                    subtitle: "Отдельные световые элементы",
                    icon: "lightbulb"
                )
            }

            NavigationLink {
                BMWLightShowBuilderView()
            } label: {
                menuItem(
                    title: "Редактор шоу",
                    subtitle: "Создание собственных последовательностей",
                    icon: "slider.horizontal.3"
                )
            }

            NavigationLink {
                BMWLightShowLibraryView()
            } label: {
                menuItem(
                    title: "Мои сценарии",
                    subtitle: "Сохранённые световые шоу",
                    icon: "square.stack"
                )
            }
        }
        .buttonStyle(.plain)
    }

    private func menuItem(
        title: String,
        subtitle: String,
        icon: String
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 42, height: 42)
                .background(Color.secondary.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 11))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .contentShape(Rectangle())
    }

    // MARK: - Status

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("СИСТЕМА")
                .font(.system(size: 10, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Circle()
                    .fill(.orange)
                    .frame(width: 7, height: 7)

                Text("Световые сценарии: эмуляция")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Circle()
                    .fill(.gray)
                    .frame(width: 7, height: 7)

                Text("Реальное управление FRM1: не подключено")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}
