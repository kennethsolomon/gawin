import Foundation
import SwiftData

@Model
final class HabitCheckIn {
    var date: Date
    var completedCount: Int
    var notes: String?
    var supabaseId: String?
    var syncStatusRaw: String?
    var updatedAt: Date?
    var deletedAt: Date?

    var habit: Habit?

    var syncStatus: SyncStatus {
        get { SyncStatus(rawValue: syncStatusRaw ?? "") ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    init(date: Date, completedCount: Int = 1, notes: String? = nil) {
        self.date = Calendar.current.startOfDay(for: date)
        self.completedCount = completedCount
        self.notes = notes
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
    }
}
