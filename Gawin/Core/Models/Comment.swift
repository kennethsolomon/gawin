import Foundation
import SwiftData

@Model
final class Comment {
    var text: String
    var createdAt: Date

    @Relationship(inverse: \GawinTask.comments)
    var task: GawinTask?

    init(text: String) {
        self.text = text
        self.createdAt = .now
    }
}
