import AppKit

let target = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
let _ = NSApplication.shared
let pasteboard = NSPasteboard.withUniqueName()
defer { pasteboard.releaseGlobally() }
for (source, expected) in [("privet, kak dela?", "привет, как дела?"),
                           ("my kupili ugol dlya grilya", "мы купили уголь для гриля")] {
    pasteboard.clearContents()
    pasteboard.setString(source, forType: .string)
    guard NSPerformService("Convert with translitka", pasteboard),
          pasteboard.string(forType: .string) == expected else {
        print("Service did not return the expected conversion. Check Services and dictionary overrides.")
        exit(1)
    }
}
let running = NSRunningApplication.runningApplications(withBundleIdentifier: "local.translitka.app")
guard running.count == 1, running.first?.bundleURL?.resolvingSymlinksInPath().path == target.path else {
    print("Unexpected running application path or duplicate instance.")
    exit(1)
}
print("Installed macOS Service passed both conversions.")
