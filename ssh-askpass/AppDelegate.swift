// SPDX-FileCopyrightText: 2018-2024 Lukas Zronek
// SPDX-FileCopyrightText: 2026 Martin Paljak
// SPDX-License-Identifier: BSD-2-Clause
//
// AppDelegate.swift
// This file is part of ssh-askpass-mac
//
// Copyright (c) 2018-2022, Lukas Zronek
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are met:
//
// * Redistributions of source code must retain the above copyright notice, this
//  list of conditions and the following disclaimer.
//
// * Redistributions in binary form must reproduce the above copyright notice,
//  this list of conditions and the following disclaimer in the documentation
//  and/or other materials provided with the distribution.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
// AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
// IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
// FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
// DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
// CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
// OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

import Cocoa

// The keys the dialog acts on, by key code (the kVK_ values of HIToolbox's
// Events.h, without importing Carbon)
enum Key: UInt16 {
    case tab = 48, returnKey = 36, enter = 76, escape = 53, left = 123, right = 124
}

extension NSEvent {
    // The key pressed; nil for another key or an event that is not a key press
    var key: Key? {
        type == .keyDown ? Key(rawValue: keyCode) : nil
    }
}

// A paste into the password field clears the clipboard afterwards, so the
// secret does not stay there. Cmd+V and the context menu both come through
// sendAction.
@objc(AskpassApplication)
class AskpassApplication: NSApplication {
    // Drops keyboard events and mouse presses made before this time
    // (NSEvent.timestamp), see pressDelay in ViewController.
    var ignorePressesUntil: TimeInterval = 0
    // Text input: drops only Return, Enter and Escape, the rest goes to the
    // password field.
    var passesTyping = false
    var onDroppedEvent: (() -> Void)?
    // Return, Enter and Escape answer on release: the press waits here until
    // the same key comes up. A key held from before the dialog has no press
    // here, so its repeats and its release do nothing.
    private var heldAnswer: NSEvent?
    private static let answers: Set<Key> = [.returnKey, .enter, .escape]

    override func sendEvent(_ event: NSEvent) {
        if drops(event) {
            onDroppedEvent?()
            return
        }
        if let key = event.key, Self.answers.contains(key) {
            if !event.isARepeat {
                heldAnswer = event
            }
            return
        }
        if event.type == .keyUp, let press = heldAnswer, press.keyCode == event.keyCode {
            heldAnswer = nil
            super.sendEvent(press)
        }
        super.sendEvent(event)
    }

    private func drops(_ event: NSEvent) -> Bool {
        let keyboard: [NSEvent.EventType] = [.keyDown, .keyUp, .flagsChanged]
        let mouse: [NSEvent.EventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        guard event.timestamp < ignorePressesUntil else {
            return false
        }
        if passesTyping {
            return keyboard.contains(event.type) && Key(rawValue: event.keyCode).map(Self.answers.contains) == true
        }
        return keyboard.contains(event.type) || mouse.contains(event.type)
    }

    override func sendAction(_ action: Selector, to target: Any?, from sender: Any?) -> Bool {
        let editor = keyWindow?.firstResponder as? NSText
        let intoPassword = action == #selector(NSText.paste(_:)) && editor?.delegate is NSSecureTextField
        let handled = super.sendAction(action, to: target, from: sender)
        if handled && intoPassword && UserDefaults.standard.bool(forKey: "clearClipboard") {
            NSPasteboard.general.clearContents()
        }
        return handled
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        if let window = NSApp.windows.first {
            // show window always on top
            window.level = .modalPanel
            // show it on the current Space, also over a full-screen app
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            // closing the window means cancel, not a process left waiting
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: nil) { _ in
                exit(1)
            }
        }
        // LSUIElement in Info.plist starts the app as a utility; with the window
        // up, show it in the Dock and the app switcher while the dialog waits
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    // Quit means cancel: NSApp.terminate exits 0, which confirms.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        exit(1)
    }
    
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }
}

