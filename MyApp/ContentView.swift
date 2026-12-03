//
//  ContentView.swift
//  Companion App UI for Managing Clips
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var manager: ClipboardManager
    @State private var newClipText: String = ""
    @State private var showSetupSheet: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Add new snippet...", text: $newClipText)
                        if !newClipText.isEmpty {
                            Button("Add") {
                                manager.addClip(text: newClipText)
                                newClipText = ""
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    Button(action: { manager.checkPasteboard(force: true) }) {
                        Label("Paste from System Clipboard (text, link or photo)", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Add to Clipboard Queue")
                }

                Section {
                    if manager.clips.isEmpty {
                        Text("No clips saved yet.")
                            .foregroundColor(.secondary)
                    } else {
                        let items = manager.sortedClips
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, clip in
                            clipRow(index: index, clip: clip)
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                manager.removeClip(id: items[index].id)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Clips (Synced with Keyboard)")
                        Spacer()
                        if !manager.clips.isEmpty {
                            Button("Clear Unpinned", role: .destructive) {
                                manager.clearAll()
                            }
                            .font(.caption)
                        }
                    }
                } footer: {
                    Text("Pinned items stay until you unpin or delete them. The newest 10 unpinned items are kept.")
                }
            }
            .navigationTitle("Clipboard")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { showSetupSheet = true }) {
                        Label("Setup Keyboard", systemImage: "questionmark.circle")
                    }
                }
            }
            .sheet(isPresented: $showSetupSheet) {
                SetupInstructionsSheet()
            }
        }
    }

    @ViewBuilder
    private func clipRow(index: Int, clip: ClipModel) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("#\(index + 1)")
                        .font(.caption.bold())
                        .foregroundColor(.blue)
                    Spacer()
                    Text(clip.category.uppercased())
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                if let file = clip.imageFileName, let thumb = ClipImageStore.thumbnail(for: file) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else if clip.category == "link", let url = URL(string: clip.text) {
                    Link(clip.text, destination: url)
                        .font(.body)
                } else {
                    Text(clip.text)
                        .font(.body)
                }
            }

            // Pin button at the end of the item
            Button(action: { manager.togglePin(id: clip.id) }) {
                Image(systemName: clip.pinned ? "pin.fill" : "pin")
                    .foregroundColor(clip.pinned ? .orange : .secondary)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
    }
}

struct SetupInstructionsSheet: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("How to Turn On the Keyboard")
                        .font(.title2.bold())

                    StepRow(number: "1", title: "Open Settings", desc: "Go to Settings on your iPhone.")
                    StepRow(number: "2", title: "Go to General -> Keyboard", desc: "Tap General, then tap Keyboard.")
                    StepRow(number: "3", title: "Tap Keyboards", desc: "Tap Keyboards at the top, then 'Add New Keyboard...'.")
                    StepRow(number: "4", title: "Select Clipboard", desc: "Under Third-Party Keyboards, tap Clipboard.")
                    StepRow(number: "5", title: "Allow Full Access", desc: "Tap Clipboard and enable 'Allow Full Access'. This is required to capture copied text, links and photos automatically.")
                    StepRow(number: "6", title: "Switch with 🌐", desc: "Copy something in any app, then tap the Globe key to switch to this keyboard. It is saved automatically.")
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct StepRow: View {
    let number: String
    let title: String
    let desc: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.headline.bold())
                .frame(width: 28, height: 28)
                .background(Color.blue)
                .foregroundColor(.white)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold())
                Text(desc).font(.caption).foregroundColor(.secondary)
            }
        }
    }
}
