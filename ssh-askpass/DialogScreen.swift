// SPDX-FileCopyrightText: 2026 Martin Paljak
// SPDX-License-Identifier: BSD-2-Clause

import Cocoa

// The screen the dialog opens on, from the "screen" preference:
// - "focus" (and any unknown value): the screen with keyboard focus, or the
//   mouse screen when the frontmost app has no window on screen
// - "mouse": the screen under the pointer
// - "main": the primary display, the one with the menu bar in Displays settings
// It reads window positions only, which needs no Screen Recording permission.
enum DialogScreen {
    private enum Preference: String {
        case focus, mouse, main
    }

    // The chosen screen; nil before choose() or if no screen matched
    private(set) static var chosen: NSScreen?

    // Call once in main.swift, before the app comes to the front: after that,
    // the frontmost app and the focus screen are this app's own.
    static func choose() {
        let pointer = NSEvent.mouseLocation
        let mouse = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
        switch UserDefaults.standard.string(forKey: "screen").flatMap(Preference.init) ?? .focus {
        case .mouse: chosen = mouse
        case .main: chosen = NSScreen.screens.first
        case .focus: chosen = frontmostWindowScreen() ?? mouse
        }
    }

    // Like NSWindow.center(), on the chosen screen: centered across, a third
    // of the free height above and two thirds below. Without a chosen screen,
    // center().
    static func center(_ window: NSWindow) {
        guard let area = chosen?.visibleFrame else { return window.center() }
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: (area.midX - size.width / 2).rounded(),
                                      y: (area.minY + (area.height - size.height) * 2 / 3).rounded()))
    }

    // The screen that holds the largest part of the frontmost app's front
    // window: its first normal, visible window that is on a screen. A
    // full-screen app also has an invisible title bar strip above the screen,
    // which this skips. The window list runs front to back, in a coordinate
    // space with the origin at the top left of the primary display.
    private static func frontmostWindowScreen() -> NSScreen? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let primary = NSScreen.screens.first
        else { return nil }
        for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == pid
            && window[kCGWindowLayer as String] as? Int == 0
            && (window[kCGWindowAlpha as String] as? Double ?? 0) > 0 {
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { continue }
            let frame = NSRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
            func overlap(_ screen: NSScreen) -> CGFloat {
                let part = screen.frame.intersection(frame)
                return part.isNull ? 0 : part.width * part.height
            }
            if let best = NSScreen.screens.max(by: { overlap($0) < overlap($1) }), overlap(best) > 0 {
                return best
            }
        }
        return nil
    }
}
