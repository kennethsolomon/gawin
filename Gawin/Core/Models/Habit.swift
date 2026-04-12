import Foundation
import SwiftData

@Model
final class Habit {
    var name: String
    var frequencyRaw: String
    var colorHex: String
    var icon: String
    var cueNote: String?
    var rewardNote: String?
    var targetCount: Int
    var reminderTime: Date?
    var supabaseId: String?
    var syncStatusRaw: String?
    var updatedAt: Date?
    var deletedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \HabitCheckIn.habit)
    var checkIns: [HabitCheckIn] = []

    var frequency: HabitFrequency {
        get { HabitFrequency(rawValue: frequencyRaw) ?? .daily }
        set { frequencyRaw = newValue.rawValue }
    }

    var syncStatus: SyncStatus {
        get { SyncStatus(rawValue: syncStatusRaw ?? "") ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    init(
        name: String,
        frequency: HabitFrequency = .daily,
        colorHex: String = "#34C759",
        icon: String = "checkmark.circle",
        cueNote: String? = nil,
        rewardNote: String? = nil,
        targetCount: Int = 1,
        reminderTime: Date? = nil
    ) {
        self.name = name
        self.frequencyRaw = frequency.rawValue
        self.colorHex = colorHex
        self.icon = icon
        self.cueNote = cueNote
        self.rewardNote = rewardNote
        self.targetCount = targetCount
        self.reminderTime = reminderTime
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
    }
}
