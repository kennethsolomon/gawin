import Foundation
import SwiftData

@Model
final class Project {
    var name: String
    var colorHex: String
    var icon: String
    var isFavorite: Bool
    var sortOrder: Int
    var isLocked: Bool?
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
        colorHex: String = "#007AFF",
        icon: String = "folder",
        isFavorite: Bool = false
    ) {
        self.name = name
        self.colorHex = colorHex
        self.icon = icon
        self.isFavorite = isFavorite
        self.sortOrder = 0
        self.syncStatusRaw = SyncStatus.pending.rawValue
        self.updatedAt = .now
        self.tasks = []
    }
}
