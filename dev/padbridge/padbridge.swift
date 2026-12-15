// padbridge: drive one Switch console's GamePilot daemon from a game controller on this Mac,
// with real holds, and optionally record every input (dev/padbridge/README.md).
//
//   padbridge --console ID [--record FILE]    the daemon the console's holder runs now
//   padbridge --port N [--record FILE]        a daemon by its RPC port
//   ... [--frames DIR [--frame-ms N]]         and save a frame every N ms as DIR/<t_ms>.jpg
//
// The controller's whole state (both sticks past a deadzone, the buttons held) is sent on every
// change as one long hold that replaces the last (`cancel` + `then`), so a hold is unbroken.
// Letting everything go sends `cancel` (drops the queue, releases all). The input lease is taken on
// the first input and released after 3 s idle, so other tools can drive in between. A lease held by
// someone else (-32004, e.g. a program run) stops padbridge with the holder's name.
// Frames come over a second connection (`backend.save_frame`, as `gamepilot ctl shot`), so a slow
// shot never delays the controller's.
import Darwin
import Foundation
import GameController
import ImageIO
import Network
import UniformTypeIdentifiers

let t0 = Date()
let deadzone: Float = 0.2
let pollSeconds = 0.016
let idleReleaseSeconds = 3.0
let renewHoldSeconds = 5.0
let renewLeaseSeconds = 10.0
let leaseTtlMs = 30000
let holdMsLong = 10000
let leaseHeld = -32004
var frameWidth = 640
let frameJpegQuality = 0.8
let frameReplySeconds = 5.0

func ms() -> Int { Int(Date().timeIntervalSince(t0) * 1000) }
func say(_ s: String) { print("\(ms())\t\(s)"); fflush(stdout) }
func fail(_ s: String) -> Never {
    FileHandle.standardError.write("padbridge: \(s)\n".data(using: .utf8)!)
    exit(2)
}

let usage = """
    usage: padbridge --console ID [--port N] [--record FILE] [--frames DIR [--frame-ms N] [--frame-width N]]
      --console ID   the console to drive: its holder's daemon, as `gamepilot console status` shows it
      --port N       the daemon's RPC port, instead of looking it up (or to override it)
      --record FILE  write every controller state change to FILE (TSV); off by default
      --frames DIR   save the daemon's frame every --frame-ms as DIR/<t_ms>.jpg, 640 px wide,
                     t_ms on the recording's clock; off by default
      --frame-ms N   milliseconds between frames (default 500)
      --frame-width N  the saved frames' width in px (default 640; 1920 keeps the capture's)
    """

// --- arguments ---
var consoleId: String?
var portArg: UInt16?
var recordPath: String?
var framesDir: String?
var frameMs = 500
var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let a = args.removeFirst()
    if a == "-h" || a == "--help" { print(usage); exit(0) }
    guard let v = args.first else { fail("\(a) needs a value\n\(usage)") }
    args.removeFirst()
    switch a {
    case "--console": consoleId = v
    case "--port":
        guard let p = UInt16(v), p > 0 else { fail("bad --port \(v)") }
        portArg = p
    case "--record": recordPath = v
    case "--frames": framesDir = v
    case "--frame-ms":
        guard let n = Int(v), n > 0 else { fail("bad --frame-ms \(v)") }
        frameMs = n
    case "--frame-width":
        guard let n = Int(v), n >= 64 else { fail("bad --frame-width \(v)") }
        frameWidth = n
    default: fail("unknown argument \(a)\n\(usage)")
    }
}

