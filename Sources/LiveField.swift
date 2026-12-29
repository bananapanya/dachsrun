import AppKit
import SwiftUI

/// AppKit reports typed text only once an input method commits it, and Korean keeps the last syllable open.
/// Results would trail the screen by one syllable, and the ↩ that completes it would do nothing else.
private final class LiveEditor: NSTextView {
    var command: (NSEvent) -> Bool = { _ in false }
    private var closing: NSEvent?
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string,selectedRange:selectedRange,replacementRange:replacementRange)
        NotificationCenter.default.post(name:NSText.didChangeNotification,object:self)
    }
    override func keyDown(with event: NSEvent) {
        closing = hasMarkedText() ? event : nil
        super.keyDown(with:event)
    }
    // Called only for keys the input method passed on, so candidate windows keep their arrows and ↩.
    // The method runs in another process and may answer after keyDown has returned.
    override func doCommand(by selector: Selector) {
        let event = closing
        closing = nil
        if let event, command(event) { return }
        super.doCommand(by:selector)
    }
    /// Drops an open syllable. Unmarking would report it as typed text instead.
    func abandonComposition() {
        guard hasMarkedText() else { return }
        inputContext?.discardMarkedText()
        super.setMarkedText("",selectedRange:NSRange(),replacementRange:markedRange())
    }
}
private final class FindCell: NSTextFieldCell {
    override func fieldEditor(for controlView: NSView) -> NSTextView? {
        (controlView as? FindField)?.editor ?? super.fieldEditor(for:controlView)
    }
}
final class FindField: NSTextField {
    /// Handles the key that ended a composition. The panel sees every other key before the field does.
    var command: (NSEvent) -> Bool = { _ in false }
    fileprivate lazy var editor: LiveEditor = {
        let view = LiveEditor()
        view.isFieldEditor = true
        view.command = { [weak self] in self?.command($0) ?? false }
        return view
    }()
    override class var cellClass: AnyClass? { get { FindCell.self } set { } }
    override var focusRingType: NSFocusRingType { get { isBezeled ? .default : .none } set { } }
}

/// The field behind every search and name. SwiftUI's own field also waits for committed text.
struct LiveField: NSViewRepresentable {
    @Binding var text: String
    let prompt: String
    var label: String?
    var size: CGFloat = 13
    var bezel = false
    var focused = false
    var editable = true
    var submit: (() -> Void)?
    var command: (NSEvent) -> Bool = { _ in false }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: LiveField
        var enabled = true
        init(_ parent: LiveField) { self.parent = parent }
        func controlTextDidChange(_ note: Notification) {
            if let field = note.object as? NSTextField { parent.text = field.stringValue }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)), let submit = parent.submit else { return false }
            submit()
            return true
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> FindField {
        let field = FindField()
        field.isBordered = false
        field.drawsBackground = false
        // The same look as a SwiftUI field with a rounded border.
        if bezel { field.isBezeled = true; field.bezelStyle = .roundedBezel }
        dress(field)
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        field.setAccessibilityLabel(label ?? prompt)
        field.delegate = context.coordinator
        field.isEditable = editable
        field.isSelectable = editable
        if focused && editable { DispatchQueue.main.async { field.window?.makeFirstResponder(field) } }
        return field
    }
    /// Letters, colours and the insertion point of the theme. A field with a border is a control of macOS and keeps its own.
    private func dress(_ field: FindField) {
        let font = bezel ? .systemFont(ofSize:size) : Theme.typeface(size), own = !bezel && !Theme.skin.system
        field.font = font
        field.textColor = own ? Theme.color(\.text) : .labelColor
        field.placeholderAttributedString = NSAttributedString(string:prompt,attributes:[.font:font,.foregroundColor:bezel ? .placeholderTextColor : Theme.skin == .liquid ? .secondaryLabelColor : Theme.color(\.faint)])
        if !bezel { field.editor.insertionPointColor = Theme.skin.system && Theme.tint == .system ? .controlAccentColor : Theme.color(\.accent) }
    }
    func updateNSView(_ field: FindField, context: Context) {
        context.coordinator.parent = self
        field.command = command
        // The search is switched off while a clip is written. Asking for the keys before it is back on would be refused.
        let back = !context.coordinator.enabled && context.environment.isEnabled && focused && editable
        context.coordinator.enabled = context.environment.isEnabled
        field.isEnabled = context.environment.isEnabled
        if field.font != (bezel ? .systemFont(ofSize:size) : Theme.typeface(size)) || field.placeholderAttributedString?.string != prompt { dress(field) }
        if field.accessibilityLabel() != label ?? prompt { field.setAccessibilityLabel(label ?? prompt) }
        if back { DispatchQueue.main.async { if field.currentEditor() == nil { field.window?.makeFirstResponder(field) } } }
        // Typing keeps both in step, so a difference means the text was cleared or shortened elsewhere.
        if field.stringValue != text {
            field.editor.abandonComposition()
            field.stringValue = text
            // AppKit marks a text that is put into an empty field, and the next letter would replace it.
            field.currentEditor()?.selectedRange = NSRange(location:(text as NSString).length,length:0)
        }
    }
}

/// `@State` is a macro in newer SDKs and needs a compiler plugin that the command line tools lack.
typealias LocalState<Value> = SwiftUI.State<Value>
