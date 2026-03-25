import SwiftUI

struct TabRootView: View {
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("accentColorHex") private var accentColorHex = ""
    @State private var selectedTab: AppTab = .inbox
    @State private var showAddTask = false

    private var colorScheme: ColorScheme? {
        switch appearanceMode {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some View {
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
            }

            FloatingAddButton {
                showAddTask = true
            }
            .padding(.trailing, 20)
            .padding(.bottom, 70)
        }
        .sheet(isPresented: $showAddTask) {
            AddTaskSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .tint(accentColorHex.isEmpty ? nil : Color(hex: accentColorHex))
        .preferredColorScheme(colorScheme)
        .onReceive(NotificationCenter.default.publisher(for: .showAddTask)) { _ in
            showAddTask = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .showSearch)) { _ in
            selectedTab = .browse
        }
    }
}

#Preview {
    TabRootView()
        .modelContainer(PreviewContainer.sample)
}
