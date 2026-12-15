# padbridge

Drives one Switch console from a game controller plugged into this Mac, with real holds, and can
record every input. macOS only: it reads the controller with Apple's GameController framework.

The hub's and the watch page's Drive by Hand pads turn a gamepad's buttons into taps
(`docs/design/Hub-Manual-Control.md`). padbridge is for what they cannot do: hold a button, press
several at once, and record a route played by hand.

## Build

    cd dev/padbridge
    swiftc -O padbridge.swift -o padbridge

It needs the Xcode command line tools (`xcode-select --install`). No CI job builds it.

## Use

    ./padbridge --console console-b                       # the daemon console-b's holder runs now
    ./padbridge --console console-b --record route.tsv    # and record every input
    ./padbridge --port 47900                              # a daemon by its RPC port
    ./padbridge --console console-b --record route.tsv --frames route-frames   # and frames

- `--console ID` finds the console's daemon the way `gamepilot console status` does: from its
  claim, `$GAMEPILOT_RUNS/.consoles/<ID>/claim.json` (`$GAMEPILOT_RUNS` defaults to
  `~/.local/share/gamepilot/runs`). Start a session on the console first, e.g. the hub's Drive by
  Hand. `--port N` overrides the port it finds, or replaces the lookup.
- It prints the console and port it drives, then the controller it found.
- `--record FILE` writes the recording (below); without it nothing is written.
- `--frames DIR` saves the console's picture every 500 ms (`--frame-ms N` to change it; `--frame-width N`
  for the saved width, 640 by default, 1920 keeps the capture's) as
  `DIR/<t_ms>.jpg`, 640 px wide (below).
- Stop it with Ctrl-C: the daemon drops its connection's queue and releases every button.

It speaks the daemon's JSON-RPC protocol (`protocol/v1/README.md`) on one connection: `hello`,
then on the first input `lease.acquire` as `padbridge:<your user name>`. The controller is read
every 16 ms; on every change its whole state (both sticks past a 0.2 deadzone, the buttons held)
goes as one `cancel` whose `then` is a single 10 s hold, renewed every 5 s, so a hold is never
broken. Letting everything go sends a plain `cancel`, which releases all, and after 3 s with
nothing held it sends `lease.release` so other tools can drive.

If someone else holds the input lease (error -32004, e.g. a program run on the console), padbridge
prints who and stops: stop that first, then start it again. A person's Take Control (Drive by Hand)
on the hub or the watch page takes the lease from padbridge (protocol v1.28 `take_over`), so it
stops then too.

## HOME

macOS keeps the controller's HOME button for itself (it opens the Games app). padbridge asks for
it back, but to be sure, Capture or Minus and Plus together also send HOME.

## The recording

A TSV file, one line per controller state change. The first line is a header that also gives the
start time as unix milliseconds:

    # t_ms	left_x	left_y	right_x	right_y	buttons (unix start 1796526549309)
    1520	0.0	0.0	0.0	0.0	A
    1610	0.0	0.0	0.0	0.0
    2034	0.0	1.0	0.0	0.0
    2302	0.0	1.0	0.0	0.0	B

- `t_ms`: milliseconds since padbridge started.
- `left_x left_y right_x right_y`: each stick from -1 to 1 (up is +y), 0 inside the deadzone.
- `buttons`: the buttons held, comma-separated, as the protocol names them (`A`, `ZL`, `Plus`,
  `Home`, ...); empty when none.

## Frames

With `--frames DIR`, padbridge opens a second connection to the daemon and asks it for a frame
every `--frame-ms` (500 ms by default) with `backend.save_frame`, as `gamepilot ctl shot` does. The
daemon writes a full-size PNG into DIR; padbridge shrinks it to a 640 px wide JPEG,
`DIR/<t_ms>.jpg`, and deletes the PNG. `t_ms` is the recording's clock: the milliseconds since
padbridge started, when it asked for the frame, so `1505.jpg` sits between the TSV lines around
1505. At 640x360 a frame is about 60 KB, so a 2 minute drive is about 15 MB.

- The controller keeps its own connection: a slow shot never delays an input. While a shot is still
  pending, the next tick is skipped, so a busy daemon gives fewer frames rather than a backlog.
- Ctrl-C prints how many frames were saved and how many ticks were skipped.
- The daemon runs on this Mac, so DIR is a local path; padbridge creates it if it is missing.
- A `backend.save_frame` from a client that holds no lease, sent while no one holds it, marks a
  failure in the daemon's frame recording, if it records (`protocol/v1/README.md`). The frames
  connection never holds the lease: while padbridge drives, its shots mark nothing; while it has let
  the lease go (3 s idle), at most one shot every 5 s marks one.
