import AppKit
import Foundation
import LocalAuthentication

let defaultBundleID = "com.epicgames.FortniteGame.KAT6C24B76"
let defaultLimit: TimeInterval = 82800
let fileURL = FileManager.default.homeDirectoryForCurrentUser
  .appendingPathComponent(".app_limiter_state.json")

struct State: Codable {
  var seconds: TimeInterval = 0
  var limit: TimeInterval?
  var bundleID: String?
}

func loadState() -> State {
  (try? JSONDecoder().decode(State.self, from: Data(contentsOf: fileURL))) ?? State()
}

func saveState(_ state: State) {
  if let data = try? JSONEncoder().encode(state) {
    try? data.write(to: fileURL)
  }
}

var state = loadState()
var bundleID: String { state.bundleID ?? defaultBundleID }
var limit: TimeInterval { state.limit ?? defaultLimit }
var savedSeconds: TimeInterval {
  get { state.seconds }
  set { state.seconds = newValue }
}
var sessionStart: Date?
var timer: Timer?
var statusItem: NSStatusItem?

func formatTime(_ interval: TimeInterval) -> String {
  let total = max(0, Int(interval))
  let h = total / 3600
  let m = (total % 3600) / 60
  let s = total % 60
  return "\(h)h \(m)m \(s)s"
}

func updateStatusBar() {
  let rem = max(0, limit - elapsed())
  statusItem?.button?.title = "⏱ \(formatTime(rem))"
}

func save() {
  saveState(state)
}

func requireAuth(reason: String) {
  let context = LAContext()
  var error: NSError?
  guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
    print("Autenticazione non disponibile: \(error?.localizedDescription ?? "errore")")
    exit(1)
  }
  let sem = DispatchSemaphore(value: 0)
  var ok = false
  context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
    ok = success
    sem.signal()
  }
  sem.wait()
  if !ok {
    print("Autenticazione annullata o password errata.")
    exit(1)
  }
}

func runningLimiterPIDs() -> [Int32] {
  let myPID = ProcessInfo.processInfo.processIdentifier
  let task = Process()
  task.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
  task.arguments = ["-x", "app_limiter"]
  let pipe = Pipe()
  task.standardOutput = pipe
  try? task.run()
  task.waitUntilExit()
  let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
  return output.split(separator: "\n")
    .compactMap { Int32($0.trimmingCharacters(in: .whitespaces)) }
    .filter { $0 != myPID }
}

if CommandLine.arguments.count > 1 && CommandLine.arguments[1] != "--fg" {
  let cmd = CommandLine.arguments[1].lowercased()
  switch cmd {
  case "reset":
    requireAuth(reason: "azzerare le ore accumulate")
    state.seconds = 0
    save()
    print("Conteggio azzerato (limite attuale: \(String(format: "%.2f", limit / 3600))h).")
    exit(0)
  case "ore", "set":
    guard CommandLine.arguments.count > 2,
          let hours = Double(CommandLine.arguments[2]),
          hours > 0 else {
      print("Uso: ./app_limiter ore <numero_ore> (es. ./app_limiter ore 2.5)")
      exit(1)
    }
    requireAuth(reason: "cambiare il limite di ore")
    state.limit = hours * 3600
    save()
    print("Limite impostato a \(hours)h (\(Int(hours * 3600))s).")
    exit(0)
  case "add":
    guard CommandLine.arguments.count > 2,
          let hours = Double(CommandLine.arguments[2]),
          hours > 0 else {
      print("Uso: ./app_limiter add <numero_ore> (es. ./app_limiter add 1)")
      exit(1)
    }
    requireAuth(reason: "aggiungere ore al timer")
    state.limit = limit + (hours * 3600)
    save()
    print("Aggiunte \(hours)h. Nuovo limite: \(String(format: "%.2f", limit / 3600))h.")
    exit(0)
  case "app", "bundle":
    guard CommandLine.arguments.count > 2,
          !CommandLine.arguments[2].trimmingCharacters(in: .whitespaces).isEmpty else {
      print("Uso: ./app_limiter app <bundleID> (es. ./app_limiter app com.apple.Safari)")
      exit(1)
    }
    requireAuth(reason: "cambiare l'app monitorata")
    state.bundleID = CommandLine.arguments[2].trimmingCharacters(in: .whitespaces)
    save()
    print("App monitorata impostata a: \(bundleID)")
    exit(0)
  case "annulla", "stop":
    requireAuth(reason: "fermare il monitoraggio")
    let myPID = ProcessInfo.processInfo.processIdentifier
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    task.arguments = ["-x", "app_limiter"]
    let pipe = Pipe()
    task.standardOutput = pipe
    try? task.run()
    task.waitUntilExit()
    let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    var stopped = 0
    for line in output.split(separator: "\n") {
      if let pid = Int32(line.trimmingCharacters(in: .whitespaces)), pid != myPID {
        kill(pid, SIGTERM)
        stopped += 1
      }
    }
    print(stopped > 0 ? "Monitoraggio fermato (\(stopped) processo/i terminato/i)." : "Nessun processo app_limiter attivo.")
    exit(0)
  case "status":
    let myPID = ProcessInfo.processInfo.processIdentifier
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    task.arguments = ["-x", "app_limiter"]
    let pipe = Pipe()
    task.standardOutput = pipe
    try? task.run()
    task.waitUntilExit()
    let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let pids = output.split(separator: "\n")
      .compactMap { Int32($0.trimmingCharacters(in: .whitespaces)) }
      .filter { $0 != myPID }

    let used = Int(savedSeconds)
    let rem = max(0, Int(limit - savedSeconds))
    print("Stato: \(pids.isEmpty ? "Non attivo" : "Attivo (PID: \(pids.map(String.init).joined(separator: ", ")))")")
    print("App monitorata: \(bundleID)")
    print("Tempo usato: \(used / 3600)h \((used % 3600) / 60)m \(used % 60)s")
    print("Tempo rimasto: \(rem / 3600)h \((rem % 3600) / 60)m \(rem % 60)s")
    print("Limite impostato: \(String(format: "%.2f", limit / 3600))h")
    exit(0)
  default:
    print("""
    Comandi disponibili:
      ./app_limiter              Avvia il monitoraggio in background
      ./app_limiter --fg         Avvia il monitoraggio in primo piano
      ./app_limiter status       Mostra stato, tempo usato e tempo rimasto
      ./app_limiter reset        Azzera le ore accumulate
      ./app_limiter ore <ore>    Cambia il limite di ore (es. 2.5)
      ./app_limiter add <ore>    Aggiunge ore al limite attuale (es. 1)
      ./app_limiter app <id>     Cambia il bundleID dell'app da monitorare
      ./app_limiter annulla      Ferma il monitoraggio attivo
    """)
    exit(0)
  }
}

