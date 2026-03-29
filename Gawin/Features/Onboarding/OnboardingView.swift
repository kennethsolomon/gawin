import SwiftUI

struct OnboardingView: View {
    @Binding var isPresented: Bool
    @State private var currentPage = 0

    private let slides: [(icon: String, color: Color, title: String, subtitle: String)] = [
        (
            icon: "checkmark.circle.fill",
            color: .green,
            title: "Welcome to Gawin",
            subtitle: "Your personal task manager. Capture, organize, and complete tasks effortlessly."
        ),
        (
            icon: "keyboard.fill",
            color: Color.accentColor,
            title: "Smart Input",
            subtitle: "Type naturally — Gawin understands #projects, @labels, !!priority, and dates like \"tomorrow\" or \"end of month\"."
        ),
        (
            icon: "folder.fill",
            color: .blue,
            title: "Projects & Labels",
            subtitle: "Organize tasks into projects and tag them with labels. Filter your way to focus."
        ),
        (
            icon: "bubble.left.and.bubble.right.fill",
            color: .purple,
            title: "Works with Claude",
            subtitle: "Gawin connects to Claude AI — ask Claude to add tasks, check your schedule, or manage your projects naturally."
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $currentPage) {
                ForEach(slides.indices, id: \.self) { index in
                    slideView(slides[index])
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            actionButtons
                .padding(.horizontal, 32)
                .padding(.bottom, 48)
        }
        .background(Color(.systemBackground))
    }

    @ViewBuilder
    private func slideView(_ slide: (icon: String, color: Color, title: String, subtitle: String)) -> some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: slide.icon)
                .font(.system(size: 80))
                .foregroundStyle(slide.color)
                .padding(.bottom, 8)
            Text(slide.title)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text(slide.subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
            Spacer()
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        let isLast = currentPage == slides.count - 1
        HStack {
            if !isLast {
                Button("Skip") {
                    finish()
                }
                .foregroundStyle(.secondary)
                Spacer()
            }
            Button(isLast ? "Get Started" : "Next") {
                if isLast {
                    finish()
                } else {
                    withAnimation {
                        currentPage += 1
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private func finish() {
        isPresented = false
    }
}
