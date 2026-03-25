import SwiftUI

struct FocusTimerView: View {
    let task: GawinTask
    @Environment(\.dismiss) private var dismiss

    @State private var timeRemaining: Int = 25 * 60
    @State private var isRunning = false
    @State private var isBreak = false
    @State private var sessionsCompleted = 0
    @State private var timer: Timer?

    private let workDuration = 25 * 60
    private let breakDuration = 5 * 60

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Spacer()

                // Task info
                VStack(spacing: 8) {
                    Text(isBreak ? "Break Time" : "Focus")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isBreak ? .green : Color.accentColor)
                    Text(task.title)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }

                // Timer ring
                ZStack {
                    Circle()
                        .stroke(Color(.systemGray5), lineWidth: 8)
                        .frame(width: 220, height: 220)

                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            isBreak ? Color.green : Color.accentColor,
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .frame(width: 220, height: 220)
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: progress)

                    VStack(spacing: 4) {
                        Text(timeString)
                            .font(.system(size: 48, weight: .light, design: .monospaced))
                        Text(isBreak ? "break" : "focus")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // Sessions counter
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { i in
                        Circle()
                            .fill(i < sessionsCompleted ? Color.accentColor : Color(.systemGray4))
                            .frame(width: 10, height: 10)
                    }
                }

                Spacer()

                // Controls
                HStack(spacing: 32) {
                    Button {
                        resetTimer()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .frame(width: 56, height: 56)
                            .background(Color(.systemGray5))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Reset timer")

                    Button {
                        toggleTimer()
                    } label: {
                        Image(systemName: isRunning ? "pause.fill" : "play.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                            .background(isBreak ? .green : Color.accentColor)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel(isRunning ? "Pause timer" : "Start timer")

                    Button {
                        skipPhase()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .frame(width: 56, height: 56)
                            .background(Color(.systemGray5))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Skip phase")
                }

                Spacer()
            }
            .padding(.horizontal, 24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        stopTimer()
                        dismiss()
                    }
                }
            }
        }
        .onDisappear { stopTimer() }
    }

    // MARK: - Timer Logic

    private var progress: CGFloat {
        let total = isBreak ? breakDuration : workDuration
        return CGFloat(total - timeRemaining) / CGFloat(total)
    }

    private var timeString: String {
        let minutes = timeRemaining / 60
        let seconds = timeRemaining % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func toggleTimer() {
        if isRunning {
            pauseTimer()
        } else {
            startTimer()
        }
    }

    private func startTimer() {
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if timeRemaining > 0 {
                timeRemaining -= 1
            } else {
                phaseComplete()
            }
        }
    }

    private func pauseTimer() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    private func stopTimer() {
        pauseTimer()
    }

    private func resetTimer() {
        pauseTimer()
        timeRemaining = isBreak ? breakDuration : workDuration
    }

    private func skipPhase() {
        pauseTimer()
        phaseComplete()
    }

    private func phaseComplete() {
        pauseTimer()
        HapticManager.success()
        if isBreak {
            isBreak = false
            timeRemaining = workDuration
        } else {
            sessionsCompleted += 1
            isBreak = true
            timeRemaining = breakDuration
        }
    }
}

#Preview {
    FocusTimerView(task: GawinTask(title: "Review pull requests"))
}
