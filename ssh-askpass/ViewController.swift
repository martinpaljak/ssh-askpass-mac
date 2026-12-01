// SPDX-FileCopyrightText: 2018-2023 Lukas Zronek
// SPDX-FileCopyrightText: 2025-2026 Martin Paljak
// SPDX-License-Identifier: BSD-2-Clause
//
// ViewController.swift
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

// Calls onHold(true) on mouse down and onHold(false) on release
class HoldButton: NSButton {
    var onHold: ((Bool) -> Void)?

    override func mouseDown(with event: NSEvent) {
        onHold?(true)
        super.mouseDown(with: event) // tracks until the mouse is released
        onHold?(false)
    }
}

class ViewController: NSViewController {
    
    @IBOutlet weak var infoTextField: NSTextField!
    @IBOutlet weak var passwordTextField: NSSecureTextField!
    @IBOutlet weak var cancelButton: NSButton!
    @IBOutlet weak var okButton: NSButton!

    let sshAskpass = SSHAskpass.shared
    var accountField: NSTextField?
    var saveCheckBox: NSButton?
    // the account the password field was pre-filled for
    var storedAccount: String?
    // lies over the password field and shows its text while the eye is held
    var plainTextField: NSTextField?
    var passwordRow: NSStackView?
    // the password field, or its row with the eye
    var passwordView: NSView {
        return passwordRow ?? passwordTextField
    }

    var password: String {
        return passwordTextField.stringValue
    }
    var timeout = 0
    var timer: Timer?
    var cancelTitle = "Cancel"

    override func viewWillAppear() {
        super.viewWillAppear()
        MessageView.replace(infoTextField, on: DialogScreen.chosen)
        fitWindow()
        view.window.map(DialogScreen.center)
    }

