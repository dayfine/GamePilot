# Console control: the same controls in the hub, the CLI and the watch page (draft, 2026-11-28)

A person without an agent should be able to start, watch, drive and stop everything GamePilot does
to a console, from whichever entry point is at hand: the hub (`gamepilot ui`), the command line, or
a run's watch page. Each entry point does the same thing and shows the same state. This covers
program runs and manual work: a console session with no program, driving by hand (`gamepilot ctl`),
and keep-awake (its default and turning it on or off by hand).

It builds on `Watch-Page.md` (Stop, keep-awake, the input lease) and `Release-and-Onboarding.md`
(the hub), and answers `Control-UI.md`'s open question 1: the hub starts and stops programs, through
the same code the CLI uses. PR #389 tried the run half of this with its own run registry; it was
closed for the series at the end of this note, which reuses its parts.

## Decisions

Settled with the user on 2026-11-28, in the order they depend on each other:

1. **A console idles in a session.** When no program runs, every configured, connected console has
   a console session: a daemon keeping it awake, with its watch page. Free (no daemon) is only a
   moment between holders.
2. **A run borrows the session's console.** The session's daemon steps aside, the run starts one
   daemon per checkpoint as today (wire logs and replay unchanged), and the session comes back after.
3. **The hub and runs keep sessions there.** The hub starts a session on any console that is Free;
   a run that ends with no session to hand back to leaves one behind, so this holds with no hub.
4. **Off is how a person takes a console out.** Turning a console off is saved in its claim (who,
   when, a note); nothing starts on an Off console until it is turned on again.
5. **Lost hardware is not reconnected.** The holder's daemon fails, the console shows Unavailable,
   and the hub retries a session with backoff.
6. **Keep-awake defaults come from the game**, declared in the program registry, for the game last
   run on the console; `consoles.json` can override; the live toggle overrides both until the next
   run.
7. **The hub is always running**: `gamepilot setup` installs it as a login item by default, and
   `run` / `console on` start it when none answers. It is never required: the claim is the truth.
8. **Stop forces after 10 s**, or at once on a second Stop; every Stop releases the buttons at once.
9. **Runs wake the console** with a step every Switch program shares.
10. **The browser test runs in CI**, on Ubuntu, for PRs that touch the control code.
11. **Windows gets the core from the claim's first PR**; the login item and browser test come later.

## The contract

Every row is one action. A cell is how that entry point does it; "–" means it does not apply. The
guide gets this table as its "Starting and stopping" page, and a change that breaks a row breaks the
contract.

| Action | Hub | CLI | Watch page |
|---|---|---|---|
| See who holds each console, and since when | console card | `gamepilot console status` | header |
| Start a program run | **Run** | `gamepilot run PROGRAM --console ID` (`--detach` for the background) | – |
| Stop a run | **Stop Run** | Ctrl-C in its terminal, `gamepilot stop RUN_ID` | **Stop Run** |
| Force a stuck run to end | **Stop Run** again | Ctrl-C again, `gamepilot stop RUN_ID --force` | **Stop Run** again |
| Take a console out (Off, with a note) | **Turn Off** | `gamepilot console off --console ID [--note TEXT]` | **Turn Off** |
| Put it back (a session starts) | **Turn On** | `gamepilot console on --console ID` | – |
| Keep-awake on or off, now | toggle | `gamepilot console keepawake on\|off --console ID` | toggle |
| Keep-awake defaults | shown on the console card | the game's default, `keepawake` in `consoles.json`, `--keepawake SECONDS` per launch | – |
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
  daemon's PID, RPC port, watch URL and watch token, the log folder, and since when;
- `claim.lock`: locked by the holder process for as long as it holds the console, so a holder that
  died leaves a claim nobody holds (the lock frees itself), and `claim.json` is ignored;
- `off.json`, when the console is Off: who turned it off, when, and the note;
- `console.json`: what outlives holders: the game last run on it, and the keep-awake setting in
  force (below);
- `stop`, `yield`: requests to the holder (below).

