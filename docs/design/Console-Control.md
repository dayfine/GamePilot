# Console control: the same controls in the hub, the CLI and the watch page (draft, 2026-11-28)

A person without an agent should be able to start, watch, drive and stop everything GamePilot does
to a console, from whichever entry point is at hand: the hub (`gamepilot ui`), the command line, or
a run's watch page. Each entry point does the same thing and shows the same state. This covers
program runs and manual work: a console session with no program (`gamepilot console watch`), driving
by hand (`gamepilot ctl`), and keep-awake (its default and turning it on or off by hand).

It builds on `Watch-Page.md` (Stop, keep-awake, the input lease) and `Release-and-Onboarding.md`
(the hub), and answers `Control-UI.md`'s open question 1: the hub starts and stops programs, through
the same code the CLI uses. PR #389 is the first part of it (runs); this note says where it goes.

## The contract

Every row is one action. A cell is how that entry point does it; "–" means it does not apply. The
guide gets this table as its "Starting and stopping" page, and a change that breaks a row breaks the
contract.

| Action | Hub | CLI | Watch page |
|---|---|---|---|
| See who holds each console, and since when | console card | `gamepilot console status` | header |
| Start a program run | **Run** | `gamepilot run PROGRAM --console ID` (`--detach` for the background) | – |
| Stop a run | **Stop Run** | Ctrl-C in its terminal, `gamepilot stop RUN_ID` | **Stop Run** |
| Force a stuck run to end | **Stop Run** again | Ctrl-C again, `gamepilot stop RUN_ID --force` | – |
| Start a console session (a daemon, no program) | **Start Session** | `gamepilot console start --console ID` (`console watch` stays as the foreground form) | – |
| Stop a console session | **Stop Session** | Ctrl-C in its terminal, `gamepilot console stop --console ID` | **Stop Console Session** |
| Keep-awake on or off, now | toggle | `gamepilot console keepawake on\|off --console ID` | toggle |
| Keep-awake at start | console setting, overridable per launch | `consoles.json`, `--keepawake SECONDS` | – |
| Drive by hand | the pad (`Control-UI.md` step 3, later) | `gamepilot ctl --console ID ...` | the pad (later) |

Two rules make the cells agree:

1. **One record per console** says who holds it. Every entry point reads and writes it through one
   OCaml library; none keeps its own copy (the hub's list of children, `ps` matching and the
   `.watch` entries only add detail to it).
2. **Every action is addressed by console ID or run ID**, never by a port or PID. Ports and PIDs are
   shown, for a person who wants to look, but not needed.

## The console's claim

Who holds a console is its claim: a folder `$GAMEPILOT_RUNS/.consoles/<console id>/` with

- `claim.json`: the holder (`run` or `session`), its ID, the holder process's PID, the current
  daemon's PID, RPC port and watch URL, the log folder, and since when;
- `claim.lock`: locked by the holder process for as long as it holds the console, so a holder that
  died leaves a claim nobody holds (the lock frees itself), and `claim.json` is ignored;
- `keepawake`: the keep-awake setting now (below);
- `stop`, `yield`: requests to the holder (below).

The claim replaces 389's separate run registry (`.control/<run id>/`) and serial-port lock: a run
or session takes the console's claim, and nothing else opens its serial port. A run given only
`--serial` and `--capture` is matched to its console in `consoles.json`
(`Console_config.match_by_switch_flags`); hardware that is not configured is claimed under a key made
from its serial port.

A run's ID stays its handle (`gamepilot stop RUN_ID`): `gamepilot` finds the console whose claim
names it. Finished runs leave nothing in `.consoles/`: their record is the run folder, as today.

Each change of state below is a line in the hub's history and in `gamepilot console status`.

## Console states

What a console is doing is four things, each with its own small machine, rather than one machine
with every combination:

