import Foundation
import SwiftData

@Model
final class TaskLabel {
    var name: String
    var colorHex: String
    var isFavorite: Bool
    var sortOrder: Int?
    var supabaseId: String?
    var syncStatusRaw: String?
    var updatedAt: Date?
    var deletedAt: Date?

    var syncStatus: SyncStatus {
        get { syncStatusRaw.flatMap(SyncStatus.init) ?? .pending }
        set { syncStatusRaw = newValue.rawValue }
    }

    @Relationship(deleteRule: .nullify)
    var tasks: [GawinTask]

    init(
        name: String,
        colorHex: String = "#34C759",
        isFavorite: Bool = false
    ) {
        self.name = name
        self.colorHex = colorHex
        self.isFavorite = isFavorite
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
        self.tasks = []
    }
}
