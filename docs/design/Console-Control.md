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

States, as a variant in the library (not a string):

| State | Means |
|---|---|
| free | no claim, or the holder died |
| session | a console session holds it: its daemon runs, keep-awake as set |
| session, yielded | a run borrowed the console from the session (below) |
| run starting / running / stopping | a program run holds it |

Each change of state is a line in the hub's history and in `gamepilot console status`.

## Keep-awake

Keep-awake belongs to the console, not to one daemon (a run starts a daemon per checkpoint).

- **Default per console**: `keepawake` in `consoles.json` (seconds, 0 = off; the Switch's default
  stays 180, mGBA's 0) and the key (`B` today). A console whose game misreads the key (B backs out of
  PLZA's new-game menus) sets 0 or another key there.
- **Per launch**: `--keepawake SECONDS` on `run` or `console start`, and the same field in the hub's
  launch form, override the default for that holder.
- **Now**: the claim's `keepawake` file holds the setting in force. The hub, the CLI and the watch
  page all change it by writing the file (through the library, or the daemon for the page). Each
  daemon is started with the file's path and reads it at start and then about once a second, as 389's
  daemon reads its shutdown file. So it works with no watch page (`--no-watch`), across checkpoint
  daemons, and from any entry point; the watch page's toggle shows the file's state.
- When a run ends and a session takes the console back, the session's setting applies again.

## Stopping

- **Stop** is cooperative, as in 389: the stop request is the claim's `stop` file (or Ctrl-C in the
  holder's terminal, which writes it); the holder releases every button, stops its daemon through
  the daemon's shutdown file, and exits. A run's result is "stopped", exit code 130.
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
  program holds the lease, and a person holding it pauses the program). The pad in the hub and on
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
control needs the page any more). The page reads the claim through its daemon: holder, keep-awake,
and the buttons that apply (**Stop Run** for a run, **Stop Console Session** for a session). Its
controls need the page's token, as Stop does now: localhost only unless `--listen`.

## Order of PRs

1. 389, trimmed to runs: run IDs, `gamepilot stop`, `--detach`, watch on by default, the cooperative
   stop through the daemon's shutdown file, and force after the timeout. Its `File_io` refactor in
   `src/base/repo_io` goes first, alone.
2. The console claim: the library, `gamepilot console status`, and runs taking the claim (replacing
   389's registry and serial lock); the hub reads it.
3. Sessions: `console start` / `stop`, the hub's **Start Session** / **Stop Session**.
4. Keep-awake: the `consoles.json` default, the claim's file, the daemon reading it, and the toggles
   and `console keepawake --console ID`.
5. `ctl --console ID`, then a run borrowing a session's console.
6. The browser test (389's Playwright harness) checks the contract table row by row.

Each PR updates the contract table in the guide for the rows it completes.

## Open questions

1. **Borrow or refuse?** A run on a session's console borrows it (above). The alternative is to
   refuse with "session S holds console A; stop it first". Borrowing keeps the console attended;
   refusing is simpler.
2. **Timeouts**: 10 s from Stop to force, 5 s from SIGTERM to SIGKILL.
3. **The browser test in CI**: it needs Node, Playwright's Chromium and FFmpeg. In CI on one
   platform, or a manual check before a release?
4. **Windows**: the claim's lock (`lockf`) and the signals behave differently there; force on
   Windows is TerminateProcess only. Checked by the Windows CI build and one manual pass.
