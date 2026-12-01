// SPDX-FileCopyrightText: 2018-2023 Lukas Zronek
// SPDX-License-Identifier: BSD-2-Clause
//
// main.swift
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

// The Launch Agent runs "ssh-askpass --setenv" at login: point SSH_ASKPASS of
// the login session at this executable, then exit without a dialog. It runs
// this signed executable, not a script, so Login Items shows the app.
if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--setenv" {
    var status: Int32 = 0
    for (name, value) in [("SSH_ASKPASS", Bundle.main.executablePath!), ("SSH_ASKPASS_REQUIRE", "force")] {
        let launchctl = Process()
        launchctl.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        launchctl.arguments = ["setenv", name, value]
        do {
            try launchctl.run()
            launchctl.waitUntilExit()
            if launchctl.terminationStatus != 0 { status = 1 }
        } catch {
            FileHandle.standardError.write("launchctl: \(error)\n".data(using: .utf8)!)
            status = 1
        }
    }
    exit(status)
}

let promptEnv = ProcessInfo.processInfo.environment["SSH_ASKPASS_PROMPT"];

// Preferences when not set with defaults write, see README.md
UserDefaults.standard.register(defaults: [
    "autoFill": true, "showPassword": true, "keychain": true, "clearClipboard": true,
    "delay": 500, "delayRestart": true, "timeout": 0, "screen": "focus",
])

DialogScreen.choose()
SSHAskpass.shared.setup(message: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "", promptEnv: promptEnv)

_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
