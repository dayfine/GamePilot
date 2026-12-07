# Hub manual control: driving a console from the hub's keyboard (draft, 2026-11-29)

The hub (`gamepilot ui`) gets a panel for driving a console by hand: the console's live picture, a
keymap, and each key pressed on the keyboard sent to the console as one button tap, with the key
lit when it goes down and a line in a log once the daemon has pressed it. It is the hub's cell of
the contract's "Drive by hand" row (`Console-Control.md`, "The contract"; `Control-UI.md`, "Take
over") and is built on the console's claim and sessions (`Console-Control.md`, "Sessions and manual
work", order of PRs step 4), not on anything of its own.

## On the console's card (2026-12-05)

Take Control now sits on each console's card, beside **View**; the Drive by Hand panel shows only
the console being driven. Take Control is greyed out on a console a run holds, or one an app
outside GamePilot has (below).

Both open the console's watch page in the right state (2026-12-06): **View** on a console with a
daemon (a session's or a run's) opens its watch page, watching; **Take Control** takes the console
as below and opens its watch page in a new tab once the daemon is up, with `?drive=1` so the page
drives (and `?ui=` when the hub is not on 47902). The watch page finds its console from the hub
with or without the run's token, so its Drive by Hand pad and the gamepad work there.

- **View** shows a console's live picture with nothing sent to it, no claim and no serial port
  opened (`src/hub/lib/console_view.mli`). The picture is, in order: the watch page of a GamePilot
  daemon already on the console (opened in its own tab); the window of the outside app driving it, read by a view-only
  daemon (`gamepilot_daemon --backend view --window-pid`), so the capture card that app uses is
  never opened a second time; or, on a free Switch, its capture card through a daemon with no
  controller board, recording or keep-awake. A held console whose daemon is not up yet is refused,
  so the run's capture card is not opened twice. A view daemon the hub starts lives while the page
  renews it (30 s lease) and is stopped before Take Control or a launch on that console.
- **Occupied outside GamePilot**: an app that is not GamePilot's with the console's serial port
  open (the Pokémon Automation app, `SerialPrograms`) makes the console read `occupied`, on the
  card and in `gamepilot console status`, and refuses launches and Take Control there. The hub
  finds it with `lsof -F pcn` on the configured serial ports, which reads the kernel's open-file
  table and opens no port (`src/hub/lib/console_occupant.mli`). A capture card cannot be seen this
  way: macOS serves cameras through CoreMediaIO, not a device file.

## How the hub reaches the daemon

The hub never opens a console's hardware: it drives the daemon of a session, found in the
console's claim (`claim.json`: the daemon's RPC port on 127.0.0.1, its watch port).

- **A session already holds the console** (an idle daemon parked on it, started by
  `gamepilot console watch --console ID`, or later the hub's restorer): the hub drives that daemon
  and leaves the session running when the person leaves.
- **The console is Free**: the hub starts a session for the person, detached, as Launch starts a
  run: `gamepilot console watch --console ID --foreground` (with the hub's `--listen` and runs
  folder; `--foreground` since `Console-Watch-Session.md` phase 1, so the hub follows the session's
  own PID), with
  `GAMEPILOT_RUN_ID=hub-manual-<console>-<time>` so its claim names it as the hub's manual session.
  The session takes any free RPC port (`--port 0`; the claim names it). The hub waits for the claim
  to name a daemon (the page shows "starting"), then drives it. A session that ends before its
  daemon is up is started once more; if that one ends too, the console reads `failed` with the
  daemon's last line, on the hub's panel and the watch page. When the person leaves, the session is
  kept while its watch page is open (below), then stopped (`gamepilot stop --console ID`).
- **A process already has the board open while the claim reads Free** (a daemon whose claim is in
  another runs folder): refused, naming the process, so no second daemon is started on a busy
  serial port. `--runs-dir` sets `$GAMEPILOT_RUNS` for every `gamepilot` command, so a session
  started with the hub's runs folder holds its claim where the hub reads it.
- **A run holds the console**: refused, naming the run. Taking over a running program is a Stop
  (`Console-Control.md`, "Who holds the input lease"); the person stops the run first.
- **Off, or reserved for someone else**: refused with the note (`Console_access.admit`, as the hub's
  OS user). The session the hub starts goes through the same check.

Today's keep-awake daemons started by hand with `gamepilot_daemon` hold no claim: the console reads
Free, the hub's session cannot open the hardware, and the hub shows that session's error. Such a
daemon is unsupported (`Console-Control.md`, decision 18); `gamepilot console watch` replaces it.

## The manual session's claim

While a person drives, the console is held, so the Launch button and agents' `gamepilot run`
refuse it as they refuse any holder:

- The hub's own session holds the claim (kind `session`, ID `hub-manual-...`, owner the hub's OS
  user). Launch answers 409 "console B is held by session hub-manual-B-... (difan)"; a run prints
  the same and exits 1.
- A session the hub did not start already holds the claim. When step 4's borrowing lands, the
  session refuses to yield while a person holds its daemon's input lease or the hub drives it.