1. **Who holds it** (the claim): free, a session, or a run. OCaml, in the claim.
2. **Who holds the input lease** inside that holder's daemon: the program, a person, or nobody
   (`Watch-Page.md`, "Input lease"). The daemon.
3. **Whether the hardware answers**: the capture device and the controller board. The daemon
   reports it (source health); OCaml decides what to do.
4. **What the screen shows**: unknown, asleep, HOME, in a game. Only readers know, and only when a
   daemon is up.

Keep-awake is not a state: it presses whenever a daemon is up, the lease is free and the console
has been idle for the set time (`Watch-Page.md`, "Keep-awake"). So it runs in "session" with the
lease free, and in a run between the program's batches; it does not run when the console is free
(no daemon), which is why a session should outlive a run (borrowing, below).

### 1. Who holds the console

```mermaid
stateDiagram-v2
    [*] --> Free
    Free --> Session: console start / Start Session
    Free --> Run: run / Run
    Session --> Yielded: run on this console (borrow)
    Yielded --> Session: run ended, hands back
    Session --> Free: console stop / Stop Session / holder died
    Run --> Stopping: Stop (any entry point) / program ends
    Stopping --> Forced: still running 10 s later / second Stop
    Stopping --> Free: exited (no session to hand back to)
    Stopping --> Session: exited, hands back to a yielded session
    Forced --> Free: killed
    Run --> Free: holder died (the lock frees itself)
```

