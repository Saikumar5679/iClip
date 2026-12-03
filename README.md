# iClip

**Your clipboard, everywhere you type.**

iClip is an iOS clipboard manager with a custom keyboard. Copy text, a link, or a photo in any app — then switch to the iClip keyboard with the 🌐 key and tap to paste it back, without ever opening another app.

Built in Swift / SwiftUI with Xcode. Version 1.0.

> App Group: `group.com.nagavsaii.myiclipapp`
> Bundle ID: `com.nagavsaii.myiclipapp` · Keyboard extension: `com.nagavsaii.myiclipapp.ext`

## What it does

### 1. A clipboard keyboard
The heart of iClip is a third-party iOS keyboard (`iClipExtension`).

- **Auto-capture:** while the keyboard is open, it polls the system clipboard every second and saves anything new — text, links, and photos. It needs **Allow Full Access** to do this; without it, iOS hides the clipboard from keyboards.
- **Tap to paste:** tap any clip to insert it straight into the text field you're typing in. Photos can't be typed, so tapping a photo puts it on the system clipboard — then tap Paste in the text field.
- **Resizable, by drag:** drag the handle at the top to resize the keyboard live. It snaps to three sizes — Minimized (128 pt), Normal (280 pt), Expanded (460 pt) — with a spring animation, and remembers your size between launches.
- **Pin what matters:** pin a clip and it stays at the top, forever. Unpinned clips are kept to the newest 10, so the list never grows out of control.
- **Smart categories:** clips are auto-tagged as text, link, email, code, or image, so links show as tappable links and photos show as thumbnails.
- **No duplicates:** copying the same thing again moves it to the top instead of creating a second copy — and keeps its pin.
- **Built-in controls:** a “Paste Copied” button to grab what's on the clipboard right now, a Clear button with a Yes/No confirmation (pinned clips are never cleared by accident), a backspace key, haptics on paste, and a small toast when a photo is copied.

### 2. A companion app to manage your clips
The main iClip app (`MyApp`, SwiftUI) is where you curate the queue:

- See all your clips, synced with the keyboard through a shared App Group — pinned first, then newest first.
- **Add a snippet manually:** type it in and tap Add.
- **Paste from System Clipboard:** grab the current text, link, or photo in one tap.
- **Pin, delete, or clear unpinned** clips with a swipe or a tap. Pinned items stay until you unpin or delete them.
- **Setup guide built in:** a step-by-step sheet walks you through Settings → General → Keyboard → Add New Keyboard → Clipboard → Allow Full Access.

### 3. Save to iClip from anywhere — no app open
With App Intents (iOS 16+), iClip works from Shortcuts, Siri, Back Tap, and the Action Button:

- **“Save to iClip”** — saves text or a link to your clipboard history in the background.
- **“Save Photo to iClip”** — saves a photo the same way.

It runs without opening iClip, and without the “pasted from” notice — because it never reads the system clipboard to do it.

## How it works under the hood

- **Shared storage:** the app and the keyboard share clips through an App Group (`group.com.nagavsaii.myiclipapp`). Clips are stored as JSON in shared `UserDefaults`; photos are stored as files in the App Group container, not as base64 in UserDefaults, so the keyboard stays under iOS's extension memory limit.
- **Photo handling:** photos are downsampled on save — a full copy at 1600 px and a thumbnail at 240 px, both JPEG at 0.85 quality. The filename is the first 24 characters of the photo's SHA-256 hash, so copying the same photo twice is automatically de-duplicated. Deleting a photo clip deletes its files too.
- **Privacy, by design:** the companion app deliberately does *not* read the system clipboard when it becomes active. Every clipboard read in iOS shows a “pasted from …” notice — so iClip only reads the clipboard when you ask it to (the Paste button, or the keyboard capturing while it's open), and the Shortcuts intents save directly without reading it at all.
- **Change tracking:** the manager tracks `UIPasteboard.changeCount`, so it only acts when something actually changed — and it marks its own writes as “seen,” so it never re-captures a photo it just put on the clipboard for you.

## Project structure

```
Untitled Project-iClip.xcodeproj   # Xcode project (Swift 5, iOS 27 target)
MyApp/
  MyApp.swift                      # @main app entry, shared ClipboardManager
  ContentView.swift                # Companion app UI: list, add, pin, setup guide
  SaveToIClipIntents.swift         # App Intents: Save to iClip / Save Photo to iClip
  Assets.xcassets/                 # App icon + accent colour
iClipExtension/
  KeyboardViewController.swift     # Keyboard entry point, polling, drag-to-resize
  ClipboardKeyboardView.swift      # Keyboard UI: list, pin/delete, toast, bottom bar
  ClipboardManager.swift           # Shared manager: capture, categorise, pin, prune, photos
  ClipModel.swift                  # Clip model: id, text, image file, category, pinned
  Info.plist                       # Keyboard extension: com.apple.keyboard-service, open access
iClip.entitlements
iClipExtension/iClipExtension.entitlements
```

## Setup

1. Open `Untitled Project-iClip.xcodeproj` in Xcode.
2. Build and run on a device (a keyboard extension needs a real device / full access to test properly).
3. In the iClip app, tap **Setup Keyboard** and follow the guide:
   Settings → General → Keyboard → Keyboards → Add New Keyboard… → Clipboard → **Allow Full Access**.
4. Copy something in any app, switch keyboards with the 🌐 key, and tap a clip to paste it.

## Requirements

- iOS 16+ for the Shortcuts intents; iOS 27 deployment target in the project as configured
- Xcode 27 / Swift 5
- A device (not just the simulator) to enable and test the keyboard with Full Access

## Status

Version 1.0 — the core loop works: capture → pin → paste, in the keyboard, in the companion app, and from Shortcuts.