A run or session takes the console's claim, and nothing else opens its serial port. A run given
only `--serial` and `--capture` is matched to its console in `consoles.json`
(`Console_config.match_by_switch_flags`); hardware that is not configured is claimed under a key
made from its serial port.

A run's ID stays its handle (`gamepilot stop RUN_ID`): `gamepilot` finds the console whose claim
names it. Finished runs leave nothing in `.consoles/`: their record is the run folder, as today.

Each change of state below is a line in the hub's history and in `gamepilot console status`.

## Console states

What a console is doing is four things, each with its own small machine, rather than one machine
with every combination:

1. **Who holds it** (the claim): a session, a run, nobody for a moment, or nobody on purpose (Off)
   or by failure (Unavailable). OCaml, in the claim.
2. **Who holds the input lease** inside that holder's daemon: the program, a person, or nobody
   (`Watch-Page.md`, "Input lease"). The daemon.
3. **Whether the hardware answers**: the capture device and the controller board. The daemon
   reports it (source health); OCaml decides what to do.
4. **What the screen shows**: unknown, asleep, HOME, in a game. Only readers know, and only when a
   daemon is up.

Keep-awake is not a state: it presses whenever a daemon is up, the lease is free and the console
has been idle for the set time (`Watch-Page.md`, "Keep-awake"). So it runs in a session with the
lease free, and in a run between the program's batches; it cannot run with no daemon, which is why a
console idles in a session.

### 1. Who holds the console

```mermaid
stateDiagram-v2
    [*] --> Free
    Free --> Session: hub or a run starts one / Turn On
    Free --> Run: run / Run
    Session --> Yielded: run on this console (borrow)
    Yielded --> Session: run ended, hands back
    Run --> Stopping: Stop (any entry point) / program ends
    Stopping --> Forced: still running 10 s later / second Stop
    Stopping --> Session: exited, hands back or leaves a session
    Forced --> Session: killed, a session is started
    Session --> Off: Turn Off
    Yielded --> Off: Turn Off (after the run hands back)
    Off --> Session: Turn On
    Session --> Unavailable: daemon fails (hardware lost)
    Run --> Unavailable: hardware lost and the run gives up
    Unavailable --> Session: hub retry succeeds / Turn On
    Unavailable --> Off: Turn Off
    Session --> Free: holder died (the lock frees itself)
    Run --> Free: holder died
```

`Run` covers starting (claim taken, first daemon starting) and running (a checkpoint's daemon up);
between checkpoints the run holds the claim with no daemon for a moment. "Yielded" is the session's
side of a borrow: the run holds the console, the session waits to get it back. Free lasts until the
hub (within seconds) or the next run puts a session there; Off and Unavailable are the only states
a console stays in with no daemon.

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
manual control, and in a run it is refused until the program lets go (it does not pause the
program). Taking over a running program is a stop; the session that follows takes `ctl`. Stop
releases every button whoever holds the lease.

### 3. Whether the hardware answers

```mermaid
stateDiagram-v2
    [*] --> Unknown
    Unknown --> Up: frames arrive, board handshake done
    Up --> Lost: no frames, or the board stops answering
    Lost --> Unknown: holder gone; the hub's next retry starts a daemon
```

The daemon does not reconnect a lost capture device or board (a view-only source is only reported
stale, `daemon/src/view_backend.h`). A run's program sees the loss as its next wait failing, and the
checkpoint runner's retry or the run's failure follows, as today. A session's daemon exits. Either
way the console becomes Unavailable with the reason, on the hub, the watch page and
`console status`, and the hub retries a session after 30 s, doubling to every 10 minutes, until one
starts or a person turns the console off.

### 4. What the screen shows

Read, not tracked: a daemon's readers say unknown, asleep (black, no signal change), HOME or in a
game. Every Switch program starts with a shared wake step before its first checkpoint: if the screen
reads asleep or HOME, it wakes the console and resumes the program's game (the park/resume steps,
`Console_park_command`), then the first checkpoint checks its start state as now
(`Programs-As-Goals.md`). If another game is open, the run fails and names it rather than closing it.