`Run` covers starting (claim taken, first daemon starting) and running (a checkpoint's daemon up);
between checkpoints the run holds the claim with no daemon for a moment. "Yielded" is the session's
side of a borrow: the run holds the console, the session waits to get it back.

### 2. Who holds the input lease (while a daemon is up)

```mermaid
stateDiagram-v2
    [*] --> Nobody
    Nobody --> Program: the program's first input
    Program --> Nobody: lease.release / disconnect / no input for ttl_ms
    Nobody --> Person: ctl / the pad: first input
    Person --> Nobody: lease.release / disconnect / no input for ttl_ms
    Nobody --> Nobody: idle for the set time: keep-awake press
```

The lease (`daemon/src/input_lease.h`) is taken with the first input and renewed by every input and
queued batch; anyone else's input is refused, naming the holder. So a person's `ctl` in a session is
"manual control", and in a run it is refused until the program lets go (it does not pause the
program). Taking over a running program is a stop, then a session. Stop releases every button
whoever holds the lease.

### 3. Whether the hardware answers

```mermaid
stateDiagram-v2
    [*] --> Unknown
    Unknown --> Up: frames arrive, board handshake done
    Up --> Lost: no frames, or the board stops answering
    Lost --> Up: back within the grace time
    Lost --> Failed: not back: the holder stops (a run fails, a session reports it)
```

New: today a lost capture device or board is not reconnected, and a view-only source is only
reported stale (`daemon/src/view_backend.h`). The grace time and reconnecting are to add. Lost is
shown on the hub, the watch page and `console status` at once; a run's program sees it as
its next wait failing, as today.

### 4. What the screen shows

Read, not tracked: a daemon's readers say unknown, asleep (black, no signal change), HOME or in a
game. A run checks its start state as its first event does now (`Programs-As-Goals.md`), so starting
a run on a console that fell asleep while free fails at its precondition rather than pressing into
the dark. Waking the console as a run's first step is a later choice (open questions).

## Keep-awake

Keep-awake belongs to the console, not to one daemon (a run starts a daemon per checkpoint).

- **Default per console**: `keepawake` in `consoles.json` (seconds, 0 = off; the Switch's default
  stays 180, mGBA's 0) and the key (`B` today). A console whose game misreads the key (B backs out of
  PLZA's new-game menus) sets 0 or another key there.
- **Per launch**: `--keepawake SECONDS` on `run` or `console start`, and the same field in the hub's
  launch form, override the default for that holder.
- **Now**: the claim's `keepawake` file holds the setting in force. The hub, the CLI and the watch
  page (through the hub) all change it by writing the file through the library. The holder pushes
  it to its daemon over RPC when it starts the daemon and whenever the file changes (below, "What
  the daemon serves"). So it works with no watch page (`--no-watch`), across checkpoint daemons, and
  from any entry point; the watch page's toggle shows the claim's state.
- When a run ends and a session takes the console back, the session's setting applies again.

## Stopping

- **Stop** is cooperative, as in 389: the stop request is the claim's `stop` file (or Ctrl-C in the
  holder's terminal, which writes it); the holder releases every button, shuts its daemon down
  (the RPC method below), and exits. A run's result is "stopped", exit code 130.
- **Force** follows if the holder has not exited 10 s after the request, or at once on a second
  Stop, a second Ctrl-C or `--force`: SIGTERM to the holder, then SIGKILL 5 s later, then the same to
  its daemon. The claim's lock frees itself when the holder dies. This is what 389 lacks: today a
  wedged runner stays "stopping" and keeps the console.
- Stop is the same call from every entry point; the hub shows "stopping" until the claim is free.

## Manual work

- **Console session**: `gamepilot console start --console ID` runs `console watch` in the
  background (as `run --detach` does) and returns its session ID; `console stop` and the hub's
  **Stop Session** end it. The session's daemon serves its watch page, keeps the console awake as
  set, and takes `ctl` commands.
- **Driving by hand**: `gamepilot ctl --console ID ...` finds the daemon in the claim, whoever holds
  it: a session's, or a run's (then the input lease decides, as today: `ctl` is refused while the
  program holds the lease). The pad in the hub and on
  the watch page comes later (`Control-UI.md` step 3) on the same lease.

## A run on a console that has a session

Starting a run on a console a session holds borrows the console instead of failing:

1. The run writes the claim's `yield` request and waits (up to 10 s).
2. The session stops its daemon, marks the claim "session, yielded", and waits, holding no daemon.
3. The run takes the claim and runs. Its own daemons keep the console awake meanwhile.
4. When the run ends, it hands the claim back; the session starts its daemon again with its own
   keep-awake setting.

So a console that had a session is never left without one, and the console never goes unattended
between manual work and a run. A console with no session goes back to free when a run ends, as
today. Stopping a yielded session ends it after the run hands back (or at once if asked to force).

## The watch page

A live Switch run serves its watch page by default, as in 389 (and `--no-watch` stays, since no
control needs the page any more). The page shows the claim from the hub: holder, keep-awake, and the
buttons that apply (**Stop Run** for a run, **Stop Console Session** for a session). Its controls
need the page's token, as Stop does now: localhost only unless `--listen`.

## What the daemon serves, and what OCaml does

The daemon is glue (`Layered-Automation-Stack.md`): I/O and probes, no state machines. The watch
page today puts more than that in it: besides the live page, the daemon runs a hub of its own
(`watch_hub.cpp`, `watch_registry.cpp`, `watch_series.cpp`: the list of runs, history, series and
past-run pages, read from files), next to the OCaml hub (`gamepilot ui`), which has its own run
history (`src/hub/lib/run_history*.ml`). 389 adds lifecycle to it as well (`--run-stop-file`,
`--run-keepawake-file`, `--watch-session`).

The line: **the daemon serves what only it has at frame rate, and the one action that must work when
OCaml is stuck; OCaml owns everything that is a file, a run, a console or a decision.**

| Stays in the daemon | Moves to OCaml |
|---|---|
| The live frame (`/frame`, `/stream`): it owns the capture device, which cannot be opened twice, and decodes every frame | The hub: consoles, runs, history, series, past-run pages (files on disk) |
| Probe boxes and results per frame, source health | Who holds a console (the claim), stop run, stop session, force |
| Release all buttons (`/stop`'s safety half): works with the program or runner wedged | The keep-awake setting and where it comes from |
| The input lease, keep-awake presses (input timing) | The page's lifecycle controls (Stop Run, Keep Awake, Stop Session), which call the hub |

So the daemon never reads the claim. Its holder (the run or session runner, in OCaml) tells it over
RPC, two small methods added to `protocol/`: set keep-awake (on or off, seconds, key) and shut down.
Replay skips both, as it skips keep-awake presses. The daemon knows the setting in force, never why;
389's three flags go, the polled keep-awake file becomes a push, and the shutdown file stays only as
the way to stop a daemon no client is connected to.

The live view stays on the daemon's own port, with the page served from there: an OCaml proxy in the
middle of a 5 frames/s JPEG stream adds a hop for nothing. The page's static files may move to the
OCaml side later; nothing depends on it.

## The hub

The hub (`gamepilot ui`) is the entry point a person uses: it should always be running, and the
CLI's help and the guide send people there first. It is never in the path, though:

- **The claim is the truth, not the hub.** The CLI reads and writes the claim directly, so
  `gamepilot run`, `stop`, `console ...` and `ctl` work with no hub (over SSH, from a script, from
  an agent, while the hub restarts).
- **Runs and sessions are not the hub's children.** The hub starts them detached (`run --detach`,
  `console start`), so restarting or upgrading the hub leaves them running; on start it rebuilds
  what it shows from the claims and the run folders.
- **Always running**: `gamepilot run` and `console start` start the hub when none answers on its
  port (start-once, as the C++ hub does now), and `gamepilot setup` can install it as a login item
  (launchd on macOS, a Startup shortcut on Windows, a systemd user unit on Linux).
- **One hub**: the C++ hub's job (listing runs, history, series, past-run pages) moves into the
  OCaml hub, and the two run histories become one. The run list links to each daemon's live page.
- The watch page's lifecycle controls call the hub; with no hub answering, the page still has the
  daemon's Stop (release all buttons and tell the program), and the CLI does the rest.

## Order of PRs

1. 389, trimmed to runs: run IDs, `gamepilot stop`, `--detach`, watch on by default, the cooperative
   stop, and force after the timeout; without its daemon flags for the run's stop and keep-awake
   files and the session (step 4 replaces them). Its `File_io` refactor in `src/base/repo_io` goes
   first, alone.
2. The console claim: the library, `gamepilot console status`, and runs taking the claim (replacing
   389's registry and serial lock); the hub reads it.
3. Sessions: `console start` / `stop`, the hub's **Start Session** / **Stop Session**.
4. The daemon's two RPC methods (set keep-awake, shut down); keep-awake's `consoles.json` default and
   the claim's setting, pushed by the holder; the toggles and `console keepawake --console ID`.
5. `ctl --console ID`, then a run borrowing a session's console.
6. One hub: the C++ hub's listing, history, series and past-run pages move to the OCaml hub; `run`
   and `console start` start it if needed; `gamepilot setup` installs it as a login item.
7. The browser test (389's Playwright harness) checks the contract table row by row.

Each PR updates the contract table in the guide for the rows it completes.

## Open questions

1. **Borrow or refuse?** A run on a session's console borrows it (above). The alternative is to
   refuse with "session S holds console A; stop it first". Borrowing keeps the console attended;
   refusing is simpler.
2. **Timeouts**: 10 s from Stop to force, 5 s from SIGTERM to SIGKILL.
3. **The browser test in CI**: it needs Node, Playwright's Chromium and FFmpeg. In CI on one
   platform, or a manual check before a release?
4. **The hub as a login item**: installed by `gamepilot setup` by default, or only when asked?
5. **Waking a console**: a run that finds the console asleep fails at its start state. Should it
   wake it (HOME, then the game) itself, as a step every Switch program shares?
6. **Windows**: the claim's lock (`lockf`) and the signals behave differently there; force on
   Windows is TerminateProcess only. Checked by the Windows CI build and one manual pass.
