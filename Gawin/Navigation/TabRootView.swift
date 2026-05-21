import SwiftUI

struct TabRootView: View {
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColorHex") private var accentColorHex = ""
    @State private var selectedTab: AppTab = .inbox
    @State private var showAddTask = false
    @State private var keyboard = KeyboardObserver()
    @Environment(NavigationContextService.self) private var navigationContext

    private var colorScheme: ColorScheme? {
        switch appearanceMode {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    private var contextualInitialDate: Date? {
        selectedTab == .today ? Date.now.startOfDay : nil
    }

    private var contextualInitialProject: Project? {
        guard let project = navigationContext.currentProject, project.deletedAt == nil else { return nil }
        return project
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: .bottomTrailing) {
                TabView(selection: $selectedTab) {
                    Tab(AppTab.inbox.rawValue, systemImage: AppTab.inbox.icon, value: .inbox) {
                        NavigationStack {
                            InboxView()
                        }
                    }

                    Tab(AppTab.today.rawValue, systemImage: AppTab.today.icon, value: .today) {
                        NavigationStack {
                            TodayView()
                        }
                    }

                    Tab(AppTab.upcoming.rawValue, systemImage: AppTab.upcoming.icon, value: .upcoming) {
                        NavigationStack {
                            UpcomingView()
                        }
                    }

                    Tab(AppTab.browse.rawValue, systemImage: AppTab.browse.icon, value: .browse) {
                        NavigationStack {
                            BrowseView()
                        }
                    }

                    Tab(AppTab.insights.rawValue, systemImage: AppTab.insights.icon, value: .insights) {
                        NavigationStack {
                            InsightsView()
                        }
                    }
                }

                if !showAddTask {
                    FloatingAddButton {
                        withAnimation(.easeOut(duration: 0.3)) {
                            showAddTask = true
                        }
                    }
                    .padding(.trailing, 20)
                    .padding(.bottom, 100)
                }
            }

            if showAddTask {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                        .onTapGesture {
                            dismissAddTask()
                        }

                    AddTaskSheet(
                        isPresented: $showAddTask,
                        initialDate: contextualInitialDate,
                        initialProject: contextualInitialProject
                    )
                    .padding(.bottom, keyboard.keyboardHeight)
                }
                .ignoresSafeArea(edges: .bottom)
                .animation(.easeOut(duration: 0.25), value: keyboard.keyboardHeight)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .bottom).combined(with: .opacity)
                ))
            }

            #if targetEnvironment(macCatalyst)
            Button("") {
                guard !showAddTask else { return }
                withAnimation(.easeOut(duration: 0.3)) {
                    showAddTask = true
                }
            }
            .keyboardShortcut("q", modifiers: [])
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
            #endif
        }
        .ignoresSafeArea(.keyboard)
        .tint(accentColorHex.isEmpty ? nil : Color(hex: accentColorHex))
        .preferredColorScheme(colorScheme)
        .onReceive(NotificationCenter.default.publisher(for: .showAddTask)) { _ in
            withAnimation(.easeOut(duration: 0.3)) {
                showAddTask = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showSearch)) { _ in
            selectedTab = .browse
        }
        .onAppear {
            if PendingActionService.shared.consumePendingAddTask() {
                withAnimation(.easeOut(duration: 0.3)) {
                    showAddTask = true
                }
            }
        }
    }

    private func dismissAddTask() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.easeOut(duration: 0.3)) {
            showAddTask = false
        }
    }
}

#Preview {
    TabRootView()
        .modelContainer(PreviewContainer.sample)
        .environment(NavigationContextService())
}
