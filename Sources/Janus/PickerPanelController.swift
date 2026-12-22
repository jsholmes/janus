import AppKit
import JanusCore
import SwiftUI

private final class FloatingPickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PickerPanelController: NSObject, NSWindowDelegate {
    private var panel: FloatingPickerPanel?
    private var viewModel: PickerViewModel?
    private var previousApp: NSRunningApplication?
    private var localEventMonitor: Any?
    private var globalMouseMonitor: Any?

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    func show(
        link: IncomingLink,
        profiles: [ChromeProfile],
        otherBrowsers: [ExternalBrowser],
        placement: PickerPlacement,
        onSelect: @escaping (PickerSelectionAction) -> Void,
        onCopyURL: @escaping () -> Void
    ) {
        dismiss(restorePreviousApp: false)

        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier
        {
            previousApp = front
        }

        let vm = PickerViewModel(
            link: link,
            profiles: profiles,
            otherBrowsers: otherBrowsers,
            onSelect: { [weak self] action in
                self?.dismiss(restorePreviousApp: false)
                onSelect(action)
            },
            onCopyURL: { [weak self] in
                onCopyURL()
                self?.dismiss(restorePreviousApp: true)
            },
            onDismiss: { [weak self] in
                self?.dismiss(restorePreviousApp: true)
            }
        )
        self.viewModel = vm

        let rootView = PickerView(viewModel: vm)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false

        let fittingSize = hostingView.fittingSize
        let panelSize = NSSize(
            width: max(356, fittingSize.width),
            height: max(120, min(520, fittingSize.height))
        )

        let origin = computeOrigin(for: panelSize, placement: placement)

        let panel = FloatingPickerPanel(
            contentRect: NSRect(origin: origin, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.delegate = self
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.contentView = hostingView

        panel.alphaValue = 0.0
        self.panel = panel

        installEventMonitors()

        // Activating an LSUIElement/.accessory app gives our panel reliable
        // keyboard focus without switching macOS Spaces or leaving fullscreen.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.09
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }
    }

    func dismiss(restorePreviousApp: Bool) {
        removeEventMonitors()
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel = nil
        viewModel = nil

        if restorePreviousApp, let previousApp, !previousApp.isTerminated {
            previousApp.activate()
        }
        self.previousApp = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        dismiss(restorePreviousApp: false)
    }

    private func computeOrigin(for size: NSSize, placement: PickerPlacement) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let visible = screen?.visibleFrame else {
            return NSPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height)
        }

        let inset = visible.insetBy(dx: 14, dy: 14)

        let desired: NSPoint
        switch placement {
        case .nearCursor:
            desired = NSPoint(
                x: mouse.x - size.width / 2,
                y: mouse.y - size.height - 14
            )
        case .activeScreenCenter:
            desired = NSPoint(
                x: visible.midX - size.width / 2,
                y: visible.minY + visible.height * 0.58 - size.height / 2
            )
        }

        let clampedX = min(max(desired.x, inset.minX), max(inset.minX, inset.maxX - size.width))
        let clampedY = min(max(desired.y, inset.minY), max(inset.minY, inset.maxY - size.height))
        return NSPoint(x: clampedX, y: clampedY)
    }

    private func installEventMonitors() {
        removeEventMonitors()

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let isFlagsChanged = event.type == .flagsChanged
            let keyCode = event.keyCode
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let chars = isFlagsChanged ? nil : event.characters
            let charsIgnoringMods = isFlagsChanged ? nil : event.charactersIgnoringModifiers

            let consumed = MainActor.assumeIsolated {
                guard let self, self.isVisible else { return false }
                return self.handleLocalEvent(
                    isFlagsChanged: isFlagsChanged,
                    keyCode: keyCode,
                    flags: flags,
                    characters: chars,
                    charactersIgnoringModifiers: charsIgnoringMods
                )
            }
            return consumed ? nil : event
        }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let mouse = NSEvent.mouseLocation
                if !panel.frame.contains(mouse) {
                    self.dismiss(restorePreviousApp: false)
                }
            }
        }
    }

    private func removeEventMonitors() {
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
    }

    /// Returns `true` when the event was handled and should be consumed.
    private func handleLocalEvent(
        isFlagsChanged: Bool,
        keyCode: UInt16,
        flags: NSEvent.ModifierFlags,
        characters: String?,
        charactersIgnoringModifiers: String?
    ) -> Bool {
        guard let vm = viewModel else { return false }

        if isFlagsChanged {
            vm.isShiftHeld = flags.contains(.shift)
            vm.isOptionHeld = flags.contains(.option)
            return false
        }

        let hasCommand = flags.contains(.command)
        let hasControl = flags.contains(.control)
        let isShift = flags.contains(.shift)
        let isOption = flags.contains(.option)

        // Escape: clear filter first, or dismiss panel
        if keyCode == 53 {
            if !vm.filterText.isEmpty {
                vm.filterText = ""
            } else {
                vm.onDismiss()
            }
            return true
        }

        // ⌘C copies the cleaned URL and closes
        if hasCommand && charactersIgnoringModifiers?.lowercased() == "c" {
            vm.onCopyURL()
            return true
        }

        // Return / Numpad Enter opens selected item
        if keyCode == 36 || keyCode == 76 {
            vm.selectCurrent(incognito: isShift, saveRule: isOption)
            return true
        }

        // Up / Down arrows
        if keyCode == 126 {
            vm.moveSelection(delta: -1)
            return true
        }
        if keyCode == 125 {
            vm.moveSelection(delta: 1)
            return true
        }

        // Tab / Shift-Tab
        if keyCode == 48 {
            vm.moveSelection(delta: isShift ? -1 : 1)
            return true
        }

        // Backspace edits filter text
        if keyCode == 51 {
            if !vm.filterText.isEmpty {
                vm.filterText.removeLast()
            }
            return true
        }

        // Direct 1–9 hotkeys when filter is empty (works with Shift/Option modifiers!)
        if !hasCommand && !hasControl && vm.filterText.isEmpty,
           let raw = charactersIgnoringModifiers,
           raw.count == 1,
           let digit = Int(raw),
           (1...9).contains(digit)
        {
            vm.selectShortcutNumber(digit, incognito: isShift, saveRule: isOption)
            return true
        }

        // Type-to-filter for regular alphanumeric characters
        if !hasCommand && !hasControl && !isOption,
           let chars = characters,
           !chars.isEmpty
        {
            let printable = chars.filter { char in
                char.unicodeScalars.allSatisfy { scalar in
                    !CharacterSet.controlCharacters.contains(scalar)
                }
            }
            if !printable.isEmpty {
                vm.filterText.append(printable)
                vm.selectedIndex = 0
                return true
            }
        }

        return false
    }
}