    // The window takes the size of its content, keeping its top edge: it
    // never keeps the storyboard size or the size before a field was hidden.
    func fitWindow() {
        guard let window = view.window else {
            return
        }
        view.layoutSubtreeIfNeeded()
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: view.fittingSize))
        frame.origin.x = window.frame.origin.x
        frame.origin.y = window.frame.maxY - frame.height
        window.setFrame(frame, display: true)
    }

    // A press meant for another app must not answer a dialog that has just
    // come up. For the delay preference in milliseconds (500 if unset, 0 for
    // none) from the moment the window takes keyboard input, the buttons are
    // disabled and AskpassApplication drops keyboard events and mouse presses.
    // Text input still takes typing: there only Return, Enter and Escape are
    // dropped.
    var pressDelay: TimeInterval {
        return Double(max(UserDefaults.standard.integer(forKey: "delay"), 0)) / 1000
    }
    var keyObserver: NSObjectProtocol?
    var enableTimer: Timer?

    override func viewDidAppear() {
        super.viewDidAppear()
        focus()
        guard pressDelay > 0, let window = view.window else {
            return
        }
        setButtonsEnabled(false)
        if window.isKeyWindow {
            startPressDelay()
        } else {
            keyObserver = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: nil) { [weak self] _ in
                self?.startPressDelay()
            }
        }
    }

    func startPressDelay() {
        if let observer = keyObserver {
            NotificationCenter.default.removeObserver(observer)
            keyObserver = nil
        }
        // Each dropped event starts the delay again, so it ends only when
        // the keyboard and the mouse pause.
        if UserDefaults.standard.bool(forKey: "delayRestart") {
            app?.onDroppedEvent = { [weak self] in self?.blockPresses() }
        }
        app?.passesTyping = sshAskpass.type == .input
        blockPresses()
    }

    var app: AskpassApplication? {
        return NSApp as? AskpassApplication
    }

    func setButtonsEnabled(_ enabled: Bool) {
        okButton.isEnabled = enabled
        cancelButton.isEnabled = enabled
    }

    // Drops events and keeps the buttons disabled for pressDelay from now.
    func blockPresses() {
        app?.ignorePressesUntil = ProcessInfo.processInfo.systemUptime + pressDelay
        enableTimer?.invalidate()
        enableTimer = Timer.scheduledTimer(withTimeInterval: pressDelay, repeats: false) { [weak self] _ in
            self?.setButtonsEnabled(true)
            self?.focus() // a disabled button refuses focus
        }
    }

    // set first responder to allow closing window with escape key
    func focus() {
        switch self.sshAskpass.type {
        case .confirmation, .information:
            self.view.window?.makeFirstResponder(cancelButton)
        case .input:
            // a field already being edited keeps the focus; the message view does not
            if !((self.view.window?.firstResponder as? NSText)?.delegate is NSTextField) {
                self.view.window?.makeFirstResponder(passwordTextField)
            }
        }
    }

    // The keys that move the default button
    static let switchKeys: Set<Key> = [.tab, .left, .right]

    // In a confirm dialog: Left makes Cancel the default button, Right makes
    // OK the default, Tab switches between them. Wherever the focus is, also
    // with keyboard navigation turned off in System Settings. In the other
    // dialogs Tab puts the focus back on the field or the button.
    override func keyDown(with event: NSEvent) {
        guard let key = event.key, Self.switchKeys.contains(key) else {
            super.keyDown(with: event)
            return
        }
        guard sshAskpass.type == .confirmation else {
            if key == .tab {
                focus()
            }
            return
        }
        if timeout > 0 {
            timer?.invalidate()
            timer = nil
            cancelButton.title = cancelTitle
        }
        let ok: Bool
        switch key {
        case .left: ok = false
        case .right: ok = true
        default: ok = okButton.keyEquivalent != "\r"
        }
        setDefault(ok: ok)
        view.window?.makeFirstResponder(ok ? okButton : cancelButton)
    }

    // The default button answers Return: OK, or Cancel
    func setDefault(ok: Bool) {
        okButton.keyEquivalent = ok ? "\r" : ""
        cancelButton.keyEquivalent = ok ? "" : "\r"
    }

    // Seconds until the dialog cancels itself: SSH_ASKPASS_TIMEOUT if set
    // (0 for none), else the timeout preference.
    func startCountdownIfAsked() {
        timeout = ProcessInfo.processInfo.environment["SSH_ASKPASS_TIMEOUT"].flatMap { Int($0) }
            ?? UserDefaults.standard.integer(forKey: "timeout")
        guard timeout > 0 else {
            return
        }
        updateCounter()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.timeout -= 1
            if self.timeout <= 0 {
                self.cancel(self)
            } else {
                self.updateCounter()
            }
        }
    }

    func updateCounter() {
        cancelButton.title = "\(cancelTitle) (in \(timeout)s)"
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        
        if !sshAskpass.message.isEmpty {
            infoTextField.stringValue = sshAskpass.message
        }
        let defaults = UserDefaults.standard
        switch self.sshAskpass.type {
        case .confirmation, .information:
            if sshAskpass.type == .information {
                okButton.isHidden = true
                cancelTitle = "Close"
                cancelButton.title = cancelTitle
            }
            passwordTextField.isHidden = true
            setDefault(ok: false)
            startCountdownIfAsked()
        case .input:
            // Password AutoFill: the user picks the account from Passwords.
            let autoFill = defaults.bool(forKey: "autoFill")
            if defaults.bool(forKey: "showPassword") {
                addRevealButton()
            }
            if autoFill {
                passwordTextField.contentType = .password
                // room for the Passwords AutoFill popup that opens below the field
                (passwordView.superview as? NSStackView)?.setCustomSpacing(44, after: passwordView)
            }
            // "Save in keychain" and the pre-fill
            if defaults.bool(forKey: "keychain") {
                addSaveControls(account: sshAskpass.accountHint ?? "", autoFill: autoFill)
            }
        }
    }

    @IBAction func cancel(_ sender: Any) {
        timer?.invalidate() // Stop the timer
        exit(1)
    }
    
    // Unticked "Save in keychain" checkbox on the left of the button row;
    // ticking it reveals the user@host field above the password, pre-filled
    // from the prompt text if found. A value saved for that account only
    // pre-fills the password field.
    func addSaveControls(account: String, autoFill: Bool) {
        let password = passwordView
        guard let stack = password.superview as? NSStackView,
              let index = stack.arrangedSubviews.firstIndex(of: password),
              let buttons = cancelButton.superview as? NSStackView else {
            return
        }
        // pre-filled: saved already, so the box starts ticked; unticking it
        // and pressing OK deletes the entry
        if let stored = loadPassword(account: account) {
            passwordTextField.stringValue = stored
            storedAccount = account
        }
        let saved = storedAccount != nil
        let checkBox = NSButton(checkboxWithTitle: "Save in keychain", target: self, action: #selector(saveChanged(_:)))
        checkBox.state = saved ? .on : .off
        // a new row [checkbox ... Cancel OK] in place of the buttons
        replace(buttons, withRow: [checkBox, buttons])
        checkBox.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        buttons.setContentHuggingPriority(.required, for: .horizontal)
        saveCheckBox = checkBox

        let field = NSTextField(string: account)
        field.placeholderString = "user@host"
        field.isHidden = !saved
        // above the password, as in a login form
        stack.insertArrangedSubview(field, at: index)
        if autoFill {
            field.contentType = .username
        }
        field.widthAnchor.constraint(equalTo: password.widthAnchor).isActive = true
        accountField = field
    }

    // A row [password field][eye] in place of the password field, and a plain
    // field over the password field that shows the text while the eye is
    // held. The password field keeps focus and the value.
    func addRevealButton() {
        let plain = NSTextField(string: "")
        plain.isEditable = false
        plain.isSelectable = false
        plain.isBezeled = true
        plain.bezelStyle = .squareBezel
        plain.drawsBackground = true
        plain.backgroundColor = .textBackgroundColor
        plain.textColor = .textColor
        plain.font = passwordTextField.font
        plain.isHidden = true
        plainTextField = plain

        let eye = HoldButton(image: NSImage(systemSymbolName: "eye", accessibilityDescription: "Hold to show password")!,
                             target: nil, action: nil)
        eye.isBordered = false
        eye.toolTip = "Hold to show password"
        eye.onHold = { [weak self] show in self?.reveal(show) }
        eye.setContentHuggingPriority(.required, for: .horizontal)

        guard let row = replace(passwordTextField, withRow: [passwordTextField, eye]) else {
            return
        }
        row.distribution = .fill
        row.spacing = 6
        passwordTextField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        passwordRow = row

        plain.translatesAutoresizingMaskIntoConstraints = false
        // the empty plain field must not pull the password field narrow
        plain.setContentHuggingPriority(.init(1), for: .horizontal)
        plain.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        row.addSubview(plain) // not arranged: lies over the password field
        NSLayoutConstraint.activate([
            plain.leadingAnchor.constraint(equalTo: passwordTextField.leadingAnchor),
            plain.trailingAnchor.constraint(equalTo: passwordTextField.trailingAnchor),
            plain.topAnchor.constraint(equalTo: passwordTextField.topAnchor),
            plain.bottomAnchor.constraint(equalTo: passwordTextField.bottomAnchor),
        ])
    }

    // Puts a full-width horizontal row of views in place of view in its
    // stack view. The row can hold view itself.
    @discardableResult
    func replace(_ view: NSView, withRow views: [NSView]) -> NSStackView? {
        guard let stack = view.superview as? NSStackView,
              let index = stack.arrangedSubviews.firstIndex(of: view) else {
            return nil
        }
        stack.removeArrangedSubview(view)
        view.removeFromSuperview()
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.alignment = .centerY
        stack.insertArrangedSubview(row, at: index)
        row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return row
    }

    // The password field only turns transparent: it keeps focus and value
    func reveal(_ show: Bool) {
        plainTextField?.stringValue = show ? passwordTextField.stringValue : ""
        plainTextField?.isHidden = !show
        passwordTextField.alphaValue = show ? 0 : 1
    }

    @objc func saveChanged(_ sender: NSButton) {
        accountField?.isHidden = sender.state != .on
        fitWindow()
    }

    @IBAction func ok(_ sender: Any) {
        if saveCheckBox?.state == .on, let account = accountField?.stringValue {
            savePassword(account: account, password: password)
        } else if let account = storedAccount {
            deletePassword(account: account)
        }
        print(password)
        exit(0)
    }

    // Internet password for ssh://host with account user, in the login
    // keychain.
    func keychainItem(account: String) -> [CFString: Any]? {
        guard let at = account.lastIndex(of: "@"), at != account.startIndex,
              account.index(after: at) != account.endIndex else {
            return nil
        }
        return [
            kSecClass: kSecClassInternetPassword,
            kSecAttrProtocol: kSecAttrProtocolSSH,
            kSecAttrServer: String(account[account.index(after: at)...]),
            kSecAttrAccount: String(account[..<at]),
        ]
    }

    func loadPassword(account: String) -> String? {
        guard let item = keychainItem(account: account) else {
            return nil
        }
        let query = item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    // A failure only logs: the answer still goes to OpenSSH.
    func savePassword(account: String, password: String) {
        guard let item = keychainItem(account: account) else {
            log("not saved, account is not user@host")
            return
        }
        let value: [CFString: Any] = [
            kSecValueData: password.data(using: .utf8)!,
            kSecAttrLabel: "SSH \(account)",
        ]
        var status = SecItemUpdate(item as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item.merging(value) { $1 } as CFDictionary, nil)
        }
        log("save \(account)", status)
    }

    func deletePassword(account: String) {
        guard let item = keychainItem(account: account) else {
            return
        }
        log("delete \(account)", SecItemDelete(item as CFDictionary))
    }

    func log(_ what: String, _ status: OSStatus? = nil) {
        let detail = status.map { ": \($0) " + (SecCopyErrorMessageString($0, nil) as String? ?? "") } ?? ""
        FileHandle.standardError.write("ssh-askpass: \(what)\(detail)\n".data(using: .utf8)!)
    }
}
