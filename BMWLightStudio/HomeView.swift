import SwiftUI
.foregroundStyle(.white)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(
            Color.white.opacity(0.045),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }
}

struct LightListView: View {
    let title: String
    let items: [LightFunction]

    @State private var enabledIDs: Set<String> = []

    var body: some View {
        List {
            Section {
                ForEach(items) { item in
                    LightFunctionRow(
                        item: item,
                        enabledIDs: $enabledIDs
                    )
                }
            } footer: {
                Text("Демонстрационные переключатели. Они не отправляют команды в автомобиль.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppColors.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LightFunctionRow: View {
    let item: LightFunction
    @Binding var enabledIDs: Set<String>

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.body.weight(.medium))

                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle(
                "",
                isOn: Binding(
                    get: {
                        enabledIDs.contains(item.id)
                    },
                    set: { value in
                        if value {
                            enabledIDs.insert(item.id)
                        } else {
                            enabledIDs.remove(item.id)
                        }
                    }
                )
            )
            .labelsHidden()
        }
        .padding(.vertical, 3)
    }
}

struct PlaceholderView: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.circle")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)

            Text(title)
                .font(.title2.bold())

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Text("В разработке")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Color.white.opacity(0.08),
                    in: Capsule()
                )
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColors.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
