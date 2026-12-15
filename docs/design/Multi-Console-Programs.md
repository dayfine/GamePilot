# Multi-console programs: driving 2–4 consoles together (draft, 2026-12-15)

Some Pokémon tasks need two to four consoles working together in one coordinated run: link-trading
a party in FireRed/LeafGreen (including trade evolutions), and farming a Tera Raid across a Host
Switch and 1–3 Joiner Switches in Scarlet/Violet. Today every GamePilot run holds one console
claim, starts one daemon, and handles one `Effects` stream.

This note designs the `multi_console` framework across GamePilot's layers — named `multi_console`
rather than `multi_switch` because the same runner drives Switches and linked mGBA emulators — and
sketches the two first programs over it: `frlg.link_trade` and `sv.tera_multi_farmer`.

It builds on `Layered-Automation-Stack.md` (the three layers and `Effects`), `Console-Control.md`
(claims, sessions, Stop, the hub), `Watch-Page.md` (watch URLs and Stop), `Program-Sequences.md`
(holding a claim across steps), and `frlg/FRLG-Shiny-Living-Dex.md` (section 8, link trades).

## What exists

- **Single-console daemon (`daemon/`):** Stateless I/O glue — one frame source, one input sink,
  one clock, one TCP port, one wire log. Knows no game names and no coordination.
- **Per-thread effect handlers (`src/core/effects`, `session`, `live`, `replay`):** Programs call
  `Effects.submit`, `await`, `race`, `with_probes`, `now`, and `renew_lease`. `Live.run` connects
  to one daemon with one reader thread (`Mutex`/`Condition` from stdlib `threads`, already passing
  Windows CI) and honors `Live.with_run_stop`. `Replay.run` drives the exact same `Session`
  scheduler from a recorded `wire.jsonl`.
- **Console config & claims (`src/core/console_config`, `console_claim`, `live_run/lib/console_hold.mli`):**
  Every configured Switch or mGBA console has an ID in `consoles.json` and a claim folder under
  `$GAMEPILOT_RUNS/.consoles/<console id>/`. `Console_hold.with_target` borrows one console's
  session, holds its claim, and hands it back on exit.
- **Hub (`src/hub/lib/run_manager.mli`) & Registry (`src/program_registry/lib/descriptor.mli`):**
  Each program descriptor assumes one console; `Run_manager` locks one console per launched run.
- **Game building blocks already in `src/games/pokemon/`:**
  - **FRLG:** `Frlg_readers.{Dialog, Party_menu, Evolution_screen}`, `Frlg_actions.Save_dialog`,
    and mGBA backend (mGBA supports linking multiple emulator windows over an emulated link cable).
  - **SV:** `Sv_readers.{Overworld, Main_menu, Dialog_box, Yes_no, Battle_menu, Battle_move_menu,
    Battle_hp, White_a_button, White_triangle}` and `Switch.{Home_screen, Console_park}` for HOME
    reset / close-game.

## Architecture: 1 daemon per console, 1 thread per slot

Two constraints shape the whole design:

1. **Zero changes to `daemon/`.** A multi-console run spawns $N$ independent `gamepilot_daemon`
   processes (one per slot, each with its own port, `--viewport`, and wire log). Crash isolation,
   per-console wire logs, and heterogeneous/emulator setups (e.g. two linked mGBA windows for FRLG)
   work out of the box.
2. **Zero changes to `Effects` or existing single-console actions/readers.** Every reader, action,
   and screen-graph routine uses ambient `Effects`. Because OCaml 5 effect handlers are per-thread,
   running one OS thread per console slot — each inside its own `Session.run` handler — lets
   multi-console coordinators call existing `Frlg_actions.*`, `Sv_actions.*`, and `Switch.*`
   modules verbatim, with no `console` handle threaded through hundreds of modules and no new opam
   dependencies (stdlib `Thread`/`Mutex`/`Condition` only).

```
                  +--------------------------------------------------+
                  |  Multi-Console Program (coordinator)             |
                  |  roles, rounds, Barrier, Ivar, Cancel_scope      |
                  +--------+--------------------------------+--------+
                           | Thread 0 (Session.run)         | Thread 1 (Session.run)
                           v                                v
               single-console actions/readers    single-console actions/readers
               (Effects.submit / await / race)   (Effects.submit / await / race)
                           | TCP (port P0)                  | TCP (port P1)
                           v                                v
                    gamepilot_daemon #0              gamepilot_daemon #1
                    (Switch A / mGBA 0)              (Switch B / mGBA 1)
```

