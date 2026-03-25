import SwiftData
import SwiftUI

struct InboxView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AuthStateManager.self) private var auth
    @Query(
        filter: #Predicate<GawinTask> { $0.isInbox && !$0.isCompleted },
        sort: \GawinTask.sortOrder
    )
    private var tasks: [GawinTask]

    @State private var completionService: TaskCompletionService?

    var body: some View {
        Group {
            if tasks.isEmpty {
                EmptyStateView(
                    icon: "tray",
                    title: "Inbox is empty",
                    subtitle: "Quickly capture tasks — organize them later"
                )
            } else {
                List {
                    ForEach(tasks) { task in
                        NavigationLink {
                            TaskDetailView(task: task)
                        } label: {
                            TaskRowView(task: task) {
                                completionService?.completeTask(task)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                deleteTask(task)
                            } label: {
                                SwiftUI.Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                completionService?.completeTask(task)
                            } label: {
                                SwiftUI.Label("Done", systemImage: "checkmark")
                            }
                            .tint(.green)
                        }
                    }
                    .onMove { from, to in
                        var ordered = Array(tasks)
                        ordered.move(fromOffsets: from, toOffset: to)
                        for (index, task) in ordered.enumerated() {
                            task.sortOrder = index
                        }
                        try? modelContext.save()
                    }
                }
                .listStyle(.plain)
                .refreshable { await syncFromRemote() }
            }
        }
        .navigationTitle("Inbox")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ProfileView()
                } label: {
                    Image(systemName: "person.circle")
                }
            }
        }
        .task { completionService = TaskCompletionService(modelContext: modelContext) }
    }

    private func deleteTask(_ task: GawinTask) {
        let remoteId = task.supabaseId
        modelContext.delete(task)
        // Don't call save() — let SwiftData autosave to avoid crash during swipe animation
        if let remoteId {
            Task {
                let syncService = SupabaseSyncService(modelContext: modelContext, userId: auth.userId, accessToken: auth.accessToken)
                await syncService.deleteRemoteTask(supabaseId: remoteId)
            }
        }
    }

    private func syncFromRemote() async {
        let syncService = SupabaseSyncService(
            modelContext: modelContext,
            userId: auth.userId,
            accessToken: auth.accessToken
        )
        await syncService.syncAll()
    }
}

#Preview {
    NavigationStack {
        InboxView()
    }
    .modelContainer(PreviewContainer.sample)
}