// --- the console's daemon, from its claim (src/core/console_claim: Claim.default_root) ---
// <runs>/.consoles/<id>/claim.json names the holder (a run or a session) and the daemon it runs
// now; <runs> is $GAMEPILOT_RUNS, else $HOME/.local/share/gamepilot/runs, as the gamepilot CLI.
func runsDir() -> String {
    let env = ProcessInfo.processInfo.environment
    if let r = env["GAMEPILOT_RUNS"], !r.isEmpty { return r }
    let home = env["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? "."
    return home + "/.local/share/gamepilot/runs"
}

func alive(_ pid: Int32) -> Bool { kill(pid, 0) == 0 || errno == EPERM }

struct Holder { let kind: String; let id: String; let owner: String; let port: UInt16? }

func holder(of console: String) -> Holder {
    if console.isEmpty || console.contains("/") { fail("bad console id \(console)") }
    let path = runsDir() + "/.consoles/" + console + "/claim.json"
    guard let data = FileManager.default.contents(atPath: path) else {
        fail("console \(console) is free: start a session on it first (the hub's Drive by Hand)")
    }
    guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let pid = o["pid"] as? Int else { fail("console \(console): its claim.json cannot be read") }
    if !alive(Int32(pid)) { fail("console \(console) is free: its last holder (pid \(pid)) is gone") }
    let d = o["daemon"] as? [String: Any]
    return Holder(kind: o["kind"] as? String ?? "?", id: o["id"] as? String ?? "?",
                  owner: o["owner"] as? String ?? "?", port: (d?["port"] as? Int).flatMap { UInt16(exactly: $0) })
}

let port: UInt16
var target: String
if let id = consoleId {
    let h = holder(of: id)
    target = "console \(id) (\(h.kind) \(h.id), owner \(h.owner))"
    if let p = portArg { port = p; target += ", port \(p) from --port" }
    else if let p = h.port { port = p }
    else { fail("console \(id): its \(h.kind) \(h.id) runs no daemon right now") }
} else if let p = portArg {
    port = p
    target = "the daemon"
} else { fail("which console? give --console ID or --port N\n\(usage)") }

// --- the recording: one line per state change ---
var rec: FileHandle?
if let path = recordPath {
    guard FileManager.default.createFile(atPath: path, contents: nil),
          let h = FileHandle(forWritingAtPath: path) else { fail("cannot write \(path)") }
    rec = h
}
func record(_ s: String) { rec?.write("\(ms())\t\(s)\n".data(using: .utf8)!) }
rec?.write("# t_ms\tleft_x\tleft_y\tright_x\tright_y\tbuttons (unix start \(Int(t0.timeIntervalSince1970 * 1000)))\n"
    .data(using: .utf8)!)

// --- frames: a second connection asks for one frame at a time ---
// The daemon writes a PNG beside the JPEG (it saves PNG only); a conversion queue shrinks it to
// frameWidth px wide, writes DIR/<t_ms>.jpg and deletes the PNG. A tick while a shot is still
// pending is skipped, so a slow daemon gets fewer frames rather than a backlog.
let shotQ = DispatchQueue(label: "frames")
let jpegQ = DispatchQueue(label: "jpeg")
var shotConn: NWConnection?
var shotBuf = Data()
var shotId = 0
var shotPending: (id: Int, t: Int, at: Date)?
var shotsSaved = 0
var shotsSkipped = 0

func toJpeg(_ png: String, _ jpg: String) {
    defer { try? FileManager.default.removeItem(atPath: png) }
    let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                 kCGImageSourceThumbnailMaxPixelSize: frameWidth,
                                 kCGImageSourceCreateThumbnailWithTransform: true]
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: png) as CFURL, nil),
          let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
          let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: jpg) as CFURL,
                                                    UTType.jpeg.identifier as CFString, 1, nil)
    else { say("frames: cannot convert \(png)"); return }
    CGImageDestinationAddImage(dst, img, [kCGImageDestinationLossyCompressionQuality: frameJpegQuality] as CFDictionary)
    if !CGImageDestinationFinalize(dst) { say("frames: cannot write \(jpg)") }
}

func shotSend(_ method: String, _ params: [String: Any]) -> Int {
    shotId += 1
    let msg: [String: Any] = ["jsonrpc": "2.0", "id": shotId, "method": method, "params": params]
    var d = try! JSONSerialization.data(withJSONObject: msg)
    d.append(0x0A)
    shotConn?.send(content: d, completion: .contentProcessed { e in if let e = e { say("frames: send error: \(e)") } })
    return shotId
}

func shoot(_ dir: String) {
    if let p = shotPending {
        if Date().timeIntervalSince(p.at) < frameReplySeconds { shotsSkipped += 1; return }
        say("frames: no reply to the shot at \(p.t) ms in \(Int(frameReplySeconds)) s, asking again")
    }
    let t = ms()
    let id = shotSend("backend.save_frame", ["path": "\(dir)/\(t).png"])
    shotPending = (id, t, Date())
}

func shotReply(_ o: [String: Any], _ dir: String) {
    guard let id = o["id"] as? Int, let p = shotPending, p.id == id else { return }
    shotPending = nil
    if let e = o["error"] as? [String: Any] { say("frames: daemon error: \(e["message"] ?? e)"); return }
    shotsSaved += 1
    jpegQ.async { toJpeg("\(dir)/\(p.t).png", "\(dir)/\(p.t).jpg") }
}

