.background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Запуск

    private var playbackButton: some View {
        Button {
            if isPlaying {
                stopPlayback()
            } else {
                startPlayback()
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")

                Text(isPlaying ? "ОСТАНОВИТЬ" : "ЗАПУСТИТЬ СЦЕНАРИЙ")
                    .font(.headline)
                    .tracking(1)
            }
            .foregroundStyle(isPlaying ? .white : .black)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(isPlaying ? Color.red : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .disabled(steps.isEmpty)
    }

    // MARK: - Управление шагами

    private func addStep(_ element: LightElement) {
        guard steps.count < 20, !isPlaying else { return }
        steps.append(LightShowStep(element: element))
    }

    private func removeStep(_ step: LightShowStep) {
        guard !isPlaying else { return }
        steps.removeAll { $0.id == step.id }
    }

    private func moveStep(_ step: LightShowStep, offset: Int) {
        guard !isPlaying,
              let index = steps.firstIndex(where: { $0.id == step.id })
        else { return }

        let newIndex = index + offset

        guard steps.indices.contains(newIndex) else { return }

        steps.swapAt(index, newIndex)
    }

    // MARK: - Движок сценария

    private func startPlayback() {
        guard !steps.isEmpty, !isPlaying else { return }

        isPlaying = true

        let sequence = steps
        let delay = speed.duration
        let shouldRepeat = repeats

        playbackTask = Task {
            repeat {
                for step in sequence {
                    if Task.isCancelled { return }

                    await MainActor.run {
                        activeStepID = step.id
                    }

                    try? await Task.sleep(nanoseconds: delay)

                    if Task.isCancelled { return }
                }
            } while shouldRepeat && !Task.isCancelled

            await MainActor.run {
                isPlaying = false
                activeStepID = nil
                playbackTask = nil
            }
        }
    }

    private func stopPlayback() {
        playbackTask?.cancel()
        playbackTask = nil
        isPlaying = false
        activeStepID = nil
    }
}