### Engine boundary

Single-console `.plan.json` checkpoints (`src/engine/run`) are sequential by design and should not
be stretched to express barriers or cross-console data handoffs. Instead, a small multi-console
runner (`src/core/multi_console/` + optional `src/engine/multi/` for shared round/counter/reporting
plumbing) drives synchronized phases directly in OCaml, while each slot inside a phase calls
ordinary single-console `game_steps` modules (and can still invoke existing single-console prep
plans before the meeting point if needed).

## Coordination primitives (`src/core/multi_console/`)

Both FRLG trading and SV Tera Raids (as well as PA's `MultiSwitchProgram` patterns) reduce to four
small, cancellation-aware primitives. All return `Result` or values (preserving `no_exceptions`
outside the effects boundary) and record every synchronization event to the run's `coord.jsonl`.

1. **`Multi_console.run_parallel ~policy consoles f`** — Structured fork-join over the $N$ slots
   (each running inside its slot's `Session` handler). Explicit per-phase error policy:
   - `Fail_fast`: first error, disconnect, or timeout cancels all siblings immediately and returns
     all outcomes. Used for lockstep phases (cable handshake, trade offer, raid lobby join).
   - `Wait_all`: lets healthy siblings finish the phase and collects per-slot `('a, 'e) result`.
     Used when partial completion matters (in-progress Tera battle, post-raid catch and save).
2. **`Barrier.arrive ~phase ~timeout_ms`** — Named meeting point across all (or a subset of)
   consoles. While blocked waiting for peers, each waiting console periodically calls
   `Effects.renew_lease` so daemon keep-awake never nudges a stick mid-wait.
3. **`Ivar.t` and `Mailbox.t`** — Typed cross-console data passing:
   - `Ivar.fill` / `Ivar.await`: single-assignment handoff (e.g. Host reads a Tera Raid link code
     and fills `raid_code`; Joiners wake up and enter it).
   - `Mailbox`: multi-round ordered messages if a later program needs streaming coordination.
4. **`Scope.with_cancel` (child cancellation scope)** — Lets one console end a sibling's idle or
   wait loop cleanly without stopping the whole run (e.g. Host starts the raid and cancels Joiners'
   "mash A to ready up" loop). Backed by `Live.with_run_stop` for the child scope; at the scope
   boundary `Stop_requested` converts into a value (`Completed of 'a | Cancelled`) so game code
   stays exception-free.

## Claims, run folders, replay, and Stop

### Deadlock-free claims (`Multi_hold`)

`Multi_hold.with_targets` extends `Console_hold.with_target` to a list of consoles:

- **Canonical ordering:** Sort requested console IDs lexicographically before taking claims, so two
  concurrent launches requesting `[console-a; console-b]` and `[console-b; console-a]` can never
  deadlock.
- **All-or-nothing acquisition:** If any console is busy, Off, or reserved for another owner (without
  `--override`), immediately release every claim already taken and return the conflict message
  naming the busy console and its holder.
- **Session handover:** Borrows each Switch console's idle session (as `Console_hold` already does)
  and hands all of them back together on exit.
- **Reservations & Off:** Each console's claim record names the shared `run_id`, its role/slot, and
  the full member console list so `gamepilot console status` and the hub show them as one job.

### Run folder and deterministic multi-console replay

One shared run folder `$GAMEPILOT_RUNS/<run_id>/` holds the whole job:

```
<run_id>/
  run.json              # program, options, consoles: [{slot, role, console_id, ...}], ending
  run.log               # interleaved log lines tagged with [slot-0/host], [slot-1/joiner-1], ...
  slot-0.wire.jsonl     # console 0's daemon wire log
  slot-1.wire.jsonl     # console 1's daemon wire log
  coord.jsonl           # coordination events (barriers, ivar values, cross-console cancels)
```

Replay runs `Replay.run` on each slot's `slot-<i>.wire.jsonl` in its own thread:

- **Barriers and `Ivar`s** are causally ordered: each slot waits until its peers arrive or the
  producer fills the value, so replay reproduces the exact live handoff with no wall-clock timing
  dependency.
- **Cross-console cancels** (where live timing between threads determines *when* a sibling's loop
  was interrupted) are recorded in `coord.jsonl` as `(cancel_id, target_slot, at_seq)`. During
  replay, the target slot's replay transport delivers `Cancelled` at that exact frame `seq`, making
  full multi-console replay deterministic.
- **Pure unit tests** run coordinators against per-slot `fake_game_steps` records with zero threads
  or daemons (matching the repo's `game_steps` rule).

### Unified Stop

Clicking **Stop Run** on any participating console's watch page, running `gamepilot stop RUN_ID`,
running `gamepilot stop --console <any-member>`, or pressing Ctrl-C sets the shared run-stop flag.
Every slot unblocks at its next wait, every daemon releases all buttons immediately, and all $N$
daemons are torn down in `Fun.protect`.

### Registry, CLI, and Hub UI

- **Program registry (`src/program_registry/lib/descriptor.mli`):** Add a `consoles` field to
  `Descriptor.t` (default `Single` — zero impact on existing programs):
  ```ocaml
  type console_spec =
    | Single
    | Multi of {
        min : int;
        max : int;
        roles : string list; (* e.g. ["left"; "right"] or ["host"; "joiner"] *)
      }
  ```
- **CLI (`gamepilot run`):**
  - `--consoles console-a,console-b` (ordered by role) or `--mgba-ports 47810,47811` for linked
    emulator runs.
  - Global `--options key=val` plus per-slot overrides `--slot-options 1:catch=true,ball=premier`.
- **Hub (`src/hub/lib/run_manager.mli`) & watch pages:**
  - `Run_manager` tracks one child process against all its console IDs, rejecting launches that
    overlap any locked console with `409 Conflict`.
  - **V1 watch pages:** Each daemon runs its existing watch page; the CLI and hub link all $N$
    watch URLs under the same run card, with Stop wired to the shared run.
  - **V2 watch page (follow-up):** A combined split-grid watch view showing the 2–4 daemon video
    streams side by side with a shared phase/barrier timeline and live counters.

## Program 1: FRLG link trading (`frlg.link_trade`)

Drives 2 consoles (`left` and `right`, `Nso_gba` viewport on Switch or 2 linked mGBA windows) to
trade a party in the Pokémon Center 2F Cable Club Trade Center (`frlg/FRLG-Shiny-Living-Dex.md`,
section 8).

### Scope: party trading only

FRLG's Cable Club trades directly from the 6-slot Party (not PC Boxes). For v1, the program trades
the current party only — no outer PC box-swap loop. Both consoles start at Pokémon Center 2F facing
the Trade Center receptionist (or already seated inside the Trade Center, configurable by start
state), with the Switch GBA app room (or mGBA cable link) already paired.

### Trade schedules: straight party swap vs cyclic touch-trade

The inner loop executes an explicit list of slot pairs `(slot_left, slot_right)` (1-indexed party
slots `1..6`). Every trading mode compiles down to this one pair list:

1. **Party transfer (`touch_trade=false`, `count=k`, default `k=6`):**
   `[(1, 1); (2, 2); ...; (k, k)]` — $k$ trades moving `k` Pokémon each way.
2. **Cyclic touch-trade (`touch_trade=true`, `count=k`):**
   Used when `left` has $k$ trade-evolutions in slots `1..k` and `right` holds 1 fodder Pokémon in
   slot `1` (or vice versa). Instead of sending and returning each Pokémon individually ($2k$
   trades), the program rotates through the party in **$k + 1$ trades** — saving $k - 1$ full trade
   animations (~40 s each).

   For example, with 5 trade-evolutions `[P1, P2, P3, P4, P5]` on `left` and fodder `F` in
   `right[1]` (going `5→4→3→2→1→5`, or `1→2→3→4→5→1` — identical cost):

   | Step | Pair `(left, right)` | Left party after | Right[1] after | What happened |
   |---|---|---|---|---|
   | 1 | `(1, 1)` | `[F, P2, P3, P4, P5]` | `P1'` | `P1` evolves on right |
   | 2 | `(5, 1)` | `[F, P2, P3, P4, P1']` | `P5'` | `P1'` returns; `P5` evolves on right |
   | 3 | `(4, 1)` | `[F, P2, P3, P5', P1']` | `P4'` | `P5'` returns; `P4` evolves on right |
   | 4 | `(3, 1)` | `[F, P2, P4', P5', P1']` | `P3'` | `P4'` returns; `P3` evolves on right |
   | 5 | `(2, 1)` | `[F, P3', P4', P5', P1']` | `P2'` | `P3'` returns; `P2` evolves on right |
   | 6 | `(1, 1)` | `[P2', P3', P4', P5', P1']` | `F` | `P2'` returns; `F` back on right |

   All 5 Pokémon evolve and end up back on `left`, and `right` keeps its original fodder — in **6
   trades instead of 10** (for $k = 1$: `[(1, 1); (1, 1)]`, 2 trades).
3. **Two-step party touch-trade (when *both* sides have trade-evolutions):**
   Either run `frlg.link_trade --options count=k,touch_trade=false` twice in a row (or pass
   `touch_trade=both`, which emits `[(1,1); ...; (k,k); (1,1); ...; (k,k)]` = $2k$ trades, evolving
   up to $2k$ Pokémon in one session).

### Phase flow (2 consoles)

```
1. [Enter Trade Center — Fail_fast]
   Talk to 2F Cable Club receptionist -> "Save the game? Yes"
   -> Barrier("cable_handshake")   (both enter link standby together so neither times out)
   -> Walk into Trade Center -> sit at chairs -> Barrier("trade_party_ready")

2. [Trade loop — for each (slot_l, slot_r) in pairs, Fail_fast]
   a. Move cursor to target party slot -> A -> select TRADE -> Barrier("offer_selected")
   b. Both read "Trade X for Y? YES/NO" -> select YES -> Barrier("trade_confirmed")
   c. Trade animation + asymmetric evolution handling:
      Each console independently awaits (Trade_party_screen | Evolution_screen):
      - If Evolution_screen: wait through evolution WITHOUT pressing B
        (press A only on post-evolution dialog / move-learn if needed) until Trade_party_screen.
      - The non-evolving console sits at "Communication standby" / Trade_party_screen.
      -> Barrier("trade_complete")

3. [Exit — Fail_fast]
   Select CANCEL -> YES -> walk out of Trade Center -> Barrier("exited")
```

### Modules: reuse vs new

- **Reuse:** `Frlg_readers.{Dialog, Party_menu, Evolution_screen}`, `Frlg_actions.Save_dialog`.
- **New:**
  1. `Frlg_readers.Trade_center_screen` — detects Trade Party grid, cursor slot (`1..6` and
     `CANCEL`), `YES/NO` trade confirmation, and link standby/error dialog.
  2. `Frlg_actions.Cable_club` — receptionist save/entry, chair sit, one-slot offer/confirm,
     asymmetric evolution wait, and clean exit (`game_steps` record, testable with fakes).
  3. `Frlg_link_trade` — pair-schedule generator (`party`, `touch_trade` cyclic, `touch_trade=both`)
     + 2-console coordinator using `Multi_console`.
- **Test plan:**
  1. Pure OCaml unit tests with 2 `fake_game_steps` (verifying cyclic pair schedule, exact
     `k + 1` count, asymmetric evolution on one console, and clean abort on link drop).
  2. **End-to-end 2-window linked mGBA test** (`--mgba-ports`) verifying the full Cable Club flow
     before running on two Switches.

## Program 2: SV Tera Raid Multi-Farmer (`sv.tera_multi_farmer`)

Drives 2–4 consoles (`Native` viewport, 1 `host` + 1–3 `joiner`s), ported transparently from PA's
`PokemonSV_TeraMultiFarmer` (`third_party/Arduino-Source/.../PokemonSV_TeraMultiFarmer.cpp`).
The Host sits in front of a target Tera Raid den and resets without saving after each win so the
den never disappears; Joiners enter via Link Code, fight alongside the Host, optionally catch, and
save after each win.

### Phase flow (1 Host + $K$ Joiners, repeated up to `max_wins`)

```
Per round:
  0. [Recovery — parallel, Wait_all]
     Any console flagged needs_reset[i] resets from HOME. Every ~4 hours, Host also bumps the
     Switch clock back from HOME to prevent midnight den rollover.

  1. [Lobby & Code Handoff — Fail_fast]
     Host:                                    Joiners (inside child Scope.with_cancel):
       (if online: connect to internet)         open Poke Portal -> Tera Raid -> Link Code
       interact with den -> Challenge as group  code = Ivar.await raid_code
       open lobby -> OCR 4/6-char link code     type code on Switch OSK -> join lobby
       Ivar.fill raid_code code                 Barrier("joiners_in_lobby")
       Barrier("joiners_in_lobby")              loop: mash A (ready up) until Cancelled
       (if hosting remaining slots: wait lobby)
       mash A to start raid
       Scope.cancel joiner_lobby_scope  ----->  Joiners exit mash cleanly

  2. [Tera Battle — parallel, Wait_all]
     Each console independently runs Sv_actions.Tera_battler using its per-slot move/cheer/tera
     script until Win (catch prompt) or Loss (overworld).

  3. [Post-Raid — parallel, Wait_all, asymmetric]
     Host:                                    Joiners:
       Win  -> (online: Don't Catch)            Win  -> Catch (configured ball) or Don't Catch
               HOME -> close & reopen game             -> rewards -> overworld -> Save
       Loss -> already back at den              Loss -> overworld (save if recovery=save_and_reset)
```

### Fault isolation and recovery

- **Phase 1 failure** (bad code OCR, join timeout, network error): `Fail_fast` cancels siblings,
  flags affected consoles `needs_reset = true`, and loops to Phase 0.
- **Phase 2/3 failure** (one joiner stalls mid-battle or misses a prompt): `Wait_all` lets healthy
  joiners finish catching and saving; only the errored console resets at Phase 0 of the next round.
  The Host never saves, so its den is safe across any failure.

### Modules: reuse vs new

- **Reuse:** `Sv_readers.{Overworld, Main_menu, Dialog_box, Yes_no, Battle_menu, Battle_move_menu,
  Battle_hp, White_a_button, White_triangle}`, `Switch.{Home_screen, Console_park}`, SV save action.
- **New (ported from PA's `PokemonSV/Inference/Tera/` & `Programs/TeraRaids/`):**
  1. `Sv_readers.Tera_card` & `Sv_readers.Tera_lobby` — den card, lobby screen, player-ready slots,
     and 4/6-char Link Code OCR.
  2. `Sv_actions.Code_entry` — fast Switch OSK grid navigation for typing link codes (configurable
     keyboard layout).
  3. `Sv_readers.Tera_battle` & `Sv_actions.Tera_battler` — Battle/Cheer/Run menu, Tera orb charge,
     Catch/Don't Catch prompt, rewards screen, and per-slot move/cheer script.
  4. `Switch.Clock_rollover` — Switch System Settings clock reset from HOME for >4 h overnight runs.
  5. `Sv_tera_multi_farmer` — Host/Joiner coordinator using `Multi_console`, counters (`raids`,
     `wins`, `losses`, `errors`), and per-slot options (`catch`, `ball`, `battle_script`, `keyboard`).

## PR plan

1. **PR 1 (this PR):** Design doc (`docs/design/Multi-Console-Programs.md`).
2. **PR 2 (`src/core/multi_console/`):** Coordination primitives (`run_parallel`, `Barrier`, `Ivar`,
   `Mailbox`, `Scope.with_cancel`), `coord.jsonl` writer/replayer, and unit tests.
3. **PR 3 (`src/core/live_run/` + `program_registry/` + `bin/`):** `Multi_hold`, multi-daemon
   runner, unified run folder & Stop, `Descriptor.console_spec`, and CLI `--consoles` /
   `--slot-options` / `--mgba-ports`.
4. **PR 4 (`frlg.link_trade`):** Trade Center reader, Cable Club steps, cyclic touch-trade + party
   trade coordinator, fake-steps unit tests, and 2-window linked mGBA verification.
5. **PR 5 (`src/hub/`):** Multi-console locking in `Run_manager`, linked watch URLs on console
   cards (followed later by a combined split-grid watch page).
6. **PR 6+ (`sv.tera_multi_farmer`):** SV Tera readers (`Tera_card`, `Tera_lobby`, `Tera_battle`),
   `Code_entry`, `Tera_battler`, `Clock_rollover`, and `sv.tera_multi_farmer` (local farming first;
   online auto-hosting + banlist/notifications optional after).

## Open questions

1. **SV Tera Raid v1 scope:** Start with local multi-farming (`farm-alone`, 4-char local code across
   2–4 owned Switches) and defer online auto-hosting (6-char code, banlist, Discord posts), or build
   online hosting in v1?
2. **FRLG trade start state:** Start at the Pokémon Center 2F receptionist (so the program handles
   save + cable handshake + walking to the chairs) or already seated inside the Trade Center?
   Supporting both via a small start-state check (receptionist vs already at Trade Party) is cheap
   once `Trade_center_screen` exists.
3. **Hub watch view for v1:** Start with $N$ separate daemon watch links grouped on the hub card
   and add a unified split-grid watch page in a follow-up PR?