- **Idle timeout**: a console with no tap for 5 minutes is left, as if the person had left.
  The daemon's input lease also lapses (its `ttl_ms`), so keep-awake can press again.
- **Leaving**: the panel's Leave button, the watch page's Leave Control, closing the panel or the
  tab (a `keepalive` request), or the console's Stop. Leaving gives the lease back. The hub's own
  session then reads `watching` and stays up while a watch page of it is open: the page posts
  `manual/watch` at each 5 s poll, and the hub stops the session once 30 s pass without one. While
  it stays, the console is still held, so a launch there waits until the page closes or is
  refused with the session named. Take Control again drives it.
- **The hub restarts** (it updates itself from main): a hub session keeps running, as runs do; the
  new hub finds it by its claim's ID and times it out from its own start.

## Input route and wire messages

The browser posts to the hub; the hub speaks JSON-RPC to the daemon.

| Hub route | Does |
|---|---|
| `GET /api/manual` | whether control is on and from where, and each console's manual state (`starting`, `driving`, `watching`, `leaving`, `failed`, with the session's ID and watch port, the last tap's time and why it failed) |
| `POST /api/consoles/<id>/manual/start` | takes the console as above; `starting` or `driving` |
| `POST /api/consoles/<id>/manual/press` | `{"button": "A"}`: one tap; answers when the daemon has pressed it |
| `POST /api/consoles/<id>/manual/stick` | `{"stick": "left", "x": 0, "y": 1, "hold_ms": 100}`: one stick tilt (x, y in -1..1, +x right, +y up; `hold_ms` 20..1000); answers when the daemon has held it |
| `POST /api/consoles/<id>/manual/stop` | leaves; the hub's session is kept while watched |
| `POST /api/consoles/<id>/manual/watch` | the console's watch page is open: keeps the hub's left session up |

