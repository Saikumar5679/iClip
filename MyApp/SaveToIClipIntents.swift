//
//  SaveToIClipIntents.swift
//  Add to the MAIN APP target only (not the keyboard extension).
//
//  Lets the Shortcuts app / Back Tap / Action Button save the clipboard into iClip
//  in the background, without opening iClip and without the "pasted from" notice.
//

import AppIntents
import Foundation
import UniformTypeIdentifiers

@available(iOS 16.0, *)
struct SaveToIClipIntent: AppIntent {
    static var title: LocalizedStringResource = "Save to iClip"
    static var description = IntentDescription("Saves text or a link into your iClip clipboard history.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Text or Link")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$text) to iClip")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        ClipboardManager.shared.loadClips()
        ClipboardManager.shared.addClip(text: text)
        return .result()
    }
}

@available(iOS 16.0, *)
struct SavePhotoToIClipIntent: AppIntent {
    static var title: LocalizedStringResource = "Save Photo to iClip"
    static var description = IntentDescription("Saves a photo into your iClip clipboard history.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Photo", supportedContentTypes: [.image])
    var photo: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$photo) to iClip")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        _ = ClipboardManager.shared.addPhoto(data: photo.data)
        return .result()
    }
}

@available(iOS 16.0, *)
struct IClipShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveToIClipIntent(),
            phrases: ["Save to \(.applicationName)"],
            shortTitle: "Save to iClip",
            systemImageName: "doc.on.clipboard"
        )
        AppShortcut(
            intent: SavePhotoToIClipIntent(),
            phrases: ["Save photo to \(.applicationName)"],
            shortTitle: "Save Photo to iClip",
            systemImageName: "photo.on.rectangle"
        )
    }
}
