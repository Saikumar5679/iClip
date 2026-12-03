//
//  ClipboardManager.swift
//  Shared Data Manager (used by the app AND the keyboard extension)
//

import Foundation
import UIKit
import Combine
import ImageIO
import CryptoKit

// MARK: - Photo storage (files in the App Group container)

enum ClipImageStore {
    private static let cache = NSCache<NSString, UIImage>()

    static var directory: URL? {
        guard let base = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ClipboardManager.appGroupName) else { return nil }
        let dir = base.appendingPathComponent("ClipImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Downsamples the image (never fully decodes a huge photo, keeps the keyboard under its
    /// memory limit), saves a full copy + small thumbnail. Returns the file name.
    static func save(imageData: Data) -> String? {
        guard let dir = directory,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil) else { return nil }

        func jpeg(maxPixel: Int) -> Data? {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return UIImage(cgImage: cg).jpegData(compressionQuality: 0.85)
        }

        guard let full = jpeg(maxPixel: 1600), let thumb = jpeg(maxPixel: 240) else { return nil }

        // File name = hash of content, so copying the same photo twice is de-duplicated.
        let hash = SHA256.hash(data: full).map { String(format: "%02x", $0) }.joined()
        let name = String(hash.prefix(24)) + ".jpg"

        let fullURL = dir.appendingPathComponent(name)
        let thumbURL = dir.appendingPathComponent("thumb_" + name)
        if !FileManager.default.fileExists(atPath: fullURL.path) {
            try? full.write(to: fullURL, options: .atomic)
        }
        if !FileManager.default.fileExists(atPath: thumbURL.path) {
            try? thumb.write(to: thumbURL, options: .atomic)
        }
        return name
    }

    static func thumbnail(for name: String) -> UIImage? {
        let key = "thumb_" + name as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let dir = directory,
              let img = UIImage(contentsOfFile: dir.appendingPathComponent("thumb_" + name).path) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    static func fullImage(for name: String) -> UIImage? {
        guard let dir = directory else { return nil }
        return UIImage(contentsOfFile: dir.appendingPathComponent(name).path)
    }

    static func delete(_ name: String) {
        guard let dir = directory else { return }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("thumb_" + name))
        cache.removeObject(forKey: "thumb_" + name as NSString)
    }
}

// MARK: - Manager

public final class ClipboardManager: ObservableObject {
    public static let shared = ClipboardManager()

    public static let appGroupName = "group.com.nagavsaii.myiclipapp"
    public static let maxUnpinned = 10          // pinned items never count against this
    private static let storageKey = "clipboard_history_v1"
    private static let changeCountKey = "last_pasteboard_change_count"

    @Published public var clips: [ClipModel] = []

    /// The keyboard sets this from `hasFullAccess`. Without Full Access the pasteboard
    /// can't be read, so we must not mark a change as "seen".
    public var canReadPasteboard = true

    private let sharedDefaults: UserDefaults =
        UserDefaults(suiteName: ClipboardManager.appGroupName) ?? UserDefaults.standard

    /// Pinned first, then the rest by recency.
    public var sortedClips: [ClipModel] {
        clips.filter { $0.pinned } + clips.filter { !$0.pinned }
    }

    private var lastChangeCount: Int {
        get { sharedDefaults.integer(forKey: ClipboardManager.changeCountKey) }
        set { sharedDefaults.set(newValue, forKey: ClipboardManager.changeCountKey) }
    }

    public init() {
        loadClips()
        startPasteboardMonitoring()
    }

    // MARK: Capture

    public func startPasteboardMonitoring() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func appDidBecomeActive() {
        // Deliberately NOT reading the system clipboard here: every read makes iOS show
        // "iClip pasted from <app>". We only refresh the list with what the keyboard /
        // Shortcut saved while the app was closed.
        loadClips()
    }

    /// Looks at the system clipboard and adds whatever is new (photo, link or text).
    /// - force: true when the user taps a button, so it works even if the clipboard was
    ///   already captured (e.g. they deleted the clip and want it back).
    public func checkPasteboard(force: Bool = false) {
        guard canReadPasteboard else { return }

        let pb = UIPasteboard.general
        let current = pb.changeCount
        if !force && current == lastChangeCount { return }   // nothing new
        lastChangeCount = current
        loadClips()                                          // pick up the other process's changes

        // 1. Photo
        if pb.hasImages,
           let data = pasteboardImageData(pb),
           let name = ClipImageStore.save(imageData: data) {
            insert(ClipModel(text: "Photo", imageFileName: name, category: "image"))
            return
        }

        // 2. Link (copying a link from Safari/Chrome/share sheet often sets .url, not .string)
        if let url = pb.url, !url.isFileURL {
            insert(ClipModel(text: url.absoluteString, category: "link"))
            return
        }

        // 3. Text
        if let text = pb.string {
            addClip(text: text)
        }
    }

