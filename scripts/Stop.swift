import AppKit

let target = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
for app in NSRunningApplication.runningApplications(withBundleIdentifier: "local.translitka.development")
where app.bundleURL?.resolvingSymlinksInPath().path == target.path {
    guard app.terminate() else { exit(1) }
    let deadline = Date().addingTimeInterval(5)
    while !app.isTerminated && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    guard app.isTerminated else { exit(1) }
}
