import AppKit
import Carbon.HIToolbox
import SwiftUI

private let signature: OSType = 0x54504F43
private let keyHandler: EventHandlerUPP = { _, event, opaque in
    guard let event, let opaque else { return OSStatus(eventNotHandledErr) }
    var key = EventHotKeyID()
    guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                            nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
          key.signature == signature else { return OSStatus(eventNotHandledErr) }
    let center = Unmanaged<HotKeys>.fromOpaque(opaque).takeUnretainedValue()
    let id = key.id
    let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
    MainActor.assumeIsolated { center.receive(id, pressed: pressed) }
    return noErr
}

@MainActor
final class HotKeys {
    private var localMonitor: Any?
    private var handler: EventHandlerRef?
    private var active: [UInt32:(key: Shortcut, action: String, ref: EventHotKeyRef)] = [:]
    private var down = Set<UInt32>()
    private var lastID: UInt32 = 0
    var run: (String) -> Void = { _ in }

    init() {
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), keyHandler, 2, &types, Unmanaged.passUnretained(self).toOpaque(), &handler)
        // Some key equivalents are sent directly to the key window rather than through Carbon.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, (event.window?.firstResponder as? ShortcutField.Recorder)?.listening != true,
                      let action = self.action(code:UInt32(event.keyCode), modifiers:event.modifierFlags) else { return false }
                if !event.isARepeat { self.run(action) }
                return true
            }
            return handled ? nil : event
        }
    }

    func action(code: UInt32, modifiers: NSEvent.ModifierFlags) -> String? {
        var flags: UInt32 = 0
        for (mask,bits) in [(NSEvent.ModifierFlags.control,controlKey),(.option,optionKey),(.shift,shiftKey),(.command,cmdKey)]
        where modifiers.contains(mask) { flags |= UInt32(bits) }
        return active.values.first { $0.key.code == code && $0.key.flags == flags }?.action
    }

    func receive(_ id: UInt32, pressed: Bool) {
        if !pressed { down.remove(id); return }
        guard down.insert(id).inserted, let action = active[id]?.action else { return }
        run(action)
    }
    func clear() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor); self.localMonitor = nil }
        for entry in active.values { UnregisterEventHotKey(entry.ref) }
        active.removeAll()
        down.removeAll()
        if let handler { RemoveEventHandler(handler); self.handler = nil }
    }

    func apply(_ requested: [String: Shortcut]) throws {
        if handler == nil && !requested.isEmpty { throw Problem(L10n.hotkeyFailed) }
        var next = active
        var added = [UInt32]()
        for (action,key) in requested {
            if let existing = active.first(where: { $0.value.key.code == key.code && $0.value.key.flags == key.flags }) {
                next[existing.key]?.action = action
                continue
            }
            lastID &+= 1
            var ref: EventHotKeyRef?
            let result = RegisterEventHotKey(key.code, key.flags, EventHotKeyID(signature:signature,id:lastID),
                                             GetApplicationEventTarget(), 0, &ref)
            guard result == noErr, let ref else {
                for i in added { if let entry = next[i] { UnregisterEventHotKey(entry.ref) } }
                throw Problem(L10n.conflict(key.label))
            }
            next[lastID] = (key, action, ref)
            added.append(lastID)
        }
        for (id,entry) in next {
            guard let match = requested[entry.action], match.code == entry.key.code, match.flags == entry.key.flags else {
                UnregisterEventHotKey(entry.ref)
                next.removeValue(forKey:id)
                down.remove(id)
                continue
            }
        }
        active = next
    }
}

struct ShortcutField: NSViewRepresentable {
    var value: Shortcut?
    var assign: (Shortcut) -> Void
    func makeNSView(context: Context) -> Recorder {
        let view = Recorder(title: "", target: nil, action: nil)
        view.target = view
        view.action = #selector(Recorder.begin)
        view.bezelStyle = .rounded
        view.setAccessibilityLabel(L10n.recordShortcut)
        return view
    }
    func updateNSView(_ view: Recorder, context: Context) {
        view.setAccessibilityLabel(L10n.recordShortcut)
        view.normalTitle = value?.label ?? L10n.recordShortcut
        if !view.listening { view.title = view.normalTitle }
        view.assign = assign
    }

    final class Recorder: NSButton {
        var assign: (Shortcut) -> Void = { _ in }
        var listening = false
        var normalTitle = ""
        override var acceptsFirstResponder: Bool { true }
        @objc func begin() {
            window?.makeFirstResponder(self)
            listening = true
            title = L10n.pressKeys
        }
        override func resignFirstResponder() -> Bool {
            listening = false
            title = normalTitle
            return super.resignFirstResponder()
        }
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if listening && window?.firstResponder === self { keyDown(with:event); return true }
            return super.performKeyEquivalent(with:event)
        }
        override func keyDown(with event: NSEvent) {
            guard listening else { super.keyDown(with:event); return }
            if event.keyCode == 53 { window?.makeFirstResponder(nil); return }
            var flags: UInt32 = 0
            var label = ""
            for (mask,flag,mark) in [(NSEvent.ModifierFlags.control,controlKey,"⌃"),(.option,optionKey,"⌥"),
                                     (.shift,shiftKey,"⇧"),(.command,cmdKey,"⌘")] where event.modifierFlags.contains(mask) {
                flags |= UInt32(flag)
                label += mark
            }
            let named: [UInt16:String] = [36:"↩",49:"Space",123:"←",124:"→",125:"↓",126:"↑",51:"⌫"]
            let key = named[event.keyCode] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
            guard flags & 0x1900 != 0, !key.isEmpty, !event.isARepeat else { NSSound.beep(); return }
            window?.makeFirstResponder(nil)
            assign(Shortcut(code:UInt32(event.keyCode),flags:flags,label:label+key))
        }
    }
}
