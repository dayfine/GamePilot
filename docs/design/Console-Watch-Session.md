# Console watch session: one daemon and one page per console (draft, 2026-12-07)

Issue [#1000](https://github.com/dayfine/GamePilot/issues/1000). The user's ask: "we should really
have watch page that just 'stays' so watch is a property of console which can have many program
runs", and "can we let it run and then not end the program so the watch page stays?"

This note changes one decision of `Console-Control.md` (decision 2, "a run borrows the session's
console") and fills in what follows from it. The rest of `Console-Control.md` stands: the claim is
the truth, a console idles in a session, Off, reservations, owners, the hub is never in the path.

## Today, as traced in the code

- **One daemon per checkpoint run.** `Series_daemons.with_daemon` starts a daemon for each run of
  each checkpoint and stops it after (`Daemon_process.start` / `stop`). The daemon gets the run's
  folder, wire log, checkpoint label, recording flags and viewport as command-line flags, so all of
  them last exactly one process.
- **The page lives in that daemon.** It asks for the same ports again at the next checkpoint, so the
  URL survives a series, and dies with the last daemon. Pass or fail, the page is gone.
- **A session is a second holder, not a base.** `gamepilot console watch` takes the console's claim
  (kind `session`) and starts its own daemon. `Console_hold.with_target` gives a run `busy` while
  any claim is held, so a session refuses every run. Borrowing (`Console-Control.md`, order of PRs
  step 4) was never built: there is no `yield` in `src/`.
- **Hence the dance**: kill `console watch`, run, start `console watch` again. The serial port and
  the capture card each open once.
- **The hub adds a third starter.** Take Control on a Free console starts a `hub-manual-*` session
  and stops it 30 s after its watch page closes (`Hub-Manual-Control.md`).
- **Orphans.** A daemon does not know its holder. A run killed hard leaves its daemon up, holding
  the serial port and the watch port, while the claim's lock reads Free.
- **What already fits.** A daemon serves 16 clients; probes and templates are per connection; one
  input lease; the wire log names each line's `conn`; replay follows one connection
  (`protocol/v1/README.md`). So many runs on one daemon need no new idea, only run-scoped records.

## Decisions

1. **The console session owns the daemon.** One detached `gamepilot console watch --console ID`
   process per Switch console holds the claim and one daemon, for as long as the console is on.
2. **A run attaches.** `gamepilot run` connects to the session's daemon. It starts no daemon and
   stops none. When no session is up, it starts one and leaves it up.
3. **A run holds the console's run slot**, a second lock inside the claim folder. The session holds
   the hardware; the slot says who uses it now: a program run, a person, or nobody.
4. **The page is the session's.** One URL per console (`watch_port` in `consoles.json`). It shows
   the live picture always, and the latest run's plan, log and result until the next run starts.
5. **A run's records stay per run.** The daemon routes a connection's wire log, notes and frames to
   the run folder named in its `hello`. A run folder looks as it does today and replays unchanged.
6. **An idle session writes almost nothing.** No frames, no `frame` lines. Free space has a floor
   that refuses new runs before the disk fills.
7. **A daemon dies with its holder.** `--holder-pid` ends an orphan within 5 s.
8. **Switch only.** mGBA and dry runs keep one daemon per run (`Console-Control.md`, decision 13).

The user's second question, answered: the program still ends (its exit code, `runs wait` and the
next script step need that). The page stays because it no longer belongs to the program.

## Who owns the daemon

| Owner | Verdict | Why |
|---|---|---|
| **A console session process** | chosen | Works with no hub (SSH, agents, scripts). Survives a hub restart. One place restarts a dead daemon. Already exists (`Console_session.watch_console`). |
| The hub | rejected | The hub updates itself from main and restarts; every restart would drop the picture and keep-awake. `Console-Control.md`: the hub is never in the path. |
| The first run | rejected | The daemon dies with the run, which is today's problem; or the run never exits, which breaks exit codes and holds the console forever. |
| A run that "does not end" | rejected | Same as above. It also ties the page to one program's process and binary. |

The hub and `gamepilot run` both *ensure* a session: start one when the claim reads Free and the
console is not Off. Neither owns it. `console off` is the only way to end one on purpose.

The session process does three things: holds the claim, restarts its daemon when it dies (2 s,
doubling to 10 minutes: Unavailable, `Console-Control.md`), and pushes console settings to it. It
decides nothing about runs.

## How a run attaches

`Console_hold.with_target` is the one entry (runs, park, resume, preflight, bring-up, reload-game,
delete-save all go through it). Its result becomes "a daemon to talk to", by case:

| The console's claim | The run does |
|---|---|
| Session with a daemon, slot free | Takes the slot, connects to the daemon's RPC port from `claim.json`. |
| Free | Starts a detached session (as the hub's Take Control does), waits up to 15 s for the claim to name a daemon, then as above. Prints the session's URL. |
| Slot held | Refused, naming the holder (a run's ID, or the person driving). Exit 1, as `busy` today. |
| Off, or reserved for another owner | Refused with the note (`Console_access.admit`), unchanged. |
| Session whose daemon is older than this `gamepilot` | The slot is free and no lease is held: the run restarts the session (about 3 s) and says so. Otherwise refused, naming who uses it. |
| mGBA, a replayed video, no controller board | Own daemon per run, as today. |

Each checkpoint run is a new connection, where it was a new daemon. `hello` carries the run:

```json
{"protocol": 1, "client": "gamepilot run",
 "run": {"folder": "<run folder>", "checkpoint": "02.31", "record": "frames"}}
```

`record` is `frames` (the Switch default), `none` (`--no-record`) or `on_input` (hand, below).
A `hello` with no `run` is a tool (`ctl`, `status`, the hub's tap): logged to the session's log.
Disconnecting ends the run's records. This is protocol v1.29, with golden messages.

**Console-wide settings.** Viewport and the keep-awake key are daemon flags today, set per game.
One slot means one user at a time, so they become settings the slot's holder pushes at its start
(`viewport.set`, beside `keepawake.set`). The session puts its defaults back when the slot frees.
Checked in phase 3: the daemon reads the viewport only when it answers `hello` and when a client
subscribes (each probe keeps the mapping it got), so a new viewport applies from the next of those.

**The stale daemon rule** matters because per-run daemons always ran the newest build and a
long-lived one will not. The claim records the daemon's build; `run --keep-session` skips the
restart.

Rejected: **borrowing** (`Console-Control.md` decision 2: the session steps aside, the run starts
its own daemons, the session comes back). It keeps today's code but restarts the daemon at every
handover and every checkpoint: a picture gap each time, a 10 s yield wait, and no last frame
kept through the handover. It is what phase 1 below automates as a stopgap, and no more.

## The run slot, the lease and Stop

Three layers, each answering one question:

| Layer | Question | Lives in | Held by |
|---|---|---|---|
| Claim (`claim.lock`) | Who owns the hardware and the daemon? | `.consoles/<id>/` | the session process |
| Run slot (`slot.lock`, `slot.json`) | Who uses the console now? | `.consoles/<id>/` | a run process, or the hub for a person |
| Input lease | Whose input goes through this moment? | the daemon's memory | one connection |

- The slot is a file lock like the claim's, so a dead run frees it. `slot.json` has the kind
  (`run` or `hand`), ID, owner, PID, run folder, since when. `slot.stop` is its stop request.
- `Claim.find_run`, `gamepilot stop RUN_ID`, `console status` and the hub's cards read the slot. A
  console reads "session, idle", "run X" or "driven by NAME".
- Rejected: **the lease as the run's claim.** It lapses between checkpoints, lives in memory a
  daemon crash loses, and cannot be read or stopped by run ID with no daemon up.
- Rejected: **handing the claim over.** That is borrowing.

**Stop Run** writes `slot.stop`, and the daemon releases every button and notifies the slot's
connection. It never shuts the daemon down. Force (10 s later, or a second Stop) kills the run
process only; the daemon drops its connection, which releases the buttons and queued input (the
protocol's rule already). `gamepilot stop --console ID` stops the slot's holder. Ending a session
is `console off`, nothing else.

## One page

The session's daemon serves the page for its whole life, on the console's `watch_port`.

| Slot | The page shows | Buttons |
|---|---|---|
| Free | Live picture. The last run's plan, log and result (PASS / FAIL, a link to its record). | **Take Control**, keep-awake, **Turn Off** |
| A program run | Live picture, probes, chain, plan, log. | **Stop Run** (again to force). Take Control is greyed: "stop the run first". |
| A person | Live picture, the pad and keymap, the tap log. | **Leave**, Stop (release all buttons) |

- Taking over a running program stays a Stop (`Console-Control.md`). No pause.
- **Take Control** takes the slot (kind `hand`) through the hub, then the lease with `take_over`.
  **Leave**, or 5 idle minutes, frees both. The session stays: the 30 s `manual/watch` keep-up and
  the `hub-manual-*` session (#974) go away.
- **View** needs nothing: the page is always there. The hub's capture-only view daemon stays only
  for a console that is Off or held by an outside app.
- The token is the session's, one for its life, in `claim.json`. Rules for who may press are
  unchanged (`Hub-Manual-Control.md`, "Security").
- The daemon keeps the last run's plan, log and result in memory until the next `hello` with a
  `run`. After a daemon restart the page reads them from the last run's folder, as a finished
  series' page does now.

## Recording inside a long-lived session

| What | Where | When |
|---|---|---|
| A run's `wire.jsonl` | its run folder | Lines of its connection, from its `hello`. Daemon lines (keep-awake) between its first and last line too. |
| A run's `frames/`, `watch_*.json`, `daemon.json` | its run folder | While its connection is up, by `record`. |
| A hand session (#978) | `<date>-<console>-manual-<n>/` | Made at the first input, not at Take Control. `inputs.tsv`, frames on input and 5 s after. |
| The session's own log | `sessions/<console>/<date>/wire.jsonl` | Tool connections and keep-awake presses. Inputs, leases, replies. Never `frame` lines. |

- **Replay is the gate.** A run's wire log must replay as it does today. `t_ms` and `seq` no longer
  start near zero in a run's log; replay already takes its clock from the log. CI's wire-log replay
  of a console run proves it before any run attaches. Checked in phase 3: CI's replay fixtures are
  already slices from mid-run, and a routed log at `t_ms` 36,000,000 and `seq` 2,000,000 replays
  (`test_replay.ml`). `Effects.now` is 0 until the first frame, live and in replay alike, so a
  program must not time anything from a `now` taken before its first frame.
- #978's `--record-on-input` and `--record-max-mb` become the `on_input` record mode of a hand
  connection. Its file shapes do not change. #978 can merge first as it is.
- Rejected: **the client writes its own wire log.** The log's `t_ms` is the daemon's clock at
  receipt, which a client does not have; replay timing would change.

## Disk bounds

On 2026-11-30 the runs folder reached 36 GB in a week and filled the disk; 26 GB was `frame` lines
in wire logs, and 483 logs were never gzipped. A session that never ends must not add to that.

- **Idle costs about nothing.** No frames, no `frame` lines. The session log is capped at 50 MB a
  day; past it the daemon logs one line and stops until the next day.
- **A hand session** is capped at 500 MB (#978).
- **A run's wire log is gzipped an hour after the run ended**, by the runs cleanup below, not a
  day later: by then no daemon writes to it. `gamepilot replay` reads the gzipped log.
- **A floor on free space**, checked by the session each minute and by `run` at its start: under
  50 GB, a banner on the page, the hub and `console status`; under 10 GB, new runs are refused and
  the daemon stops recording frames. A run going on keeps its wire log.
- **Cleanup moves into the repo, on a TTL**: `gamepilot runs gc` (dry by default, `--apply` to
  delete), also run by the runner after each run's finish, at most every 6 h (`.gc-stamp` in the
  runs folder; `GAMEPILOT_RUNS_GC=off` turns it off). A run's wire log is gzipped an hour after the
  run ended; its `frames/` and wire log go 2 days after the run ended (`--heavy-days`), whatever
  its result; the whole folder goes after 14 days (`--days`; 30 until 2026-12-26, when run folders
  with no bulk left were still 17 GiB of the lab Mac's disk). With `--budget-gb N`, more goes
  until the runs folder fits in N GiB: the `frames/` and wire logs of runs that passed, then of
  the others, then whole folders, each the oldest end first, and never a run that ended in the
  last 6 hours. Before anything goes, the run's kept, proof and failure files (`kept-*.png`,
  `proof-*.png`, `failure.png`, `failure.ss`, with `run.json`, `summary.txt` and `KEEP`) are copied
  to the kept folder (`$GAMEPILOT_KEPT/<run>/`); the runner also copies them at each finish. A kept
  folder with a kept or proof frame stays for good; one with only a failure's picture and state
  goes 30 days after its run ended (`--kept-days`), unless a person pinned it (`gamepilot runs keep
  RUN_DIR --why TEXT` leaves a `PIN` file there): the user, 2026-12-26, "absolutely TTL is X
  days/hours unless explicitly kept (shiny frames / key events confirmation / test images)". A run
  that recorded no result (a console session, a run that died) ends once nothing has written to its
  folder for a day. A folder still written to, a dot-folder, a symlink and a hand-made folder are
  never touched. KEEP no longer protects a run folder: its kept files live on in the kept folder.
  This replaces the first plan here (`runs prune`: wire logs 2 days after a pass and 7 after
  anything else, KEEP folders kept whole, the lab's `disk_gc.sh` policy approved on 2026-11-30), at
  the user's request on 2026-12-11: "can we have a more sustainable approach? TTL by default? and
  move interesting frames to a separate directory?"

## Orphans and crashes

| What dies | What happens |
|---|---|
| The run process (killed, crashed) | Its slot lock frees. The daemon drops its connection: buttons released, records closed. The session writes "died" to the history; `runs --backfill` ends its `run.json`. The page shows it. No daemon is left behind, because the run had none. |
| The daemon | The session restarts it with backoff. A run sees `Disconnected`, fails that attempt, and its retry waits up to 30 s for the claim to name the new daemon. |
| The session process | The daemon was started with `--holder-pid`: it releases every button and exits within 5 s. The claim's lock is free. The next run or the hub starts a session. A run going on fails as above. |
| The hub | Nothing. |
| The machine | The hub's login item, or the first run, starts sessions again. |

Two more guards: any holder that takes the claim (a session or a run) reads the `claim.json` a dead
holder left and ends the daemon it names if that PID is still a `gamepilot_daemon`; and "port in
use" names the process holding it (`lsof`, as `Console_occupant` does; neither on Windows, which has
no `lsof`). `--holder-pid` also covers per-run daemons (mGBA) and lands first.

## Migration

- **Links.** A live run's `/runs/NAME/` and `/series/ID/` on the hub redirect to the console's
  page; ended, they are the run's record, as now. `/live` goes to the console's page. The per-run
  ports (47911 and the like) are gone on the Switch; `run --watch-port` there warns and is ignored.
  `run` prints the console's URL.
- **The registry** (`.watch/<pid>.json`) has one entry per session; its run folder and checkpoint
  change as runs come and go. The series record is written as now.
- **`console watch`** starts the session if none is up, prints its URL and exits. A script that
  backgrounds it and kills that PID later kills nothing that matters.
- **Scratch scripts** (kill watch, run, restart watch) keep working at every phase and shrink to
  the one `gamepilot run` line. A screenshot is `gamepilot ctl --console ID shot` at any time, a
  run going or not: reads need no lease.
- **Handing the hardware to another app** is `console off`, then `console on`.
- **Agent rules** (`.agents/rules/operating-rules.md`) drop the dance in the PR that makes it
  unneeded.

## Phases

Each is one PR unless said. All seven software phases have landed; the hardware soak gate (three
console passes on console A, then console B after three days without surprises) remains before
closing [#1000](https://github.com/dayfine/GamePilot/issues/1000).

1. **No more dance (stopgap, OCaml only)** *(landed, later deleted in #2432)*. `run` on a console
   whose session is idle stops that session, runs on the console's `watch_port`, and starts a
   session again as it ends. `console watch` detaches.
2. **`--holder-pid`** *(landed)*. Orphans end themselves. Stale-claim cleanup at session start.
3. **Run-scoped records in the daemon** *(landed, #2419)* (protocol v1.29): `hello`'s `run`,
   `viewport.set`, the session log without `frame` lines, and the routed-log replay test.
4. **Attach** *(landed, #2398, #2402, #2426, #2432)*. The run slot (`Run_slot`); `Console_hold`
   attaches on the Switch; Stop Run stops the slot; the page keeps the last run; Phase 1's
   stop-and-restart deleted.
5. **One page for hand control** *(landed, #2444)*. Take Control takes the slot; the hub's own
   session and its 30 s keep-up removed; #978's recording as the `on_input` mode.
6. **Disk** *(landed, #2435 and `runs gc`)*. The free-space floor, gzip at run end, `runs gc`.
7. **Links and the hub** *(landed, #2453, #2455, #2458, #2460, plus this migration/docs PR)*.
   Hub redirects for live Switch runs, the hub's `Session_restorer` for Free consoles, the
   stale-daemon restart (`--keep-session` to opt out), `--watch-port` warning on attached Switch
   runs, guide and contract table.

## Open questions

1. **Viewport per console or per connection.** Per console is simpler and assumes one user at a
   time. If a tool ever needs another viewport beside a run, it moves into `hello`.
2. **Floor numbers.** 50 GB and 10 GB come from the lab Mac; they may belong in `consoles.json`.
3. **mGBA.** A session per mGBA console would give it the same page. Not needed yet; save states
   and `--speed` make its daemons cheap to restart.
