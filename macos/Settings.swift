import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var store: DictionaryStore
    let worker: Worker
    @State private var login = SMAppService.mainApp.status
    @State private var warning = ""
    @State private var filter = ""
    @State private var pendingRemoval: String?
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Dev"

    private var keys: [String] {
        store.rules.keys.filter { key in
            filter.isEmpty || key.localizedCaseInsensitiveContains(filter)
                || store.rules[key]!.value.localizedCaseInsensitiveContains(filter)
        }.sorted()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("translitka").font(.title2.bold())
                    Text("Version \(version)  ·  Runs offline").foregroundStyle(.secondary)
                }
                Spacer()
                Text("⌃ ⌥ ⌘ T").font(.system(.body, design: .rounded).weight(.medium))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
                    .help("Default shortcut. To change it, open Keyboard Shortcuts → Services.")
            }.padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            Form {
                Section {
                    Toggle("Launch at login", isOn: Binding(
                        get: { login == .enabled || login == .requiresApproval },
                        set: updateLogin
                    )).toggleStyle(.switch)
                    if login == .requiresApproval {
                        Button("Review approval in Login Items…") {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                    }
                    TimelineView(.periodic(from: .now, by: 2)) { _ in
                        LabeledContent("RuBERT-tiny2") {
                            HStack(spacing: 6) {
                                Circle().fill(worker.modelLoaded ? Color.green : .secondary).frame(width: 7, height: 7)
                                Text(worker.modelLoaded ? "Loaded" : "Loads on demand")
                            }
                        }
                    }
                    if !warning.isEmpty { Text(warning).foregroundStyle(.red) }
                }
                Section("Personal dictionary · \(store.rules.count)") {
                    if store.rules.isEmpty {
                        Text("After converting text, choose Correct last conversion… from the Я menu to save a spelling.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        TextField("Find a word", text: $filter)
                        if keys.isEmpty { Text("No matching words").foregroundStyle(.secondary) }
                        ForEach(keys, id: \.self) { key in
                            if let rule = store.rules[key] {
                                HStack {
                                    Text(key).fontWeight(.medium)
                                    if rule.mode != .keep {
                                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                                        Text(rule.value)
                                    }
                                    Spacer()
                                    Text(rule.mode.title).foregroundStyle(.secondary)
                                    Button { pendingRemoval = key } label: { Image(systemName: "trash") }
                                        .buttonStyle(.borderless).help("Remove rule for \(key)")
                                }
                            }
                        }
                    }
                }
            }.formStyle(.grouped)
        }
        .frame(width: 480, height: 445)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login = SMAppService.mainApp.status
        }
        .alert("Remove the rule for “\(pendingRemoval ?? "")”?", isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { key in
            Button("Remove", role: .destructive) {
                do { try store.set(key, nil); warning = "" }
                catch { warning = "Could not update your dictionary." }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func updateLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            warning = ""
        } catch {
            warning = "Could not update Login Items. Check System Settings → General → Login Items & Extensions."
        }
        login = SMAppService.mainApp.status
    }
}
