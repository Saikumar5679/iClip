//
//  KeyboardViewController.swift
//  ClipboardExtension
//
//  Entry point for iOS Custom Keyboard Extension
//

import UIKit
import SwiftUI
import Combine

class KeyboardViewController: UIInputViewController {

    private var hostingController: UIHostingController<ClipboardKeyboardView>?
    private var pollTimer: Timer?
    private let layout = KeyboardLayoutState()
    private var heightConstraint: NSLayoutConstraint?
    private var cancellables = Set<AnyCancellable>()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupKeyboardView()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        captureClipboard()
        startPolling()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: Auto capture

    /// Grabs whatever is on the system clipboard (text, link or photo) automatically.
    /// Needs "Allow Full Access" - without it iOS hides the clipboard from keyboards.
    private func captureClipboard() {
        let manager = ClipboardManager.shared
        manager.canReadPasteboard = hasFullAccess
        manager.loadClips()
        manager.checkPasteboard()
    }

    /// While the keyboard is on screen, keep watching for new copies
    /// (e.g. copying text from a field, or a Universal Clipboard item arriving).
    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            ClipboardManager.shared.canReadPasteboard = self.hasFullAccess
            ClipboardManager.shared.checkPasteboard()   // cheap: exits early if changeCount is unchanged
        }
    }

    // MARK: UI

    private func setupKeyboardView() {
        let keyboardView = ClipboardKeyboardView(
            manager: ClipboardManager.shared,
            layout: layout,
            onInsertText: { [weak self] text in
                self?.handleInsert(text: text)
            },
            onCopyImage: { [weak self] clip in
                guard let self = self, self.hasFullAccess else { return false }
                let ok = ClipboardManager.shared.copyImageToSystemPasteboard(clip)
                if ok { self.haptic() }
                return ok
            },
            onDeleteBackward: { [weak self] in
                self?.textDocumentProxy.deleteBackward()
            }
        )

        let host = UIHostingController(rootView: keyboardView)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        self.hostingController = host

        let height = host.view.heightAnchor.constraint(equalToConstant: layout.size.height)
        height.priority = UILayoutPriority(999)   // avoids auto-layout warnings while resizing
        heightConstraint = height

        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height
        ])

        // Resize the keyboard when the user taps expand / minimize
        layout.$size
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] size in
                guard let self = self else { return }
                self.heightConstraint?.constant = size.height
                // Smooth spring when snapping to the final size
                UIView.animate(withDuration: 0.38, delay: 0,
                               usingSpringWithDamping: 0.86, initialSpringVelocity: 0.4,
                               options: [.allowUserInteraction, .beginFromCurrentState]) {
                    self.view.superview?.layoutIfNeeded()
                    self.view.layoutIfNeeded()
                }
            }
            .store(in: &cancellables)

        // Drag the handle / header strip: the keyboard follows your finger live
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
    }

    // MARK: Live resize

    private var panStartHeight: CGFloat = 0
    private var panStartY: CGFloat = 0

    /// Finger position on the (fixed) screen, so the measurement doesn't jitter
    /// while the keyboard itself is moving.
    private func screenY(of gesture: UIGestureRecognizer) -> CGFloat {
        view.convert(gesture.location(in: view), to: UIScreen.main.coordinateSpace).y
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            panStartHeight = view.bounds.height
            panStartY = screenY(of: gesture)

        case .changed:
            let proposed = panStartHeight + (panStartY - screenY(of: gesture))
            let clamped = min(max(proposed, KeyboardSize.minimized.height), KeyboardSize.expanded.height)
            heightConstraint?.constant = clamped          // follows the finger, no animation

        case .ended, .cancelled, .failed:
            // Throw the keyboard a little in the direction of the flick, then snap to the nearest size
            let current = heightConstraint?.constant ?? layout.size.height
            let projected = current - gesture.velocity(in: view).y * 0.12
            layout.size = KeyboardSize.nearest(to: projected)   // triggers the spring animation above

        default:
            break
        }
    }

    private func handleInsert(text: String) {
        textDocumentProxy.insertText(text)
        haptic()
    }

    private func haptic() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}

// Only start a resize when the drag begins in the handle + header strip and is mostly vertical.
extension KeyboardViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: view)
        guard abs(v.y) > abs(v.x) else { return false }
        return pan.location(in: view).y <= 100
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
