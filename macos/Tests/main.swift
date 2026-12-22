import Foundation
import Darwin

signal(SIGPIPE, SIG_IGN)
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: tmp) }

func expectFailure(_ action: () throws -> Void) {
    do { try action(); fatalError("Expected failure") } catch { }
}

let file = tmp.appendingPathComponent("dictionary.json")
let store = try DictionaryStore(file: file)
try store.set("zabil", Rule(mode: .prefer, value: "забыл"))
try store.set("GitHub", Rule(mode: .keep, value: ""))
try store.set("šas", Rule(mode: .replace, value: "щас"))
let reloaded = try DictionaryStore(file: file)
precondition(reloaded.rules == store.rules)
try reloaded.set("šas", Rule(mode: .replace, value: "сейчас"))
try reloaded.set("šas", nil)
let after = try DictionaryStore(file: file)
precondition(after.rules["šas"] == nil && after.rules.count == 2)
expectFailure { try store.set("bad", Rule(mode: .prefer, value: "2 words")) }

let worker = Worker(root: root, idleSeconds: 0.1)
let start = Date()
let cold = try worker.convert("my kupili ugol dlya grilya", rules: [:])
precondition(cold.text == "мы купили уголь для гриля" && cold.scored > 0)
let warm = Date()
let again = try worker.convert("poverni za ugol doma", rules: [:])
precondition(again.text == "поверни за угол дома")
print("Swift worker cold", warm.timeIntervalSince(start), "warm", Date().timeIntervalSince(warm))
let correction = try worker.convert("ya zabil password", rules: store.rules)
precondition(correction.text == "я забыл password")
let pairs = try worker.convert("🙂 privet, privet! GitHub šas", rules: store.rules).pairs
precondition(pairs.map { $0.id } == [0,1,2,3] && pairs[1].start == 13 && pairs[3].value == "щас")
let recent = Recent()
recent.remember(pairs, at: start)
precondition(recent.pairs(at: start.addingTimeInterval(299)).count == 4)
precondition(recent.pairs(at: start.addingTimeInterval(300)).isEmpty)
recent.remember(pairs)
recent.remember([])
precondition(recent.pairs().isEmpty)
RunLoop.current.run(until: Date().addingTimeInterval(0.3))
precondition(!worker.running)
expectFailure { _ = try worker.convert(String(repeating: "a", count: 16385), rules: [:]) }
expectFailure { _ = try worker.convert("privet", rules: [:], timeout: 0.001) }
precondition(!worker.running)
let recovered = try worker.convert("privet", rules: [:])
precondition(recovered.text == "привет")
worker.stop()

let fixture = try Data(contentsOf: root.appendingPathComponent("tests/fixtures/worker.json"))
let contract = try JSONSerialization.jsonObject(with: fixture) as! [String: Any]
let request = Request(text: "🙂 privet, Alex!", rules: [:])
var response = contract["response"] as! [String: Any]
func validate() throws {
    _ = try Reply.validate(JSONSerialization.data(withJSONObject: response), for: request)
}
expectFailure { try validate() } // wrong ID
response["id"] = request.id
try validate()
response["text"] = "привет"
expectFailure { try validate() }

for code in ["import os; os._exit(1)", "print('not JSON')", "import time; time.sleep(2); print('{}')"] {
    let bad = Worker(root: root, arguments: ["-c", code])
    expectFailure { _ = try bad.convert("privet", rules: [:], timeout: 0.25) }
    precondition(!bad.running)
}
print("Swift tests passed")
