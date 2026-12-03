//
//  ClipboardKeyboardView.swift
//  iClip Keyboard Interface
//

import SwiftUI
import Combine

enum KeyboardSize: Int {
    case minimized, normal, expanded

    /// The size whose height is closest to `height` (used to snap after a drag).
    static func nearest(to height: CGFloat) -> KeyboardSize {
        [KeyboardSize.minimized, .normal, .expanded]
            .min { abs($0.height - height) < abs($1.height - height) } ?? .normal
    }

    var height: CGFloat {
        switch self {
        case .minimized: return 128   // handle + header + bottom bar only
        case .normal:    return 280
        case .expanded:  return 460   // tall view: many more clips visible
        }
    }
}

/// Remembers the chosen keyboard size (also between launches).
final class KeyboardLayoutState: ObservableObject {
    private static let key = "keyboard_size_v1"
    private let defaults = UserDefaults(suiteName: ClipboardManager.appGroupName) ?? .standard

    @Published var size: KeyboardSize {
        didSet { defaults.set(size.rawValue, forKey: KeyboardLayoutState.key) }
    }

    init() {
        let d = UserDefaults(suiteName: ClipboardManager.appGroupName) ?? .standard
        size = KeyboardSize(rawValue: d.object(forKey: KeyboardLayoutState.key) as? Int ?? 1) ?? .normal
    }

    func expand() {
        size = (size == .minimized) ? .normal : .expanded
    }

    func minimize() {
        size = (size == .expanded) ? .normal : .minimized
    }
}

struct ClipboardKeyboardView: View {
    @ObservedObject var manager: ClipboardManager
    @ObservedObject var layout: KeyboardLayoutState
    var onInsertText: (String) -> Void
    /// Puts a photo on the system clipboard. Returns false if it couldn't (e.g. no Full Access).
    var onCopyImage: (ClipModel) -> Bool
    var onDeleteBackward: () -> Void

    @State private var justPastedId: String? = nil
    @State private var showClearConfirmation: Bool = false
    @State private var toast: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                dragHandle
                header
            }

            Group {
                if manager.clips.isEmpty {
                    emptyState
                } else {
                    clipList
                }
            }
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .clipped()

            bottomBar
        }
    }

    private var isExpanded: Bool { layout.size == .expanded }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.caption.bold())
                    .foregroundColor(.blue)
                Text("Clipboard")
                    .font(.caption.bold())
                Text("\(manager.clips.count)")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.2)))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button(action: { manager.checkPasteboard(force: true) }) {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                    Text("Paste Copied")
                }
                .font(.caption.bold())
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(LinearGradient(colors: [Color.blue, Color.indigo],
                                                  startPoint: .leading, endPoint: .trailing))
                )
                .foregroundColor(.white)
                .shadow(color: Color.blue.opacity(0.35), radius: 4, x: 0, y: 2)
            }
            .buttonStyle(PressableStyle())

            if !manager.clips.isEmpty {
                clearControl
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    /// Soft-red "Clear" pill that turns into a Yes / No confirmation.
    @ViewBuilder
    private var clearControl: some View {
        if showClearConfirmation {
            HStack(spacing: 6) {
                Button {
                    manager.clearAll()
                    withAnimation { showClearConfirmation = false }
                } label: {
                    Text("Yes")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.red))
                        .foregroundColor(.white)
                }
                .buttonStyle(PressableStyle())

                Button {
                    withAnimation { showClearConfirmation = false }
                } label: {
                    Text("No")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.secondary.opacity(0.2)))
                        .foregroundColor(.primary)
                }
                .buttonStyle(PressableStyle())
            }
            .transition(.opacity)
        } else {
            Button {
                withAnimation { showClearConfirmation = true }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                    Text("Clear")
                }
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.red.opacity(0.15)))
                .foregroundColor(.red)
            }
            .buttonStyle(PressableStyle())
        }
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.12))
                    .frame(width: 52, height: 52)
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.blue)
            }
            Text("Clipboard Queue Empty")
                .font(.subheadline.bold())
            Text("Copy text, a link or a photo in any app, then switch back to this keyboard.")
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button(action: { manager.checkPasteboard(force: true) }) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.doc.fill")
                    Text("Grab Copied Item")
                }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .padding(.top, 2)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: List

    private var clipList: some View {
        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 6) {
                    ForEach(Array(manager.sortedClips.enumerated()), id: \.element.id) { index, clip in
                        row(index: index, clip: clip)
                    }
                }
                .padding(8)
            }

            if let toast = toast {
                Text(toast)
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.85)))
                    .foregroundColor(.white)
                    .padding(.top, 6)
                    .transition(.opacity)
            }
        }
    }

    private func row(index: Int, clip: ClipModel) -> some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 20, height: 20)
                .background(Color(UIColor.tertiarySystemFill))
                .cornerRadius(6)
                .foregroundColor(.secondary)

            // Content: photo thumbnail, link, or text
            Group {
                if let file = clip.imageFileName, let thumb = ClipImageStore.thumbnail(for: file) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: isExpanded ? 110 : 56, height: isExpanded ? 80 : 40)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                } else if clip.category == "link" {
                    HStack(spacing: 4) {
                        Image(systemName: "link")
                            .font(.system(size: 11))
                            .foregroundColor(.blue)
                        Text(clip.text)
                            .font(.system(size: 13))
                            .foregroundColor(.blue)
                            .lineLimit(isExpanded ? 5 : 2)
                    }
                } else {
                    Text(clip.text)
                        .font(.system(size: 13))
                        .foregroundColor(.primary)
                        .lineLimit(isExpanded ? 5 : 2)
                        .multilineTextAlignment(.leading)
                }
            }

            Spacer(minLength: 4)

            // Pin button at the end of the item
            Button(action: { manager.togglePin(id: clip.id) }) {
                Image(systemName: clip.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 15))
                    .foregroundColor(clip.pinned ? .orange : .secondary.opacity(0.7))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)

            Button(action: { manager.removeClip(id: clip.id) }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary.opacity(0.7))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(justPastedId == clip.id
                      ? Color.blue.opacity(0.2)
                      : (clip.pinned ? Color.orange.opacity(0.10) : Color(UIColor.tertiarySystemBackground)))
        )
        .contentShape(Rectangle())
        .onTapGesture { handleTap(clip) }
    }

    private func handleTap(_ clip: ClipModel) {
        justPastedId = clip.id
        if clip.isImage {
            let ok = onCopyImage(clip)
            showToast(ok ? "Photo copied. Tap the text field, then Paste."
                         : "Turn on Allow Full Access to paste photos")
        } else {
            onInsertText(clip.text)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { justPastedId = nil }
    }

    private func showToast(_ message: String) {
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation { toast = nil }
        }
    }

    // MARK: Drag handle (the pan gesture lives in KeyboardViewController)

    private var dragHandle: some View {
        Capsule()
            .fill(Color.secondary.opacity(0.55))
            .frame(width: 40, height: 5)
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
            .padding(.bottom, 12)
    }

    // MARK: Bottom bar (backspace key; the system 🌐 key switches keyboards)

    private var bottomBar: some View {
        HStack {
            Spacer()
            Button(action: onDeleteBackward) {
                Image(systemName: "delete.left.fill")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 58, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.07), lineWidth: 1)
                    )
                    .foregroundColor(.primary)
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

/// Small "press" animation for every button.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