## Keep-awake

Keep-awake belongs to the console, not to one daemon (a run starts a daemon per checkpoint).

- **The game's default**: each game in the program registry declares a safe keep-awake (seconds and
  key, or off). FireRed keeps B every 180 s; PLZA declares off or a key that changes nothing on its
  screens (B backs out of its new-game menus). A session uses the default of the game last run on
  the console (`console.json`); with no game yet, the Switch default (B, 180 s).
- **The console's override**: `keepawake` in `consoles.json` (seconds, 0 = off, and the key)
  replaces the game's default for that console.
- **Per launch**: `--keepawake SECONDS` on `run`, and the same field in the hub's launch form,
  apply to that run only.
- **Now**: the toggle (hub, watch page, `console keepawake`) writes the setting in force in
  `console.json`; it holds until the next run starts, which applies its own default again. The
  holder pushes the setting to its daemon over RPC when it starts the daemon and whenever it changes
  (below). So it works with no watch page (`--no-watch`), across checkpoint daemons, and from any
  entry point.

## Stopping

- **Stop** is cooperative: the stop request is the claim's `stop` file (or Ctrl-C in the holder's
  terminal, which writes it). Every Stop, from any entry point, also calls the daemon's Stop with the
  token in `claim.json`, so the buttons are released at once even if the holder is wedged. The
  holder then shuts its daemon down (the RPC method below) and exits. A run's result is "stopped",
  exit code 130, and a session takes the console back.
- **Force** follows if the holder has not exited 10 s after the request, or at once on a second
  Stop, a second Ctrl-C or `--force`: SIGTERM to the holder, SIGKILL 5 s later, then the same to its
  daemon. The claim's lock frees itself when the holder dies; the run is recorded as stopped
  (forced). On Windows force is a hard kill from the start.
- The hub shows "stopping" until the claim changes hands.

## Sessions and manual work

- **Sessions start themselves.** The hub checks every few seconds and starts a detached session
  (`gamepilot console watch` in the background) on any configured console that is Free; a run that
  ends with no yielded session starts one before it exits. `console on` and **Turn On** start one
  at once (and clear Off).
- **Off** (`console off`, **Turn Off** on the hub and the watch page) stops the session and writes
  `off.json` with who, when and the note. The hub and runs start nothing on an Off console, and a run
  there is refused: "console B is off (by …, at …): <note>". It survives reboots.
- **Driving by hand**: `gamepilot ctl --console ID ...` finds the daemon in the claim, whoever holds
  it: the session's, or a run's (then the input lease decides: `ctl` is refused while the program
  holds it). The pad in the hub and on the watch page comes later (`Control-UI.md` step 3) on the
  same lease.

## A run on a console that has a session

1. The run writes the claim's `yield` request and waits (up to 10 s).
2. The session stops its daemon, marks the claim "yielded", and waits, holding no daemon.
3. The run takes the claim and runs. Its own daemons keep the console awake meanwhile.
4. When the run ends (passed, failed, stopped or forced), the claim goes back to the session, which
   starts its daemon again with the keep-awake setting in force.

If the session process died while yielded, the run starts a new session as it ends (decision 3).

## The watch page

A live Switch run serves its watch page by default (`--no-watch` stays, since no control needs the
page any more); so does a session. The page shows the claim from the hub: holder, keep-awake, and the
buttons that apply (**Stop Run** for a run, **Turn Off** for a session). Its controls need the page's
token, as Stop does now: localhost only unless `--listen`.

## What the daemon serves, and what OCaml does

The daemon is glue (`Layered-Automation-Stack.md`): I/O and probes, no state machines. The watch
page today puts more than that in it: besides the live page, the daemon runs a hub of its own
(`watch_hub.cpp`, `watch_registry.cpp`, `watch_series.cpp`: the list of runs, history, series and
past-run pages, read from files), next to the OCaml hub (`gamepilot ui`), which has its own run
history (`src/hub/lib/run_history*.ml`).

