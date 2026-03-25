import Foundation
import SwiftData

@Model
final class Attachment {
    var type: AttachmentType
    var urlString: String
    var data: Data?

    @Relationship(inverse: \GawinTask.attachments)
    var task: GawinTask?

    init(type: AttachmentType, urlString: String = "", data: Data? = nil) {
        self.type = type
        self.urlString = urlString
        self.data = data
    }
}
