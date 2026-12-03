//
//  ClipModel.swift
//  Shared between Clipboard App & Keyboard Extension
//

import Foundation

public struct ClipModel: Identifiable, Codable, Equatable {
    public let id: String
    public var text: String
    /// File name of the saved photo inside the App Group container (nil for text/link clips).
    /// Photos are stored as files instead of base64 in UserDefaults so the keyboard stays
    /// under iOS's extension memory limit.
    public var imageFileName: String?
    public var timestamp: Date
    public var category: String   // "text", "link", "email", "address", "code", "image"
    public var pinned: Bool

    public var isImage: Bool { imageFileName != nil }

    public init(id: String = UUID().uuidString,
                text: String,
                imageFileName: String? = nil,
                timestamp: Date = Date(),
                category: String = "text",
                pinned: Bool = false) {
        self.id = id
        self.text = text
        self.imageFileName = imageFileName
        self.timestamp = timestamp
        self.category = category
        self.pinned = pinned
    }
}
