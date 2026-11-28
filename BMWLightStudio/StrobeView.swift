import SwiftUI

struct StrobeView: View {
    @State private var isHolding = false

    var body: some View {
        VStack(spacing: 28) {

            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("BMW LIGHT STUDIO")
                        .font(.caption)
                        .tracking(2)

                    Text("Front Strobe")
                        .font(.largeTitle.bold())
                }

                Spacer()

                Circle()
                    .fill(Color.orange)
                    .frame(width: 8, height: 8)
            }

            Spacer()

            Image(systemName: "light.beacon.max.fill")
                .font(.system(size: 76))
                .foregroundStyle(isHolding ? .orange : .secondary)
                .symbolEffect(.pulse, isActive: isHolding)

            VStack(spacing: 8) {
                Text(isHolding ? "АКТИВНО" : "ГОТОВО К ЗАПУСКУ")
                    .font(.headline)
                    .tracking(2)

                Text("Передние фары · Импульсный режим")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                // Пока только интерфейс.
            } label: {
                Text("УДЕРЖИВАЙ ДЛЯ ВСПЫШЕК")
                    .font(.headline)
                    .tracking(1)
                    .frame(maxWidth: .infinity)
                    .frame(height: 76)
                    .background(Color.white)
                    .foregroundStyle(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        isHolding = true
                    }
                    .onEnded { _ in
                        isHolding = false
                    }
            )

            Text("FRM1 · BMW E90 · 2006")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .background(Color.black)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }
}
