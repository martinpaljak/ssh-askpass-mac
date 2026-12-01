// SPDX-FileCopyrightText: 2026 Martin Paljak
// SPDX-License-Identifier: BSD-2-Clause

import Cocoa

// The prompt message, selectable, in the label's font. Lines up to 100
// columns are shown as given (a PEM line never wraps); longer lines wrap at
// 100 columns, so nothing needs sideways scrolling. It is as high as the
// text, up to what keeps the whole dialog within 85% of the screen's free
// height; past that it scrolls, with the scroll bar always shown, so no part
// of the text is hidden.
enum MessageView {
    static let maxColumns: CGFloat = 100
    static let maxScreenShare: CGFloat = 0.85

    // Puts the message view in place of the label, in the label's stack view
    // at the same position, with the label's text and font. Call it when the
    // label is in its window and the rest of the dialog is set up, before the
    // window takes its size. A second call does nothing.
    static func replace(_ label: NSTextField, on screen: NSScreen?) {
        guard let stack = label.superview as? NSStackView,
              let index = stack.arrangedSubviews.firstIndex(of: label),
              let font = label.font,
              let window = label.window, let content = window.contentView,
              let screen = screen ?? window.screen ?? NSScreen.main
        else { return }
        let dialogWithoutMessage = window.frameRect(forContentRect: NSRect(origin: .zero, size: content.fittingSize)).height
            - label.fittingSize.height

        let text = MessageTextView()
        text.string = label.stringValue
        text.font = font
        text.textColor = .labelColor
        text.isEditable = false
        text.isSelectable = true
        text.drawsBackground = false
        text.textContainerInset = .zero
        text.isHorizontallyResizable = false
        text.isVerticallyResizable = true
        guard let layout = text.layoutManager, let container = text.textContainer else { return }
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false

        // The width of the longest line, up to maxColumns; then the height of
        // the text wrapped at that width
        let column = (" " as NSString).size(withAttributes: [.font: font]).width
        container.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        let width = min(ceil(layout.usedRect(for: container).width), ceil(maxColumns * column))
        container.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        let height = ceil(layout.usedRect(for: container).height)
        text.setFrameSize(NSSize(width: width, height: height))
        let room = max(floor(screen.visibleFrame.height * maxScreenShare - dialogWithoutMessage),
                       ceil(3 * layout.defaultLineHeight(for: font)))
        let visible = NSSize(width: width, height: min(height, room))

        let scroll = NSScrollView()
        scroll.documentView = text
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = height > visible.height
        // A message that scrolls shows its scroll bar all the time, also
        // where the system setting hides scroll bars until scrolling
        scroll.autohidesScrollers = false
        scroll.scrollerStyle = .legacy
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let size = NSScrollView.frameSize(forContentSize: visible,
                                          horizontalScrollerClass: nil,
                                          verticalScrollerClass: scroll.hasVerticalScroller ? NSScroller.self : nil,
                                          borderType: .noBorder, controlSize: .regular, scrollerStyle: .legacy)
        scroll.widthAnchor.constraint(equalToConstant: size.width).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: size.height).isActive = true

        stack.removeArrangedSubview(label)
        label.removeFromSuperview()
        stack.insertArrangedSubview(scroll, at: index)
    }
}

// The keys that move the default button belong to the dialog, also when the
// message has the focus (after a click in it). With a modifier they stay
// here, so Shift and an arrow still extend the selection.
private final class MessageTextView: NSTextView {
    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.shift, .control, .option, .command])
        if let key = event.key, ViewController.switchKeys.contains(key), modifiers.isEmpty {
            nextResponder?.keyDown(with: event)
        } else {
            super.keyDown(with: event)
        }
    }
}