if !CommandLine.arguments.contains("--fg") {
  let existing = runningLimiterPIDs()
  if !existing.isEmpty {
    print("app_limiter è già attivo (PID: \(existing.map(String.init).joined(separator: ", "))).")
    exit(0)
  }
  let task = Process()
  task.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
  task.arguments = ["--fg"]
  task.standardInput = FileHandle.nullDevice
  task.standardOutput = FileHandle.nullDevice
  task.standardError = FileHandle.nullDevice
  try? task.run()
  print("app_limiter avviato in background (PID: \(task.processIdentifier)).")
  exit(0)
}

func elapsed() -> TimeInterval {
  savedSeconds + (sessionStart.map { Date().timeIntervalSince($0) } ?? 0)
}



func showRemaining(app: NSRunningApplication) {
  let rem = max(0, limit - elapsed())
  let h = Int(rem) / 3600
  let m = (Int(rem) % 3600) / 60
  let s = Int(rem) % 60

  let nsApp = NSApplication.shared
  nsApp.setActivationPolicy(.accessory)
  nsApp.activate(ignoringOtherApps: true)
  let alert = NSAlert()
  alert.messageText = "Ore rimaste per \(app.localizedName ?? bundleID)"
  alert.informativeText = "\(h)h \(m)m \(s)s"
  alert.addButton(withTitle: "OK")
  alert.window.level = .floating
  alert.runModal()
}

func startTracking(app: NSRunningApplication) {
  if elapsed() >= limit { app.terminate(); exit(0) }
  sessionStart = Date()
  statusItem?.isVisible = true
  updateStatusBar()
  showRemaining(app: app)

  timer?.invalidate()
  timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
    let isRunning = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
    if !isRunning {
      if let start = sessionStart {
        savedSeconds += Date().timeIntervalSince(start)
        sessionStart = nil
        save()
      }
      timer?.invalidate()
      statusItem?.isVisible = false
      return
    }
    if elapsed() >= limit {
      savedSeconds = limit
      sessionStart = nil
      save()
      app.terminate()
      timer?.invalidate()
      exit(0)
    } else if let start = sessionStart {
      savedSeconds += Date().timeIntervalSince(start)
      sessionStart = Date()
      save()
      updateStatusBar()
    }
  }
}

let nc = NSWorkspace.shared.notificationCenter

nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { n in
  guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
        app.bundleIdentifier == bundleID else { return }
  startTracking(app: app)
}

nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { n in
  guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
        app.bundleIdentifier == bundleID,
        let start = sessionStart else { return }

  timer?.invalidate()
  savedSeconds += Date().timeIntervalSince(start)
  sessionStart = nil
  save()
  statusItem?.isVisible = false
}

NSApplication.shared.setActivationPolicy(.accessory)
statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
statusItem?.isVisible = false
updateStatusBar()
let menu = NSMenu()
menu.addItem(NSMenuItem(title: "App: \(bundleID)", action: nil, keyEquivalent: ""))
statusItem?.menu = menu

if let runningApp = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleID }) {
  startTracking(app: runningApp)
}
NSApplication.shared.run()
