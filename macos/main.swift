import AppKit
#if STANDALONE
import SwiftUI
#endif

final class Translitka: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let recent = Recent()
    private var expiration: Timer?
    private var store: DictionaryStore!
    private var worker: Worker!
    private var status: NSStatusItem!
    private var panel: NSPanel?
    private var settings: NSWindow?
    private let words = NSPopUpButton()
    private let mode = NSPopUpButton()
    private let spelling = NSTextField()
    private let feedback = NSTextField(labelWithString: "")
    private var message = "Select text and press ⌃⌥⌘T"

    func applicationDidFinishLaunching(_ note: Notification) {
        #if STANDALONE
        worker = Worker(resources: Bundle.main.resourceURL!)
        #else
        let path = Bundle.main.path(forResource: "checkout", ofType: "txt")!
        let root = try! String(contentsOfFile: path, encoding: .utf8)
        worker = Worker(root: URL(fileURLWithPath: root))
        #endif
        let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("translitka/dictionary.json")
        store = try? DictionaryStore(file: file)
        if store == nil { message = "Cannot read dictionary.json" }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "Я"
        status.button?.toolTip = "translitka"
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        NSApp.servicesProvider = self
        #if !STANDALONE
        NSUpdateDynamicServices()
        #endif
        let editMenu = NSMenu(title: "Edit")
        for (title, action, key) in [("Cut", #selector(NSText.cut(_:)), "x"),
                                    ("Copy", #selector(NSText.copy(_:)), "c"),
                                    ("Paste", #selector(NSText.paste(_:)), "v"),
                                    ("Select All", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = NSMenu(title: "translitka")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = editMenu
        NSApp.mainMenu = main
    }

    func applicationWillTerminate(_ note: Notification) { worker?.stop() }

    @objc func translitka(_ pasteboard: NSPasteboard, userData: String?,
                         error failure: AutoreleasingUnsafeMutablePointer<NSString?>) {
        forget()
        guard let input = pasteboard.string(forType: .string), !input.isEmpty else { return }
        guard let store else { failure.pointee = message as NSString; return }
        do {
            let reply = try worker.convert(input, rules: store.rules)
            if !input.utf8.elementsEqual(reply.text.utf8) {
                // Claim the private Service pasteboard so the requesting app
                // sees a changed item, after validating the entire response.
                pasteboard.clearContents()
                guard pasteboard.setString(reply.text, forType: .string) else { throw Problem.invalid }
            }
            recent.remember(reply.pairs)
            expiration = Timer.scheduledTimer(withTimeInterval: 300, repeats: false) {
                [weak self] _ in self?.forget()
            }
            message = "Select text and press ⌃⌥⌘T"
            status.button?.title = "Я"
        } catch {
            message = error.localizedDescription
            status.button?.title = "Я!"
            failure.pointee = message as NSString
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: "translitka", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: message, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        let correct = menu.addItem(withTitle: "Correct last conversion…",
            action: recent.pairs().isEmpty ? nil : #selector(edit), keyEquivalent: "")
        correct.target = self
        #if STANDALONE
        let preferences = menu.addItem(withTitle: "Settings…",
            action: store == nil ? nil : #selector(showSettings), keyEquivalent: ",")
        preferences.target = self
        #else
        let remove = NSMenu()
        for (key, rule) in (store?.rules ?? [:]).sorted(by: { $0.key < $1.key }) {
            let detail = rule.mode == .keep ? rule.mode.title : "\(rule.value) · \(rule.mode.title)"
            let item = remove.addItem(withTitle: "\(key) → \(detail)", action: #selector(deleteRule(_:)), keyEquivalent: "")
            item.representedObject = key
            item.target = self
        }
        let rules = menu.addItem(withTitle: "Remove dictionary entry", action: nil, keyEquivalent: "")
        if !remove.items.isEmpty { rules.submenu = remove }
        #endif
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit translitka", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
    }

    #if STANDALONE
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let panel, panel.isVisible { panel.makeKeyAndOrderFront(nil) }
        else { showSettings() }
        return true
    }

    @objc private func showSettings() {
        guard let store else { return }
        if settings == nil {
            let view = SettingsView(store: store, worker: worker)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.title = "translitka Settings"
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }
    #else
    @objc private func deleteRule(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        do { try store.set(key, nil) }
        catch { message = "Could not update the dictionary." }
    }

    #endif

    @objc private func forget() {
        expiration?.invalidate()
        recent.clear()
        panel?.close()
        words.removeAllItems()
        spelling.stringValue = ""
        spelling.undoManager?.removeAllActions()
    }

    private func makePanel() -> NSPanel {
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 272),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Correct last conversion"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.level = .floating
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        let view = window.contentView!
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])
        words.target = self
        words.action = #selector(selectWord)
        mode.addItems(withTitles: Mode.allCases.map(\.title))
        mode.target = self
        mode.action = #selector(updateMode)
        spelling.placeholderString = "Russian spelling"
        spelling.isAutomaticTextCompletionEnabled = false
        feedback.font = .systemFont(ofSize: 12)
        feedback.textColor = .secondaryLabelColor
        let save = NSButton(title: "Save rule", target: self, action: #selector(saveRule))
        save.keyEquivalent = "\r"
        let cancel = NSButton(title: "Cancel", target: window, action: #selector(NSWindow.performClose(_:)))
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [cancel, save])
        for control in [NSTextField(labelWithString: "Word in the last selection"), words, mode,
                        spelling, feedback, buttons] as [NSView] {
            stack.addArrangedSubview(control)
            if control !== buttons { control.widthAnchor.constraint(equalToConstant: 380).isActive = true }
        }
        window.center()
        return window
    }

    @objc private func edit() {
        let pairs = recent.pairs()
        guard !pairs.isEmpty else { forget(); return }
        if panel == nil { panel = makePanel() }
        words.removeAllItems()
        words.addItems(withTitles: pairs.map { "\($0.id + 1).  \($0.source)  →  \($0.value)" })
        selectWord()
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    private var selection: Pair? {
        let pairs = recent.pairs()
        return pairs.indices.contains(words.indexOfSelectedItem) ? pairs[words.indexOfSelectedItem] : nil
    }

    @objc private func selectWord() {
        guard let pair = selection else { forget(); return }
        let rule = store.rules[pair.source]
        spelling.stringValue = rule?.value ?? (pair.source == pair.value ? "" : pair.value)
        mode.selectItem(at: Mode.allCases.firstIndex(of: rule?.mode ?? .prefer)!)
        updateMode()
    }

    @objc private func updateMode() {
        spelling.isEnabled = Mode.allCases[mode.indexOfSelectedItem] != .keep
        feedback.stringValue = "Applies to future matches with this exact capitalization."
    }

    @objc private func saveRule() {
        guard let pair = selection else { forget(); return }
        let kind = Mode.allCases[mode.indexOfSelectedItem]
        do {
            try store.set(pair.source, Rule(mode: kind, value: kind == .keep ? "" : spelling.stringValue))
            panel?.close()
            message = "Dictionary updated"
        } catch {
            feedback.stringValue = (error as? Problem)?.errorDescription ?? "Could not save this rule."
        }
    }
}

signal(SIGPIPE, SIG_IGN)
#if STANDALONE
if CommandLine.arguments.contains("--self-test") {
    let worker = Worker(resources: Bundle.main.resourceURL!)
    do {
        let simple = try worker.convert("privet, kak dela?", rules: [:])
        guard simple.text == "привет, как дела?", !worker.modelLoaded else { throw Problem.invalid }
        let scored = try worker.convert("my kupili ugol dlya grilya", rules: [:])
        guard scored.text == "мы купили уголь для гриля", worker.modelLoaded else { throw Problem.invalid }
        print("Bundled engine passed simple and model-scored conversions.")
        worker.stop()
        exit(0)
    } catch {
        worker.stop()
        print(error.localizedDescription)
        exit(1)
    }
}
#endif
let app = NSApplication.shared
let provider = Translitka()
app.delegate = provider
app.run()