func shotReceive(_ c: NWConnection, _ dir: String) {
    c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, done, err in
        shotQ.async {
            if let data = data { shotBuf.append(data) }
            while let i = shotBuf.firstIndex(of: 0x0A) {
                let line = shotBuf.subdata(in: shotBuf.startIndex..<i)
                shotBuf.removeSubrange(shotBuf.startIndex...i)
                if let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { shotReply(o, dir) }
            }
        }
        if err != nil || done {
            say("frames: daemon connection closed, no more frames \(String(describing: err))"); return
        }
        shotReceive(c, dir)
    }
}

// The absolute folder (the daemon resolves the path, not padbridge), created if missing.
func startFrames(_ dirArg: String, _ port: UInt16) {
    let url = URL(fileURLWithPath: dirArg).standardizedFileURL
    do { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    catch { fail("cannot create \(dirArg): \(error)") }
    let dir = url.path
    let c = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
    shotConn = c
    c.stateUpdateHandler = { st in
        guard case .ready = st else {
            if case .failed(let e) = st { say("frames: daemon connection failed: \(e)") }
            return
        }
        _ = shotSend("hello", ["protocol": 1, "client": "padbridge-frames"])
        shotReceive(c, dir)
        let timer = DispatchSource.makeTimerSource(queue: shotQ)
        timer.schedule(deadline: .now(), repeating: .milliseconds(frameMs))
        timer.setEventHandler { shoot(dir) }
        timer.resume()
        shotTimer = timer
    }
    c.start(queue: shotQ)
}
var shotTimer: DispatchSourceTimer?

// Ctrl-C: say how many frames were saved, then let the conversions finish before exiting.
signal(SIGINT, SIG_IGN)
let sigint = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigint.setEventHandler {
    if framesDir != nil {
        let (n, k) = shotQ.sync { (shotsSaved, shotsSkipped) }
        jpegQ.sync {}
        say("frames: \(n) saved, \(k) ticks skipped while a shot was pending")
    }
    exit(0)
}
sigint.resume()

// --- daemon connection: one JSON object per line ---
let conn = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
let owner = "padbridge:" + NSUserName()
var nextId = 1
var leased = false
var lastInput = Date.distantPast
var batchN = 0
let q = DispatchQueue(label: "pad")

func send(_ method: String, _ params: [String: Any]) {
    let msg: [String: Any] = ["jsonrpc": "2.0", "id": nextId, "method": method, "params": params]
    nextId += 1
    var d = try! JSONSerialization.data(withJSONObject: msg)
    d.append(0x0A)
    conn.send(content: d, completion: .contentProcessed { e in if let e = e { say("send error: \(e)") } })
}

// The lease is someone else's: say whose and stop, rather than retry under them.
func refuse(_ e: [String: Any]) -> Never {
    let d = e["data"] as? [String: Any] ?? [:]
    let who = d["owner"] as? String ?? "\(e["message"] ?? "someone else")"
    let client = d["client"].map { " (\($0))" } ?? ""
    let held = (d["held_ms"] as? Int).map { ", for \($0 / 1000) s" } ?? ""
    say("refused: \(target) is driven by \(who)\(client)\(held). Stop that first, then start padbridge again.")
    exit(3)
}

var buf = Data()
func receive() {
    conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, done, err in
        q.async {
            if let data = data { buf.append(data) }
            while let i = buf.firstIndex(of: 0x0A) {
                let line = buf.subdata(in: buf.startIndex..<i)
                buf.removeSubrange(buf.startIndex...i)
                guard let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      let e = o["error"] as? [String: Any] else { continue }
                if (e["code"] as? Int) == leaseHeld { refuse(e) }
                say("daemon error: \(e["message"] ?? e)")
            }
        }
        if err != nil || done { say("daemon connection closed \(String(describing: err))"); exit(1) }
        receive()
    }
}

// --- controller state ---
struct State: Equatable { var l: [Double]; var r: [Double]; var b: [String] }
let neutral = State(l: [0, 0], r: [0, 0], b: [])
var last = neutral

func r2(_ v: Float) -> Double { (Double(max(-1, min(1, v))) * 100).rounded() / 100 }
func stick(_ s: GCControllerDirectionPad) -> [Double] {
    let x = s.xAxis.value, y = s.yAxis.value
    return (x * x + y * y).squareRoot() < deadzone ? [0, 0] : [r2(x), r2(y)]
}

