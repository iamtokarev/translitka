import Foundation
import Darwin

// The Service is synchronous. Each transaction has its own completion and
// result, so even a late read from a discarded child cannot update the editor.
private final class Exchange: @unchecked Sendable {
    let done = DispatchSemaphore(value: 0)
    var result: Result<Reply, Error> = .failure(Problem.unavailable)

    func perform(_ request: Request, data: Data, writer: FileHandle, reader: FileHandle) {
        defer { done.signal() }
        result = Result {
            try writer.write(contentsOf: data)
            var bytes = Data()
            while bytes.count <= 1_048_576 {
                let part = reader.availableData
                guard !part.isEmpty else { throw Problem.unavailable }
                bytes.append(part)
                if bytes.contains(10) {
                    guard bytes.last == 10, bytes.count <= 1_048_576 else { throw Problem.invalid }
                    return try Reply.validate(bytes, for: request)
                }
            }
            throw Problem.invalid
        }
    }
}

final class Worker {
    private let executable: URL
    private let root: URL
    private let arguments: [String]
    private var child: Process?
    private var writer: FileHandle?
    private var reader: FileHandle?
    private var idle: Timer?
    private var busy = false
    private var loaded = false
    let idleSeconds: TimeInterval
    var running: Bool { child?.isRunning == true }
    var modelLoaded: Bool { running && loaded }

    init(resources: URL) {
        root = resources
        executable = resources.appendingPathComponent("python/bin/python3.13")
        arguments = ["-I", "-B", "-u", resources.appendingPathComponent("bundled_worker.py").path]
        idleSeconds = 600
    }

    init(root: URL, arguments: [String] = ["-B", "-u", "-m", "engine.worker"],
         idleSeconds: TimeInterval = 600) {
        self.root = root
        executable = root.appendingPathComponent(".venv/bin/python")
        self.arguments = arguments
        self.idleSeconds = idleSeconds
    }

    private func launch() throws {
        if running { return }
        stop()
        let process = Process()
        let input = Pipe(), output = Pipe()
        process.executableURL = executable
        process.currentDirectoryURL = root
        process.arguments = arguments
        process.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(),
                               "PYTHONUTF8": "1", "HF_HUB_OFFLINE": "1", "TOKENIZERS_PARALLELISM": "false"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        child = process
        writer = input.fileHandleForWriting
        reader = output.fileHandleForReading
    }

    func convert(_ text: String, rules: [String: Rule], timeout: TimeInterval = 20) throws -> Reply {
        guard !busy else { throw Problem.busy }
        guard text.utf8.count <= 16384 else { throw Problem.oversized }
        busy = true
        defer { busy = false }
        let deadline = DispatchTime.now() + timeout
        let request = Request(text: text, rules: rules)
        var data = try JSONEncoder().encode(request)
        data.append(10)
        guard data.count <= 1_048_576 else { throw Problem.oversized }
        idle?.invalidate()
        do {
            try launch()
            guard let writer, let reader else { throw Problem.unavailable }
            let exchange = Exchange()
            let line = data
            DispatchQueue.global(qos: .userInitiated).async {
                exchange.perform(request, data: line, writer: writer, reader: reader)
            }
            guard exchange.done.wait(timeout: deadline) == .success,
                  DispatchTime.now() < deadline else { throw Problem.deadline }
            let reply = try exchange.result.get()
            if reply.scored > 0 { loaded = true }
            idle = Timer.scheduledTimer(withTimeInterval: idleSeconds, repeats: false) {
                [weak self] _ in self?.stop()
            }
            return reply
        } catch {
            stop()
            throw error as? Problem ?? Problem.unavailable
        }
    }

    func stop() {
        idle?.invalidate()
        if let child, child.isRunning { child.terminate() }
        child = nil
        loaded = false
        writer = nil
        reader = nil
    }

    deinit { stop() }
}
