import Foundation
import SwiftData

@Model
final class RecurringRule {
    var frequency: RecurrenceFrequency
    var interval: Int
    var daysOfWeek: [Int] // 1=Sunday ... 7=Saturday (Calendar.weekday)
    var endDate: Date?
    var supabaseId: String?
    var syncStatusRaw: String?
    var updatedAt: Date?
    var deletedAt: Date?

    var syncStatus: SyncStatus {
        get { syncStatusRaw.flatMap(SyncStatus.init) ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    var task: GawinTask?

    init(
        frequency: RecurrenceFrequency,
        interval: Int = 1,
        daysOfWeek: [Int] = [],
        endDate: Date? = nil
    ) {
        self.frequency = frequency
        self.interval = interval
        self.daysOfWeek = daysOfWeek
        self.endDate = endDate
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
    }
}
