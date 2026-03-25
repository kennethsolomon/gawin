import Foundation
import SwiftData

@Model
final class TaskLabel {
    var name: String
    var colorHex: String
    var isFavorite: Bool
    var supabaseId: String?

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
        self.tasks = []
    }
}