    private func pasteboardImageData(_ pb: UIPasteboard) -> Data? {
        for type in ["public.png", "public.jpeg", "public.heic", "public.tiff"] {
            if let data = pb.data(forPasteboardType: type) { return data }
        }
        return pb.image?.pngData()
    }

    public func addClip(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        insert(ClipModel(text: trimmed, category: detectCategory(for: trimmed)))
    }

    /// Saves a photo handed to us directly (e.g. from a Shortcut), no clipboard access needed.
    @discardableResult
    public func addPhoto(data: Data) -> Bool {
        loadClips()
        guard let name = ClipImageStore.save(imageData: data) else { return false }
        insert(ClipModel(text: "Photo", imageFileName: name, category: "image"))
        return true
    }

    // MARK: Insert / prune

    private func sameContent(_ a: ClipModel, _ b: ClipModel) -> Bool {
        if a.isImage || b.isImage { return a.imageFileName == b.imageFileName }
        return a.text == b.text
    }

    private func insert(_ newClip: ClipModel) {
        var clip = newClip
        var list = clips

        // Duplicate? Move it to the top and keep its pin.
        if let i = list.firstIndex(where: { sameContent($0, clip) }) {
            clip.pinned = list[i].pinned
            list.remove(at: i)
        }
        list.insert(clip, at: 0)

        // Keep all pinned + the newest `maxUnpinned` others.
        var unpinnedCount = 0
        var kept: [ClipModel] = []
        for c in list {
            if c.pinned { kept.append(c); continue }
            unpinnedCount += 1
            if unpinnedCount <= ClipboardManager.maxUnpinned {
                kept.append(c)
            } else if let file = c.imageFileName {
                ClipImageStore.delete(file)
            }
        }
        clips = kept
        saveClips()
    }

    // MARK: Actions

    public func removeClip(id: String) {
        if let clip = clips.first(where: { $0.id == id }), let file = clip.imageFileName {
            ClipImageStore.delete(file)
        }
        clips.removeAll { $0.id == id }
        saveClips()
    }

    /// Clears everything except pinned items (pass includePinned: true to wipe all).
    public func clearAll(includePinned: Bool = false) {
        for clip in clips where includePinned || !clip.pinned {
            if let file = clip.imageFileName { ClipImageStore.delete(file) }
        }
        clips.removeAll { includePinned || !$0.pinned }
        saveClips()
    }

    public func togglePin(id: String) {
        if let idx = clips.firstIndex(where: { $0.id == id }) {
            clips[idx].pinned.toggle()
            saveClips()
        }
    }

    /// Photos can't be typed by a keyboard, so we put the photo on the system clipboard;
    /// the user then taps "Paste" in the text field.
    @discardableResult
    public func copyImageToSystemPasteboard(_ clip: ClipModel) -> Bool {
        guard let file = clip.imageFileName,
              let image = ClipImageStore.fullImage(for: file) else { return false }
        UIPasteboard.general.image = image
        lastChangeCount = UIPasteboard.general.changeCount   // don't re-capture our own write
        return true
    }

    // MARK: Persistence

    public func saveClips() {
        if let encoded = try? JSONEncoder().encode(clips) {
            sharedDefaults.set(encoded, forKey: ClipboardManager.storageKey)
        }
    }

    public func loadClips() {
        if let data = sharedDefaults.data(forKey: ClipboardManager.storageKey),
           let decoded = try? JSONDecoder().decode([ClipModel].self, from: data) {
            if decoded != clips { clips = decoded }
        } else if !clips.isEmpty {
            clips = []
        }
    }

    private func detectCategory(for text: String) -> String {
        let lower = text.lowercased()
        if (lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www."))
            && !text.contains(" ") { return "link" }
        if text.contains("@") && text.contains(".") && !text.contains(" ") { return "email" }
        if lower.hasPrefix("ssh ") || lower.hasPrefix("git ") || lower.hasPrefix("sudo ") { return "code" }
        return "text"
    }
}