A person driving a daemon gets one connection to it, opened at the first tap and kept until they
leave (2026-12-06; `src/hub/lib/daemon_tap.mli`): `hello`, then `lease.acquire` (owner
`hub-manual:<OS user>`, `ttl_ms` the 5 minute idle time, `take_over: true`, protocol v1.28), then
per tap a `submit` with one press `{"press": [button], "hold_ms": 100, "cooldown_ms": 50}` answered
at its `batch_done`. `take_over` takes the lease from a tool that holds it (padbridge, a
`gamepilot ctl` tap): its queued input is dropped and its buttons released, and its next input is
refused naming the person. Holding the lease keeps keep-awake from pressing while the person drives
(the daemon's rule), and keeps every other tool's input off the console. Leaving (Leave, the idle
time, the session ending) closes the connection, which ends the lease and hands the console back:
keep-awake and the tools work again. A lease that lapsed anyway (no tap for its ttl) and was taken
by another client is taken back once at the next tap. Before this, each tap was a connection of
its own, so a tool holding the lease refused every tap (-32004), keep-awake could press between
taps, and each close made the daemon cancel on the board; a cancel the board did not ack (a noisy
serial line) ended the daemon. The daemon now logs such a board error and serves on. A stick tilt is the same with `{"press": [], "left_stick": [x, y], "hold_ms": N,
"cooldown_ms": 0}` (or `right_stick`), so back-to-back tilts walk without a stop. The reply
carries the batch's `seq` and `t_ms`; a tap or a tilt restarts the idle time. A lease held by someone else (-32004)
or a button the backend lacks (-32602, `Home` on mGBA) comes back as the refusal's text.

What the protocol supports (`protocol/v1/README.md`): a tap with a duration (`hold_ms`,
`cooldown_ms`), several buttons and both sticks in one press, `cancel` to drop queued presses and
release every button. It has no hold start and stop: a hold is a press with its `hold_ms`, and
ending one early is `cancel`, which releases everything. So the hub sends taps, and a held stick
as a stream of short tilts (below).

## Keymap

One key, one button; a keydown taps it once for 100 ms whatever the key's own length, and the
key's auto-repeat is ignored.

| Key | Button | Key | Button |
|---|---|---|---|
| Arrow keys | `Up` `Down` `Left` `Right` | `Q` / `W` | `L` / `R` |
| `X` | `A` | `1` / `2` | `ZL` / `ZR` (the Switch) |
| `Z` | `B` | `Enter` | `Start` (Plus on the Switch) |
| `S` | `X` (the Switch) | `Backspace` | `Select` (Minus on the Switch) |
| `A` | `Y` (the Switch) | `H` | `Home` (the Switch) |
| `I` `J` `K` `L` | left stick (walking) | `R` `D` `F` `G` | right stick (the camera) |

`X` for A and `Z` for B is mGBA's own layout. W A S D and the arrows already tap buttons, so the
sticks sit on I J K L and R D F G (up, left, down, right). The keys reach the console only while the panel is
open and the page has focus, never while typing in a field or with Ctrl, Alt or Cmd down, and the
panel's keys keep the page from scrolling. The panel shows the keymap as key caps over the live
picture (the daemon's `/stream?w=640` on its watch port, which needs no token).

## Sticks and a gamepad (2026-12-05)

A stick key held, or a gamepad's stick tilted, streams tilts: the page sends one 100 ms tilt, and
the next as soon as the previous one answers, until the key is let go or the stick returns to the
centre (or the page loses focus). The keys give 8
directions at full tilt, diagonals scaled to length 1. With both sticks tilted, the requests take
turns. The log gets one line per stream: the number of tilts and the last `seq`. Each tilt is a
batch in the daemon's wire log with its `left_stick` or `right_stick` and `hold_ms`, which is what
a plan's walk legs are made from. The watch page's Drive by Hand pad
(`daemon/watch/page/watch_manual.js`) has the same stick keys and streaming.

A gamepad (the browser's Gamepad API, polled every 50 ms) works too, on the hub's panel and the
watch page, and the panel shows the pad on a line of its own; a browser shows a pad only after one
of its buttons is pressed while the page has focus, so until then the panel says to press one. Its
sticks stream with their real tilt past a 0.2 deadzone (the API's +y is down, so y is flipped). Its
buttons tap, by the standard mapping's places: 0..3 (bottom, right, left, top) are B, A, Y, X, the
labels on a Switch Pro Controller; 4..7 L, R, ZL, ZR; 8 and 9 Minus and Plus; 10 and 11 the stick
clicks; 12..15 the D-pad; 16 Home. An Xbox pad's bottom button is therefore B. The indices have
not been checked yet on a Pro Controller in each browser.

Every open page sees the same pad, so a page reads it only while it is driving and has focus
(`document.hasFocus()`): with two consoles driven in two tabs or windows, a press reaches only the
console of the one in front. The line names it, "Gamepad: <id> → <console>", or says the pad
drives that console while the page has focus. A button already down when the page gains focus does
not tap, and a stick tilted when it loses focus stops streaming. Keys keep their own rule (focus
and no field being typed in).

## The press confirmation

- **Keydown**: its key cap lights at once, before any reply.
- **The daemon pressed it**: the cap flashes green and a line goes on top of the log: the button,
  the batch's `seq`, and the round trip in ms.
- **Refused**: the cap flashes red and the log line says why (lease held by whom, not on this
  backend, no daemon).

Taps go out one at a time in the order pressed: the page queues them and sends the next when the
previous one is answered, so the log is the console's order.

## Latency

A tap's round trip is the hub request (LAN, a few ms), the `submit` on the session's open
connection (under a ms on 127.0.0.1), and the press itself: 100 ms held and 50 ms released before `batch_done`. So a
confirmation comes about 160 to 250 ms after the key, and the press starts on the console within
about 20 ms of reaching the daemon. The picture lags by the capture and the MJPEG stream (about
100 ms, `Control-UI.md`). That is fine for menus and walking a tile at a time. The hub serves one
request at a time, so a tap holds other requests for its 150 ms. If that is too slow, the hub can
answer at `submit` rather than `batch_done`.

## Security

The hub listens on 0.0.0.0 with no login, and a tap moves a real console, so:

- **Off by default**: `gamepilot ui --manual-control local|lan` turns it on. Without it, the panel
  is hidden and the routes answer 403 "manual control is off". The production hub's login item does
  not pass it, so merging this changes nothing on the shared consoles until someone turns it on.
- **Localhost only** with `local`: the manual POSTs are refused (403) unless the request comes
  from 127.0.0.1 or ::1. `lan` accepts any peer, for driving from another machine at home.
- **No cross-site posts**: the manual POSTs need the header `X-GamePilot-Control: 1`. A page on
  another site cannot send it without a CORS preflight, which the hub never answers.
- The hub never shows a watch token: the stream needs none, and the hub drives the daemon over RPC.
- Every tap is in the daemon's wire log with its owner (`hub-manual:<OS user>`), and the session's
  claim history has who took and left the console.

## Not in the MVP

- Holds: a button down for as long as the key is down, which needs a hold start and stop in the
  protocol (or a long press ended by `cancel`, which releases everything).
- Chords and several button keys at once; a stick and a button in one press.
- Mobile and touch, and the watch page's pad.
- The hub starting a session on a console a bare daemon already uses.

## Order of PRs

1. This roadmap.
2. The hub's input route and manual session: `--manual-control`, the four routes, the peer and
   header checks, the session the hub starts and stops, the idle timeout, and each tap through
   the daemon's lease; OCaml tests with a fake tap and a fake session.
3. The panel: a Drive by Hand section (Take Control on the console's card since 2026-12-05, Leave),
   the live picture, the keymap over it, the keydown highlight, and the log of taps the daemon confirmed.
4. A browser-level check in `src/hub/test/test_hub_ui.mjs`: the real hub with
   `--manual-control local`, a fake daemon speaking JSON-RPC and a session claim naming it; a
   keydown in the page reaches the fake daemon as a `submit` and comes back as a log line. Never a
   real console.
5. Sticks and a gamepad (done, above).
6. Later, each its own PR: holds, the watch page's pad. One connection per session is done
   (2026-12-06, with the lease's `take_over`).