func state(_ g: GCExtendedGamepad) -> State {
    // Switch names as the protocol spells them. GameController names a Pro Controller's
    // buttons by position (buttonA = right face button = Switch A).
    var b: [String] = []
    let pairs: [(String, GCControllerButtonInput?)] = [
        ("A", g.buttonA), ("B", g.buttonB), ("X", g.buttonX), ("Y", g.buttonY),
        ("L", g.leftShoulder), ("R", g.rightShoulder), ("ZL", g.leftTrigger), ("ZR", g.rightTrigger),
        ("Up", g.dpad.up), ("Down", g.dpad.down), ("Left", g.dpad.left), ("Right", g.dpad.right),
        ("Plus", g.buttonMenu), ("Minus", g.buttonOptions), ("Home", g.buttonHome),
        ("LStick", g.leftThumbstickButton), ("RStick", g.rightThumbstickButton),
    ]
    for (n, btn) in pairs where btn?.isPressed == true { b.append(n) }
    // macOS keeps HOME for itself in the background: Capture, or Minus + Plus together, send HOME.
    if g.buttons[GCInputButtonShare]?.isPressed == true { b.append("Home") }
    if b.contains("Minus") && b.contains("Plus") { b.removeAll { $0 == "Minus" || $0 == "Plus" }; b.append("Home") }
    if b.filter({ $0 == "Home" }).count > 1 { b = b.filter { $0 != "Home" } + ["Home"] }
    return State(l: stick(g.leftThumbstick), r: stick(g.rightThumbstick), b: b)
}

// Each new state replaces the running one with `cancel` + `then` (no release in between: the
// board goes straight from the old report to the new), as one long hold, renewed before it ends.
// Short chunks stuttered: each ended in a 0 ms release, and a chunk reached the board only when due.
var sentAt = Date.distantPast
var leasedAt = Date.distantPast

func hold(_ s: State) {
    batchN += 1
    send("cancel", ["then": ["batch_id": "pad\(batchN)", "commands": [[
        "press": s.b, "left_stick": s.l, "right_stick": s.r, "hold_ms": holdMsLong, "cooldown_ms": 0]]]])
    sentAt = Date()
}

func tick(_ s: State) {
    if s != last { record("\(s.l[0])\t\(s.l[1])\t\(s.r[0])\t\(s.r[1])\t\(s.b.joined(separator: ","))") }
    if s == neutral {
        if last != neutral { send("cancel", [:]) }
        if leased && Date().timeIntervalSince(lastInput) > idleReleaseSeconds {
            send("lease.release", [:]); leased = false
        }
        last = s
        return
    }
    lastInput = Date()
    if !leased || Date().timeIntervalSince(leasedAt) > renewLeaseSeconds {
        send("lease.acquire", ["owner": owner, "ttl_ms": leaseTtlMs]); leased = true; leasedAt = Date()
    }
    if s != last || Date().timeIntervalSince(sentAt) > renewHoldSeconds { hold(s) }
    last = s
}

// HOME and Capture are macOS system gestures (HOME opens the Games app): take them.
func claim(_ g: GCExtendedGamepad) {
    g.buttonHome?.preferredSystemGestureState = .disabled
    g.buttons[GCInputButtonShare]?.preferredSystemGestureState = .disabled
}

var mainPad: GCExtendedGamepad?
func use(_ c: GCController) {
    guard let g = c.extendedGamepad else { return }
    claim(g); mainPad = g; say("controller: \(c.vendorName ?? "?")")
}

say("padbridge drives \(target) on 127.0.0.1:\(port), "
    + (recordPath.map { "recording to \($0)" } ?? "not recording")
    + (framesDir.map { ", a frame every \(frameMs) ms to \($0)" } ?? "")
    + " (unix start \(Int(t0.timeIntervalSince1970 * 1000)))")
if let d = framesDir { startFrames(d, port) }
conn.stateUpdateHandler = { st in
    if case .ready = st {
        say("connected to the daemon on port \(port)")
        q.async { send("hello", ["protocol": 1, "client": "padbridge"]) }
        receive()
    } else if case .waiting(let e) = st {
        say("no daemon answers on port \(port): \(e)"); exit(1)
    } else if case .failed(let e) = st { say("daemon connection failed: \(e)"); exit(1) }
}
conn.start(queue: q)

GCController.shouldMonitorBackgroundEvents = true
NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { n in
    if let c = n.object as? GCController { use(c) }
}
NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { _ in
    mainPad = nil; say("controller disconnected")
}
GCController.controllers().forEach(use)
// Polling reads the controller on the main thread; the state goes to the send queue.
Timer.scheduledTimer(withTimeInterval: pollSeconds, repeats: true) { _ in
    guard let g = mainPad else { return }
    let s = state(g)
    q.async { tick(s) }
}
RunLoop.main.run()
