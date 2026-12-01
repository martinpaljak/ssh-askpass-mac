# SPDX-FileCopyrightText: 2026 Martin Paljak
# SPDX-License-Identifier: BSD-2-Clause
#
# The notarized release. make cask sets version and sha256 from the app and
# build/SSHAskpass.zip, which must be the file uploaded to the release.
cask "ssh-askpass-mac" do
  version "26.12.1"
  sha256 "9c5d4a931383d99f0209ba27b7339eb1cf9b18491b1fcba061396ab989e5ccc0"

  url "https://github.com/martinpaljak/ssh-askpass-mac/releases/download/v#{version}/SSHAskpass.zip"
  name "SSHAskpass"
  desc "Passphrase and confirmation dialog for OpenSSH on macOS"
  homepage "https://github.com/martinpaljak/ssh-askpass-mac"

  depends_on macos: :sonoma

  app "SSHAskpass.app"

  # launchd refuses a quarantined plist, also through the symlink.
  postflight do
    system_command "/usr/bin/xattr",
                   args:         ["-d", "com.apple.quarantine",
                                  "#{appdir}/SSHAskpass.app/Contents/Resources/com.hardssh.ssh-askpass-mac.plist"],
                   must_succeed: false
  end

  uninstall launchctl: "com.hardssh.ssh-askpass-mac"

  zap trash: [
    "~/Library/LaunchAgents/com.hardssh.ssh-askpass-mac.plist",
    "~/Library/Preferences/com.hardssh.ssh-askpass-mac.plist",
  ]

  caveats <<~EOS
    To set SSH_ASKPASS for the whole login session, load its Launch Agent:
      ln -s #{appdir}/SSHAskpass.app/Contents/Resources/com.hardssh.ssh-askpass-mac.plist ~/Library/LaunchAgents/
      launchctl load -w ~/Library/LaunchAgents/com.hardssh.ssh-askpass-mac.plist
  EOS
end