The line: **the daemon serves what only it has at frame rate, and the one action that must work when
OCaml is stuck; OCaml owns everything that is a file, a run, a console or a decision.**

| Stays in the daemon | Moves to OCaml |
|---|---|
| The live frame (`/frame`, `/stream`): it owns the capture device, which cannot be opened twice, and decodes every frame | The hub: consoles, runs, history, series, past-run pages (files on disk) |
| Probe boxes and results per frame, source health | Who holds a console (the claim), Off, stop, force, restoring sessions |
| Release all buttons (`/stop`'s safety half): works with the program or runner wedged | The keep-awake setting and where it comes from |
| The input lease, keep-awake presses (input timing) | The page's lifecycle controls (Stop Run, Keep Awake, Turn Off), which call the hub |

So the daemon never reads the claim. Its holder (the run or session runner, in OCaml) tells it over
RPC, two small methods added to `protocol/`: set keep-awake (on or off, seconds, key) and shut down.
Replay skips both, as it skips keep-awake presses. The daemon knows the setting in force, never why.
A shutdown file stays only as the way to stop a daemon no client is connected to.

The live view stays on the daemon's own port, with the page served from there: an OCaml proxy in the
middle of a 5 frames/s JPEG stream adds a hop for nothing. The page's static files may move to the
OCaml side later; nothing depends on it.

## The hub

The hub (`gamepilot ui`) is the entry point a person uses: always running, and the CLI's help and
the guide send people there first. It is never in the path, though:

- **The claim is the truth, not the hub.** The CLI reads and writes the claim directly, so
  `gamepilot run`, `stop`, `console ...` and `ctl` work with no hub (over SSH, from a script, from
  an agent, while the hub restarts).
- **Runs and sessions are not the hub's children.** The hub starts them detached, so restarting or
  upgrading the hub leaves them running; on start it rebuilds what it shows from the claims and the
  run folders.
- **Always running**: `gamepilot setup` installs the hub as a login item (launchd on macOS, a Startup
  shortcut on Windows, a systemd user unit on Linux) unless given `--no-login-item`;
  `gamepilot ui uninstall` removes it. `run` and `console on` also start it when none answers on its
  port.
- **One hub**: the C++ hub's job (listing runs, history, series, past-run pages) moves into the
  OCaml hub, and the two run histories become one. The run list links to each daemon's live page.
- The watch page's lifecycle controls call the hub; with no hub answering, the page still has the
  daemon's Stop (release all buttons and tell the program), and the CLI does the rest.

## Order of PRs

1. `File_io` (`src/base/repo_io`): library exceptions to `Result` in one place (from #389).
2. Watch on by default for live Switch runs, `--no-watch` (from #389, with its tests).
3. The claim, for runs: the library with Windows tests (lock, a dead holder), run IDs,
   `gamepilot stop` with force, `--detach`, `console status`, the daemon's shutdown RPC, every Stop
   releasing the buttons; the hub reads claims. (#389's `Watch_request`, `Daemon_process` stop and
   `Live.with_run_stop` come along.)
4. Sessions: `console on` / `off` with Off's note, the hub's restorer and Unavailable backoff,
   borrowing, a run leaving a session behind.
5. Keep-awake: the registry's game defaults, the `consoles.json` override, the setting in
   `console.json`, the set-keep-awake RPC, the toggles and `console keepawake --console ID`.
6. `ctl --console ID`, and the shared wake step.
7. One hub: the C++ hub's listing, history, series and past-run pages move to the OCaml hub; the
   login item.
8. The browser test (from #389) in CI on Ubuntu, checking the contract table row by row.

Each PR updates the contract table in the guide for the rows it completes.

## Open questions

1. **Each game's safe keep-awake**: which key (or off) for PLZA, BDSP and Sword/Shield, checked on
   the console before step 5 declares them.
2. **Stopping another holder's run**: anyone on the machine can stop any run today (localhost, the
   page's token). Enough while one person drives, or should a stop name who asked, as Off does?
