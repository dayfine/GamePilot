# Wire protocol v1.39

JSON-RPC 2.0 between the OCaml programs (client) and the daemon (server). The golden files in this
folder are the spec: the daemon's tests parse every file and the OCaml tests decode and re-encode
every file. Change a file here first, then both sides.
The golden files are pretty-printed for reading (`dev/lint/fmt_json.py`); on the wire each message is
one line.

v1.1 adds the `load` counter to `frame` and `backend.load_state`, and a `kind` to every probe result.
Template probes (`probe.upload_template`, `core.template_match@1`) came later under the same number.
v1.3 adds `unsubscribe` and the optional `ink` of `core.template_match@1`.
v1.4 sends only changed probe results: a `frame` carries a probe's result only when it differs from
the one the previous frame sent for it (see Notifications). A v1.3 frame with every result is a valid
v1.4 frame, so older wire logs replay unchanged.
v1.5 adds `status` (the daemon's health: thread heartbeats, capture ring, gaps, client, fidelity),
answered also on a second connection while a client is served, and the live `switch` backend (see
Live backends).
v1.6 adds the watch page's three notifications (see Watch page): `watch.plan` and `watch.log` from
the program, `stop` from the daemon. A program that sends neither and never gets a stop speaks v1.5.
v1.7 adds `watch.run` from the program (see Watch page): the chain of checkpoints a run goes through.
A program that does not send it speaks v1.6.
v1.8 adds each `watch.plan` event's `started_ms` and `ended_ms` (see Watch page). Both are optional,
so a v1.7 plan is a valid v1.8 plan.
v1.9 serves many clients and adds the input lease (see Input lease): `lease.acquire`,
`lease.release`, error -32004, `status`'s `clients` and `lease`, and the wire log's `conn` and
`owner`. A v1.8 program never names the lease: its first input takes it, so it works unchanged.
v1.10 makes `t_ms` of `frame` and `batch_done` game time on a lockstep backend (see Clock and frames),
so the daemon can run mGBA faster than real time (`--speed`). No message changes; at 1x game time
keeps pace with the daemon clock, so a v1.9 program runs unchanged.
v1.11 adds the Switch's own buttons `Home`, `X` and `Y` to `submit` (see Methods), for parking the
console on the HOME menu; a backend that is not the Switch refuses them with -32602
(`43-error.switch_button.response.json`). A v1.10 program never names them.
v1.12 adds the Switch's analog sticks to `submit`'s press: optional `left_stick` and `right_stick`
(see Methods), held with the press's buttons, for walking and running in a 3D game; a backend that
is not the Switch refuses them with -32602 (`45-error.switch_stick.response.json`). Both are
optional and absent means centred, so every v1.11 press means the same in v1.12.
v1.13 adds two probe kinds for the fork's PLZA detectors (see Probe kinds): `core.line_shares@1`,
the share of a box's pixels passing a test of linear channel comparisons per row and per column,
and `core.find@1`, blobs found by the fork's fixed pipeline (colour filter, waterfill, size filter,
scores) (`46-subscribe.line_shares_find.request.json`, `47-frame.line_shares_find.notification.json`).
`hello` lists both. A v1.12 program never subscribes them.
v1.30 adds `space` and `ground` to `core.find@1` (`76-subscribe.find_hsv_ground.request.json`), both
optional and GamePilot's own, for objects that stand on plain ground (wild Pokémon on a meadow):
`space` `"hsv"` reads every range as the pixel's hue, saturation and value, and `ground` asks for
each blob's `ground`, the share of the ring around its box that is ground-coloured. A v1.29 program
sends neither.
v1.31 adds `core.keyframe_match@1` (`77-subscribe.keyframe_match.request.json`,
`78-frame.keyframe_match.notification.json`): where the frame sits relative to reference frames of
a place, by matched SIFT features. `hello` lists it; a v1.30 program never subscribes it.
v1.32 adds an optional `scale` to `core.gray_pixels@1` (`79-subscribe.gray_pixels.scale.request.json`),
in (0, 1]: the pixels come back at that share of the box's game pixels (each side rounded, at least
1), so a wide box (a far band for a camera's yaw) is a few kilobytes a frame. A v1.31 program sends
none and gets game pixels as before.
v1.33 adds `probe.upload_point_map` (`80-upload_point_map.request.json`,
`81-upload_point_map.response.json`): a map of 3D points, each with the SIFT descriptor it is known
by, kept for the connection as templates are. A v1.32 program uploads none.
v1.34 adds `core.camera_place@1` (`82-subscribe.camera_place.request.json`,
`83-frame.camera_place.notification.json`): where the camera stands in such maps, from one picture.
`hello` lists it; a v1.33 program never subscribes it.
v1.35 adds `watch.boxes` from the program (`84-watch_boxes.notification.json`, see Watch page): what
it sees, drawn on the watch page, and `hello`'s `watch_notes`, which lists it. A daemon before v1.35
answers the notification with an error, so a program sends it only when `watch_notes` has `boxes`.
v1.36 adds `open` and `ground_under` to `core.find@1`
(`85-subscribe.find_open_ground_under.request.json`,
`86-frame.find_open_ground_under.notification.json`), both optional and GamePilot's own, for objects
side by side on plain ground (a row of huts). A daemon before v1.36 refuses them with -32602; a v1.35
program sends neither.
v1.37 adds `core.upright_quads@1` (`87-subscribe.upright_quads.request.json`,
`88-frame.upright_quads.notification.json`): pale four-sided figures with upright sides near a line.
`hello` lists it; a v1.36 program never subscribes it.
v1.38 adds `core.ocr@1` (`89-subscribe.ocr.request.json`, `90-frame.ocr.notification.json`): the text
of one line. `hello` lists it, also in a daemon started without a model, which refuses it with
-32602; a v1.37 program never subscribes it.
v1.39 adds `core.pixel_shifts@1` (`91-subscribe.pixel_shifts.request.json`,
`92-frame.pixel_shifts.notification.json`): how far each part of the picture moved since an earlier
picture. `hello` lists it; a v1.38 program never subscribes it.
v1.29 adds run-scoped records for a daemon that outlives its runs (a console's session,
`docs/design/Console-Watch-Session.md`): `hello`'s optional `run` (`71-hello.run.request.json`) names
the run folder this connection's records go to until it disconnects (see Run records), a second one
while a run is attached is -32602 (`74-error.run_attached.response.json`); `viewport.set`
(`72-viewport_set.request.json`, `73-viewport_set.response.json`) moves the game picture for the
`hello`s and `subscribe`s that follow; and the daemon's `--session-log`, a wire log with no `frame`
lines and no run's lines. A v1.28 program sends neither.
v1.28 adds `take_over` to `lease.acquire` (see Input lease,
`70-lease_acquire.take_over.request.json`): optional, default `false`; with `true` the lease is taken
from another connection that holds it rather than refused, for a person's Take Control over a tool
(padbridge, `gamepilot ctl`). A v1.27 client never sends it.
v1.27 adds `core.motion_flow@1` (see Probe kinds, `68-subscribe.motion_flow.request.json`,
`69-frame.motion_flow.notification.json`): grid phase-correlation optical flow between consecutive
evaluated frames, returning picture-normalized displacement (`dx`, `dy`), median cell `speed`,
radial divergence `div`, peak `response`, directional `coherence`, elapsed `dt_ms`, and optional
per-cell readings `cells`. `hello` lists it. A v1.26 program never subscribes it.
v1.26 adds `keepawake.set` (see Methods, `66-keepawake_set.request.json`,
`67-keepawake_set.response.json`): the console's holder tells the daemon which keep-awake is in
force (seconds, 0 = off, and the key), the toggle's or a run's; the daemon never knows why. It needs
no lease, and a view-only backend refuses it. The holder sends it on a connection of its own, which
replay does not follow. A v1.25 program never sends it.
v1.25 adds `RStick`, the Switch's right stick click, to `submit` (`65-submit.rstick.request.json`):
SV's map switches between rotating and fixed view with it. A backend that is not the Switch refuses
it as it does `Home`. A v1.24 program never names it.
v1.24 adds `core.gray_pixels@1` (see Probe kinds, `63-subscribe.gray_pixels.request.json`,
`64-frame.gray_pixels.notification.json`): a box's pixels as 8-bit grayscale in game pixels, so a
program can cut a template from what the console shows. `hello` lists it. A v1.23 program never
subscribes it.
v1.23 adds `shutdown` (see Methods, `61-shutdown.request.json`, `62-shutdown.response.json`):
the daemon releases every button and ends, answering `shutting_down` first; its holder's way to
stop it on every platform. A v1.22 program never sends it.
v1.22 adds `watch.counters` from the program (see Watch page,
`60-watch_counters.notification.json`): a list of `{label, value}` pairs shown in a live Counters
card on the watch page and saved as `watch_counters.json` in the run folder. A v1.21 program never
sends it.
v1.21 adds `core.template_ncc@1` (grayscale zero-mean normalized cross-correlation,
`56-subscribe.template_ncc.request.json`, `57-frame.template_ncc.notification.json`), per-gap `gap`
notifications when `seq` skips while an `every` probe is subscribed (`58-gap.notification.json`),
and optional `start_at_t_ms` on `submit` to schedule a batch at an absolute time on the daemon clock
(`59-submit.start_at.request.json`). A v1.20 program never subscribes `core.template_ncc@1`, never
sends `start_at_t_ms`, and only receives `gap` when frames are dropped under `delivery: "every"`.
v1.20 adds `skip_seams` to `core.template_match@1` with `ink` (optional, default `false`;
`55-subscribe.skip_seams.request.json`): `true` leaves the scaled template mask's seam pixels out of
the score (see Probe kinds), for text read on the Switch's 6.5x GBA picture. A v1.19 program never
sends it, and its scores are unchanged.
v1.19 adds `backend.reset` (see Methods): mGBA's power switch, answered like `backend.load_state`
(`53-reset.request.json`, `54-reset.response.json`), for the FRLG RNG programs' hard reset. A
v1.18 program never sends it.
v1.18 adds `LStick`, the Switch's left stick click, to `submit` (`52-submit.lstick.request.json`):
the Switch keyboard's Shift, which PLZA's new game presses before a capital letter of the name. A
backend that is not the Switch refuses it as it does `Home`. A v1.17 program never names it.
v1.17 adds the Switch's `Plus` and `Minus` to `submit` (`51-submit.plus.request.json`), the
Switch's own names for those buttons, which a Switch-native game's program uses (PLZA's cutscene
skip holds Plus); a backend that is not the Switch refuses them as it does `Home`. `Start` and
`Select` stay the GBA's names: the Switch backend still presses them as Plus and Minus, as the
Switch's GBA app maps them. A v1.16 program never names `Plus` or `Minus`.
v1.16 adds the Switch's `ZR` to `submit`, for PLZA's ball throw (ZL and ZR held to aim); a backend
that is not the Switch refuses it as it does `ZL`. A v1.15 program never names it.
v1.15 adds `masked` to `core.find@1` (optional, default `false`): `true` scores each blob's box
with the pixels outside its filter's range black, as the fork's `filter_by_mask` before
MoveEffectivenessSymbol's match. v1.15 also adds `then` to `cancel`: the queued commands are dropped
with no release and the batch given runs in their place (on the Switch, the board's replace-on-next:
the running input lasts until the new one starts), as the fork's command dispatched over a running
one, so ZL held to read the move symbols stays held through the move
(`48-cancel.then.request.json`). A v1.14 program never sends either.
v1.14 adds the Switch's `ZL` to `submit` (see Methods), for PLZA's lock-on in battle; a backend that
is not the Switch refuses it as it does `Home`. A v1.13 program never names it.
v1.2 makes the daemon own where the game picture sits in the frame: `hello` gives the `viewport` and
the `game_size`, probe boxes and template placements are relative to the picture, templates are in game
pixels, and `core.color_count@1` is new.
`hello` still says `protocol: 1`: both sides ship from this repo at one commit, so there is no older
peer to tell apart, and on the only backend so far (mGBA, viewport = whole frame, game size = frame
size) every v1.1 message means the same in v1.2.

## Transport

- TCP on `127.0.0.1`, default port 47900 (`--port`). Up to 16 clients at a time; one more gets an
  error (-32600) and is closed. Each connection has its own probes, templates, point maps and
  frames, and every method is served to every connection except input, which needs the input lease
  (below).
  When a client disconnects, the daemon drops its probes, templates and point maps, and its
  queued commands when it held the lease.
- One JSON object per line, LF-terminated, UTF-8, no embedded newlines.
- Requests have an `id`; the daemon answers each with exactly one `result` or `error`.
  Notifications (`frame`, `gap`, `batch_done`, `stop`; `watch.plan`, `watch.log`, `watch.run`,
  `watch.counters` and `watch.boxes` from the client)
  have no `id`.
- Responses do not name their method: JSON-RPC 2.0 ties a response to its request by `id`, and the
  client already holds each pending request by id, so a method name in the result would only repeat
  it (and could disagree with it).

## Clock and frames

- `seq`: frame number from the backend. On mGBA it is the emulator frame (`emu:currentFrame()`).
  It only grows, except across `backend.load_state` and `backend.reset`, whose replies give the new
  `seq` (after a reset mGBA counts from 0 again).
- `load`: how many `backend.load_state` and `backend.reset` calls have succeeded since the daemon
  started (0 before the first). Every `frame` carries the `load` it was taken under, and the `backend.load_state` reply gives
  the new one. A client ignores frames whose `load` is older than the last reply's: they were in flight
  before the load and show another state.
- `t_ms`: milliseconds (float) since the daemon started. On a live backend (the Switch) and in
  `status`, the lease and the wire log's own `t_ms` it is the daemon's monotonic clock. On a lockstep
  backend (mGBA), `frame` and `batch_done` carry game time: the daemon clock when it started plus
  the frames stepped since, at the backend's `frame_rate`. The daemon steps the emulator at
  `--speed` times that rate (1 by default), so game time runs that many times as fast as the daemon
  clock, and stops while the emulator does. A client times its waits and timeouts on `frame` `t_ms`
  and so means game time at every speed; presses and `wait_ms` are frames already (below).

## Methods

| Method | Params | Result |
|---|---|---|
| `hello` | `protocol` (must be 1), `client`, optional `run` {`folder`, `checkpoint`, `record`} (v1.29, see Run records) | `protocol`, `daemon`, `backend` {`kind`, `game_code`, `frame_rate`, `width`, `height`, `viewport`, `game_size`}, `probe_kinds`, `watch_notes` (v1.35, may be missing) |
| `backend.load_state` | `path` (a save state file; the daemon passes it to the backend unread) | `seq` after loading, the new `load` |
| `backend.reset` | {} | `seq` after the reset, the new `load`: the machine restarts as from its power switch and boots from its cartridge save, held at its first frame until the next `submit` (or `cancel`), so that batch starts on the reset's frame (mGBA: the core's reset) |
| `probe.upload_template` | `png`: a PNG file, base64 | `template`: the lowercase hex SHA-256 of the PNG bytes |
| `probe.upload_point_map` (v1.33) | `points`: n x 3 little-endian float32 (x, y, z of each point, in the map's own axes and units), base64; `descriptors`: n x 128 bytes, each point's SIFT descriptor, base64 | `map`: the lowercase hex SHA-256 of the points' bytes followed by the descriptors'. No point, another length or a coordinate that is not finite is -32602 |
| `subscribe` | `probes`: list of {`id`, `kind`, `box`, `delivery`, and `template` (and optionally `ink`, and with it `skip_seams`) for `core.template_match@1`, `template` for `core.template_ncc@1`, `min` and `max` for `core.color_count@1`, `test` for `core.line_shares@1`, `filters`, `min_area` and the optional `max_area`, `min_size`, `max_size`, `margin`, `template`, `shape`, `masked`, `space`, `ground` for `core.find@1`} | `subscribed`: ids |
| `unsubscribe` | `ids`: probe ids | `unsubscribed`: the ids that were subscribed, now removed (others are ignored) |
| `submit` | `batch_id`, optional `start_at_t_ms` (>= 0, absolute time on the daemon clock), `commands`: list of {`press`: buttons, optional `left_stick` and `right_stick`, `hold_ms`, `cooldown_ms`} or {`wait_ms`} | `batch_id`, `start_seq` |
| `cancel` | {} or {`then`: {`batch_id`, `commands`}} | `released_seq`: drops queued commands and releases all buttons; with `then` (v1.15), releases none and runs that batch in their place, its `batch_done` as a submit's |
| `status` | {} | `t_ms`, `backend` (its `kind`), `client` (the lease holder's `hello` name, else the oldest connection's, or `null`), `clients` (connections now), `lease` (below, or `null`), `fidelity`, `threads`, `ring`, `gaps` (below) |
| `lease.acquire` | `owner` (a label for people), optional `ttl_ms` (default 60000), optional `take_over` (v1.28) | `lease` {`owner`, `client`, `held_ms`, `ttl_ms`} |
| `lease.release` | {} | `released`: whether this connection held it |
| `shutdown` | {} | `shutting_down`: `true`; then every button is released and the daemon ends (v1.23) |
| `keepawake.set` | `seconds` (0..86400; 0 = off), `key` (a button, or `RStickNudge`) | `seconds`, `key`: the setting in force from now; the idle window starts again (v1.26) |
| `viewport.set` | `viewport`: `nso-gba`, `native` or `x,y,w,h` (as the daemon's `--viewport`) | `viewport`, `game_size`: the picture from now, for the `hello`s and `subscribe`s that follow; probes already subscribed keep theirs. No lease; only the Switch takes it (v1.29) |

- `width`, `height`: the frame's size in pixels. `viewport` {`x`, `y`, `w`, `h`}: where the game
  picture sits in the frame, normalized to the frame. `game_size` {`width`, `height`}: the picture's
  native size in game pixels (240x160 on the GBA). On mGBA the frame is the picture (viewport 0, 0,
  1, 1); a capture card frame has it inside side bars (a Switch backend will take it from a daemon
  flag, by default the fork's FRLG `GAME_BOX`).
- `box` is normalized to the game picture: `x`, `y`, `w`, `h` in 0..1 of the viewport. The daemon
  maps it onto the frame, so a reader's boxes are the same on every backend.
- `template`: the hash `probe.upload_template` returned on this connection; an unknown hash is
  -32602. Uploads last until the client disconnects. Uploading the same bytes again returns the same
  hash, so a client keeps its own bytes-to-hash table per connection and uploads each template once.
  Uploading is its own method rather than a field of `subscribe` so that the daemon computes the hash
  (CoreLib's SHA-256) and the client needs no hash code, and so a subscribe stays small.
- `delivery`: `every` (one result per frame, a gap is an error) or `latest`.
- A probe stays subscribed until `unsubscribe` names it or the client disconnects; subscribing its id
  again replaces it. Each probe costs time on every frame, so a reader unsubscribes the probes it no
  longer reads.
- Buttons (GBA): `A`, `B`, `Select`, `Start`, `Right`, `Left`, `Up`, `Down`, `R`, `L`.
  The Switch only: `Home`, `X`, `Y`, `ZL`, `ZR`, `Plus`, `Minus`, `LStick` and `RStick` (the sticks'
  clicks) (`42-submit.home.request.json`, `51-submit.plus.request.json`,
  `52-submit.lstick.request.json`, `65-submit.rstick.request.json`);
  on the Switch, `Start` and `Select` press Plus and Minus. A press of one on another
  backend is refused, as a whole batch, with -32602 and `data` {`backend`, `button`}: mGBA and the
  view backend have no such button (the view backend refuses every input anyway, -32002).
- Sticks (the Switch only, `44-submit.sticks.request.json`): `left_stick` and `right_stick` are each
  `[x, y]`, numbers in -1..1, as CoreLib's `JoystickPosition`: +x is right, +y is up, `[0, 0]`
  centred; a value outside -1..1 is -32602. A stick left out is centred. A press tilts its sticks
  for `hold_ms` together with its buttons, and its cooldown centres them and releases the buttons;
  `press` may then be empty (`[]`), a tilt alone. A cooldown of 0 chains the next press straight
  on, as the C++'s release 0 does: a run is B with the left stick, then the next heading with B.
  The daemon turns a tilt into the Pro Controller's report as the C++ does (`encode_joystick`,
  `daemon/src/switch_controller.h`): a tilt inside the unit circle is scaled onto the range the
  console registers, one on or past it is pushed out to full. Headings in degrees and how fast to
  run are the game's, not the wire's.
  mGBA refuses a press that names a stick, as a whole batch, with -32602 and `data` {`backend`,
  `stick`} (the first one named): the GBA has no stick, and a press that silently dropped its tilt
  would report a walk that never happened. The view backend refuses every input (-32002).
- Batches run in order, one after another. With `start_at_t_ms` (v1.21, a number >= 0), the batch
  starts no earlier than `start_at_t_ms` on the daemon clock (after any queued batches, or
  immediately if `start_at_t_ms` has already passed). On a lockstep backend times are rounded to
  whole frames.
- `backend.load_state` and `backend.reset` also drop queued commands and release all buttons, as
  `cancel` does;
  queued batches then get no `batch_done`.

`status` (`29-status.response.json`):

- `threads`: one heartbeat per daemon thread, {`name`, `seq`, `t_ms`}: the last frame it handled and
  when it last showed life. mGBA has one thread, `server` (it steps and probes each frame). The Switch
  has `capture` (`seq`, `t_ms`: the last frame captured) and `server` (`seq`: the last frame probed,
  `t_ms`: its last loop pass, at least every 50 ms). A thread whose `t_ms` is far behind the reply's
  `t_ms` is stuck; the daemon reports and the reader judges (`gamepilot status` states its limits).
- `ring` {`depth`, `capacity`}: frames captured and not yet probed (0, 0 on mGBA).
- `gaps` {`count`, `frames`}: jumps in `seq` the server saw because the ring was full, and the frames
  lost in them.
- `fidelity`: `full` while an `every` probe is subscribed, else `latest`. Thread priority does not
  follow it yet.

## Input lease

`submit`, `cancel`, `backend.load_state` and `backend.reset` need the input lease; everything else (status,
subscribe and frames, templates, point maps, saves) needs none, so any number of clients
watch while one drives (`daemon/src/input_lease.h`).

- A connection takes the free lease with `lease.acquire` (`35`, `36`) or implicitly with its first
  input, owned then by its `hello` name with the default ttl. Every input and every
  `lease.acquire` by the holder renews it; an acquire also sets a new owner and ttl.
- Input or an acquire from anyone else gets error -32004 `input lease held by OWNER`, whose `data`
  is the lease: `owner`, `client` (the holder's `hello` name), `held_ms` (since it took it),
  `ttl_ms` (`39-error.lease_held.response.json`).
- An acquire with `take_over: true` (v1.28, `70`) is never refused: it takes the lease from its
  holder, whose queued commands are dropped and buttons released, and whose next input gets -32004
  naming the new owner. The hub's Drive by Hand sends it; programs never do.
- The lease ends when its connection disconnects (its queued commands are dropped and buttons
  released), sends `lease.release` (`37`, `38`; queued commands run on), or sends no input for
  `ttl_ms`. Batches still queued or running count as input, so a program's long batch keeps it.
- Keep-awake never presses while a lease is held.
- `stop` (watch page) goes to every client; `batch_done` only to the one that submitted it.
- A `backend.save_frame` marks the recording's failure only from the holder, or with no holder.

## Live backends

The `switch` backend (`hello` `backend.kind`) is live: the capture card is not paused. `seq` counts
captured frames from 1, and `t_ms` of a `frame` is when the frame was captured. Commands are timed in
wall time: a batch starts when submitted (or when the queued ones end), each press and wait runs for
its milliseconds as given, without rounding to frames, and `start_seq` is the last frame captured
when it was submitted. `backend.load_state`, `backend.save_state` and `backend.reset` answer -32002 (a console has
no save states, and its hard reset is closing and starting the game from HOME). The game picture sits inside the frame (`viewport`, by default the fork's FRLG
`GAME_BOX`); GBA buttons map to the Switch's GBA app: Start is Plus, Select is Minus; `Home`, `X`
and `Y` are the controller's own, and so are `left_stick` and `right_stick`.

The `view` backend is live too, and view-only: its frames come from a picture another program owns
(an app's window), cropped to the video, so `viewport` is the whole frame and `game_size` the
frame's size. It takes no input: `submit`, `cancel`, `backend.load_state`, `backend.reset` and `lease.acquire` answer
-32002 with `data` {`backend`, `method`} (`41-error.view_only.response.json`); reads, probes and
`status` work as on any backend. No new message: a client that never drives one needs no change.

## Notifications

- `frame`: `seq`, `load`, `t_ms`, `probes` {id: result}. One per frame while any probe is subscribed,
  also when `probes` is empty.
  `probes` holds only the results that changed since this client's previous frame
  (`23-frame.changed_only.notification.json`): a result is left out when its JSON, as sent (rounded as
  below), equals the last one sent for that probe id. The first frame after a `subscribe`, a
  successful `backend.load_state` or a new connection carries every subscribed probe's result, so a
  reader starting at one of those points needs no earlier frame. A re-subscribed id is always sent
  again (every `subscribe` starts over), and an unsubscribed id is forgotten.
  The client keeps the latest result per probe id and reads from that; both deliveries get the same
  frames, since an unchanged result is still that frame's result.
  Results are compared after the daemon's rounding: means and stddevs to 0.01, `fraction` and
  `score` to 1e-6, `x` and `y` to 1e-5. A deterministic backend (mGBA) gives the same pixels the same
  numbers, so a still screen sends nothing; the rounding is not coarsened for this, because a probe
  whose numbers change does so because its pixels did.
- `gap`: `from_seq`, `to_seq`, `from_t_ms`, `to_t_ms` (`58-gap.notification.json`, v1.21). Sent
  immediately before the next `frame` when frame sequence numbers skip while the client has at least
  one `delivery: "every"` probe subscribed: `from_seq..to_seq` (inclusive) are the missed sequence
  numbers, `from_t_ms` is the capture time of the last frame before the gap, and `to_t_ms` is the
  capture time of the first frame after it.
- `batch_done`: `batch_id`, `seq`, `t_ms` once the batch's last command (including its cooldown) ended.
- `stop`: `reason` (`32-stop.notification.json`). Someone pressed Stop on the watch page. The daemon
  has already dropped the queued commands and released every button (as `cancel` does; queued
  batches get no `batch_done`). The program ends at its next wait and may still make requests on its
  way out (save the failure frame and state, unsubscribe).

## Watch page

The program tells the daemon what only it knows, for the daemon's watch page
(`docs/design/Watch-Page.md`). Both are notifications from the client (no `id`, no answer), and the
daemon keeps them out of the wire log; without a watch page it drops them.

- `watch.plan`: `checkpoint`, `events`: list of {`id`, `state`, `detail`, `started_ms`?,
  `ended_ms`?} (`30-watch_plan.notification.json`). Every event of the running checkpoint, each time
  one changes. `state` is `pending`, `current`, `done`, `failed` or `skipped`; `detail` is a
  failure's reason, the flag a skip held on, or empty. `started_ms` is when the event last started
  and `ended_ms` when it ended, Unix time in milliseconds, each present once known: a pending event
  has neither, the current one only `started_ms`, a skipped one both, equal (it took no time). The
  page shows each finished event's time, the current one's so far and the checkpoint's total.
- `watch.log`: `line` (`31-watch_log.notification.json`): one story log line.
- `watch.run`: `mode`, `trial`, `trials`, `passes`, `fails`, `started_ms`, `checkpoints`: list of
  {`id`, `state`, `elapsed_ms`} (`33-watch_run.notification.json`). The chain the program runs
  (`gamepilot run --from --to`), sent at the start and the end of each run. `state` is
  `pending`, `current`, `passed`, `failed` or `skipped` (not run because an earlier one failed);
  `elapsed_ms` is the time spent on that checkpoint over all its runs, up to the message for the
  current one. `mode` is `testing` or `verification`; `trial` is the current checkpoint's run (1-based)
  out of the `trials` its policy allows, `passes` and `fails` its runs so far. `started_ms` is when the
  chain started, Unix time in milliseconds. The daemon keeps the latest, like the plan. Each run
  has its own daemon, so the program sends it again at every run's start.

- `watch.counters`: `items`: list of {`label`, `value`, optional `until_ms`}
  (`60-watch_counters.notification.json`). Live key-value counters a program
  chooses to display on the watch page (e.g. cycles, digs, encounters,
  collected items, countdowns). When `until_ms` (Unix time in milliseconds) is
  present on an item, the live watch page ticks the remaining time down every
  second while finished run records show the static `value`. Sent whole on each
  update; the daemon keeps the latest for new viewers and writes it to
  `watch_counters.json` in the run folder.
- `watch.boxes` (v1.35): `hold_ms`, `items`: list of {`label`, `box`, `marked`}
  (`84-watch_boxes.notification.json`). What the program sees, drawn over the live frame: each
  message replaces the last one's boxes, and the page drops them `hold_ms` after they came. `box` is
  in fractions of the captured frame, not of the game picture; `marked` is the one the program is
  acting on. Only the pages open at that moment get it: it is not kept and not in the run folder.
  Sent only when `hello`'s `watch_notes` lists `boxes`.

## Probe kinds

Every probe result names its kind (`kind`, as subscribed) next to the fields below, so a client
decodes it by kind, not by shape.

| Kind | Result |
|---|---|
| `core.color_stats@1` | `mean` [r, g, b], `stddev` [r, g, b] over the box, 0..255 |
| `core.template_match@1` | `score`, `x`, `y`: the best placement of the template inside the box |
| `core.template_ncc@1` | `score`, `x`, `y`: best grayscale normalized cross-correlation (-1..1, higher is better) and placement inside the box |
| `core.color_count@1` | `fraction`, `mean` [r, g, b] or `null`: the box's pixels inside a color range |
| `core.line_shares@1` | `rows`, `columns`: the share of each row's and each column's pixels passing a test |
| `core.gray_pixels@1` | `width`, `height`, `pixels`: the box's pixels in game pixels as 8-bit grayscale, row by row, base64 |
| `core.motion_flow@1` | `dx`, `dy`, `speed`, `div`, `response`, `coherence`, `dt_ms`, optional `cells`: grid phase-correlation optical flow |
| `core.pixel_shifts@1` | `seq`, `t_ms`, `dt_ms`, `cols`, `rows`, `dx`, `dy`, `miss`: how far each point of a grid moved between two pictures |
| `core.find@1` | `blobs`: list of {`filter`, `x`, `y`, `w`, `h`, `fill`, and `stray`, `score`, `overlap`, `ground` when asked} |

`core.template_match@1` takes the template in game pixels (a GBA tile is 8x8 whatever the capture).
The daemon scales it to the frame by the viewport's pixels per game pixel (each axis: viewport size in
frame pixels over `game_size`), then slides it over every placement fully inside the box (which must
be at least the scaled template's size, else subscribe fails with -32602). Scaling uses OpenCV
`INTER_AREA`: at scale 1 (mGBA) the template is used as uploaded, and at a whole scale (a 2x capture)
each game pixel becomes a block, as with nearest neighbour; at a fractional scale (6.5x for the
Switch's 1080p picture) nearest neighbour would push every seam between two game pixels to one side,
while `INTER_AREA` blends the one frame pixel a seam crosses by how much of it each game pixel covers,
which is what a scaled capture shows there; and it averages, not samples, when a capture is smaller
than the game.

`score` is the mean squared difference per pixel and channel at the best placement, divided by 255²:
0 for identical pixels, 1 when every channel is as far off as it can be (OpenCV `TM_SQDIFF` /
(w·h·3·255²)). Lower is better; there is no threshold in the daemon. `x`, `y` are the top-left corner
of that placement, normalized to the game picture. The PNG is read as 8-bit RGB; an alpha channel is
ignored. Plain `TM_SQDIFF_NORMED` is not used: it divides by the template's energy, so a flat dark
template (a black text box) scores 1 on an exact match.

`ink` {`min`, `max`}, each [r, g, b] integers 0..255 with `min` <= `max` per channel, makes the probe
compare masks instead of colors: the daemon replaces the template (in game pixels, before scaling) and
the box by their masks, 255 where every channel lies in `min`..`max` (both ends included) and 0
elsewhere, and scores as above with one channel. With whole pixels (mGBA) `score` is then the fraction
of the template's pixels whose mask differs; at a fractional scale a seam pixel of the scaled mask is
between 0 and 255 and counts by its squared difference. A text reader sets `ink` to the range of its
text color, so the same drawn word matches gray, blue or shaded text on any background.
`ink` is an option rather than a kind of its own because the result, its fields and the score's formula
stay the same; only the pixels compared change.

`skip_seams` (a boolean, default `false`, only with `ink`, else -32602) leaves those seam pixels out:
the score is then the squared differences of the scaled mask's whole pixels (0 or 255) over their
count. The box's mask is binary, so a seam pixel (a blend near 128) costs about 1/4 of a pixel
whatever the frame shows there: on the Switch's GBA picture every other edge between two game pixels
is a seam, and a line of text scores about 0.01 against its own drawing, as much as one letter
changed. With whole pixels only (mGBA, or a whole scale) nothing is left out and the
score is the same either way; a template with no whole pixel left is refused (-32602).

`core.template_ncc@1` (v1.21) takes `template` in game pixels, converts both the template and the
box to grayscale, scales the template to the frame with `INTER_AREA` (as `core.template_match@1`
does), and slides it over every placement fully inside the box using OpenCV `TM_CCOEFF_NORMED`
(zero-mean normalized cross-correlation). `score` is the best correlation in `-1..1` (higher is
better; 0 when variance is zero), rounded to 1e-6; `x`, `y` are the top-left corner of that
placement normalized to the game picture, rounded to 1e-5. `ink` and `skip_seams` are not accepted
(-32602).

`core.gray_pixels@1` (v1.24) takes no settings. The daemon resizes the box's frame pixels to game
pixels with `INTER_AREA` (unchanged at one frame pixel per game pixel, the native Switch viewport),
converts them to grayscale with OpenCV `BGR2GRAY` (0.299 R + 0.587 G + 0.114 B), and sends `width` x
`height` bytes, row by row from the top-left, as padded standard base64 in `pixels`. A crop of them,
uploaded as a PNG, is a template in game pixels like any other. Every frame carries the whole box
when it changed (one byte per game pixel, a third more in base64), so a client keeps the box small
and subscribes it only while it needs the pixels. It has no threshold: the program decides what the
pixels mean.

`core.motion_flow@1` (v1.27) measures apparent image-plane motion over the box between consecutive
evaluated frames using a Hann-windowed `cv::phaseCorrelate` on a `grid` of cells. Optional settings
(with defaults): `scale` (float in `(0, 1]`, default `0.25`), `grid` (`{cols, rows}` integers in
`1..4`, default `{2, 2}`), `min_dt_ms` (finite float `>= 0`, default `0.0`), and `include_cells`
(boolean, default `false`); each scaled cell must be at least `16 x 16` pixels at subscribe time,
else -32602. When `min_dt_ms > 0` and less than `min_dt_ms` has elapsed since the previous
evaluated frame, the probe is skipped and omitted from that frame's `probes` map. On the first
frame after `subscribe`, `backend.load_state`, `backend.reset`, or a frame-size change, it emits a
warm-up reading (`dt_ms: 0.0`, `response: 0.0`, all flow fields `0.0`). On subsequent evaluated
frames, `dx` and `dy` are the medians of per-cell picture-normalized displacements (`dx > 0` right,
`dy > 0` down), `speed` is the median of per-cell magnitudes, `div` is the radial divergence across
grid halves, `response` is the median peak correlation in `0..1`, `coherence` is directional
agreement in `0..1`, and `dt_ms` is the elapsed time in milliseconds; when `include_cells` is
`true`, `cells` lists each cell's `{dx, dy, response}` in row-major order. Flow fields are rounded
to 1e-5 and `dt_ms` to 1e-3; v1.4 changed-only delivery compares `core.motion_flow@1` results
without `dt_ms` so frozen frames deduplicate under live clock jitter.

`core.keyframe_match@1` (v1.31) matches the game picture against reference pictures (key frames of
a place): `references`, 1..8 `probe.upload_template` hashes of whole game pictures. The picture and
every reference are resized to `work_width` (an integer in 64..1920, default 640; height by the
picture's aspect) and converted to grayscale; SIFT (`features` per image, default 1500) finds
features inside the probe's `box` less each box in `exclude` (picture-relative boxes, default none:
the player, the minimap), in the frame and in every reference alike. Each reference's matches pass
Lowe's ratio test (`ratio` in (0, 1), default 0.75), and `cv::estimateAffinePartial2D` with RANSAC
(`ransac_px`, the reprojection threshold in work pixels, default 6) fits a similarity from frame to
reference. `min_dt_ms` (default 0) skips frames as for `core.motion_flow@1` (omitted from
`probes`). The result's `hits` has one entry per reference, in order: `inliers` (an integer),
`dx` and `dy` (where the frame's centre lands in the reference, less the reference's centre, as a
share of the picture's width and height, rounded to 1e-5), `scale` (frame to reference, above 1
when the reference was taken nearer, rounded to 1e-4) and `rot` (degrees, rounded to 1e-2); all
zero when no similarity fits. An unknown reference hash is -32602 at subscribe time. It has no
threshold: the program decides from the inliers and the pose whether the frame is at the place.

`core.ocr@1` (v1.38) gives the text of the one line in `box`, read by the PaddleOCR recognition model
the daemon was started with (`--ocr-model DIR`, a folder with `rec.onnx` and `dict.txt`; without one
it is -32602 at subscribe time). `invert` (default false) reads the negative, for light text on a
coloured ground. `text` is UTF-8, empty when the model sees none, and `confidence` the mean
probability of its characters (rounded to 1e-4, 0 for no text). Keep the box close to the line: other
text or a picture in it is read too. It is read beside the frame loop, so `seq`, `t_ms` and
`min_dt_ms` are as for `core.camera_place@1`. The daemon knows no words: the program matches the text
against those it expects.

`core.camera_place@1` (v1.34) gives where the camera that took the picture stands in maps of 3D
points: `maps`, 1..8 `probe.upload_point_map` hashes (an unknown one is -32602 at subscribe time).
The picture is resized to `work_width` (an integer in 64..1920, default 640; height by its aspect),
made gray and evened with CLAHE (`clahe`, the clip limit, default 3.5, on 8 x 8 tiles); SIFT
(`features`, default 2500; `contrast`, default 0.008; `edge`, default 15) finds features inside `box`
less the `exclude` boxes, once for all maps. `focal` (required) is the focal length as a share of the
picture's width; the picture's centre is the lens's. For each map, matches that pass Lowe's ratio
test (`ratio` in (0, 1), default 0.85) give a first camera by RANSAC (`ransac_px`, default 8 work
pixels), and each radius of `guide_px` (1..8 numbers, default [14, 7, 4]) then fits a camera without
roll to the features found that near to where the camera before shows each point, with a descriptor
nearer than `guide_distance` (default 330). The same picture and maps always give the same answer.

The daemon works on it beside the frame loop, on one picture at a time: a result comes with a later
frame and names its own picture by `seq` and `t_ms`, pictures that come meanwhile are not read, and
`min_dt_ms` (default 0) is the least time between two that are. Every picture read is sent, also
when it gives the numbers of the one before. `hits` has one entry per map, in order, `null` where no
camera fits: also with fewer than 8 matches, and from the map on at which an error ends the read
(the daemon logs it). Points nearer to the camera than 0.15 of the map's units are ignored, so
choose a unit in which that is close by.

- `x`, `y`, `z` (rounded to 1e-4), `yaw` and `tilt` (degrees, 1e-3): the camera, not the player, in
  the map's own axes and units: `x` right, `y` down, `z` ahead. `yaw` is positive to the right (0
  looks along the map's `z`, 90 along its `x`), `tilt` positive down. The place is never in the axes
  of the camera that took the picture.
- `inliers`: points seen within `inlier_px` (default 3 work pixels) of where this camera shows them.
- `matched`: how many of the first matches the first camera explained, and `rival`: the most that
  another camera explains among those this one does not (a look-alike place). `roll` (degrees, 1e-3):
  how far the first camera was rolled, 0 for a camera that never rolls.
- `sd`: standard deviations of [`x`, `y`, `z`, `yaw`, `tilt`] (1e-5) from the matches' scatter. The
  map's own error is not in them, and they can be far too small when only far scenery is in view
  (seen: a place 0.55 off with 0.09 reported). Never trust a place on `sd` alone: look at `inliers`
  and at whether the maps agree too.

It has no threshold: the program decides from these numbers, and from whether the maps agree,
whether to believe a place.

`core.upright_quads@1` (v1.37) finds four-sided figures with upright sides (walls, signs, doors) near
a line. GamePilot's own. Lengths and places are in game pixels of the picture. `line` is one or more
points [x, y], `x` ascending: straight between them, level beyond the ends. The search covers `box`
from `above` over the line to `below` under it (both >= 0), on the picture resized to `scale`
(0 < `scale` <= 1) and smoothed by a 3 x 3 median. At every level from 255 down to `first_level` in
steps of `level_step` (integers 1..255, counted from `first_level`), each 4-connected region of pixels
whose darkest channel is at least the level is fitted by a quad when it is at least `min_height` high
(> 0). All of these are required, and one missing or out of range is -32602. `quads` lists the quads,
the palest level first; one figure can come at several levels.

Left out, counted in the resized picture: a region under 5 columns wide, one that reaches into the 2
columns at either side of `box`, one that reaches the search's bottom in any column, and one whose
quad's top is within 4 rows of the search's highest row, or within 1 row of the search's top in the
column under its middle. Where the line jumps, the search's top may cut a figure in other columns.

The daemon searches in its frame loop. Levels, `scale` and the searched area set the cost: about 10 ms
for 18 levels of 350 rows of a 1920x1080 picture at `scale` 2/3, 0.25 to 0.55 s at 255 levels of the
whole picture at `scale` 1 with no limit on height and fit.

- `left`, `right`: the upright sides, the medians of the region's row ends. `top`, `bottom`: [at the
  left side, at the right side]. All rounded to 1e-3.
- `level`: the region's. `fit`: the region with its holes filled against the quad, pixels in both over
  pixels in either (1e-6); below `min_fit` (0..1) the quad is not reported.
- `over` (optional: a list of ranges as `core.find@1`'s `filters`, read by the optional `space` as
  there; an empty one is -32602): `over`, the share of those colours in the quad's own height right
  above its top (1e-6). What a figure hides is not above it: the ground above a wall says it is no wall.

`core.pixel_shifts@1` (v1.39) finds how far each part of the picture moved between two pictures: a
dense optical flow, read on a grid. GamePilot's own. `box` must be the whole picture (else -32602).
Both pictures are taken in gray at `work_width` (integer 64..640, default 320) by the picture's
aspect, and all lengths are in the pixels of that size. The grid has a point every `step` pixels
(integer 2..32, default 4), the first at half a step, rounded down, from the left and from the top.
A picture under 12 pixels high at that size, or too low for one row of the grid, is refused (-32602).

Ground that passes close under the camera moves too far for the flow alone. `planes` (optional, up to
8) names flat grounds it may be: `up`, the plane's normal towards the camera (a unit vector, within
0.01), and `move_per_s`, the camera's way in its heights above the plane, both [x, y, z] in the
camera's axes: `x` right, `y` down, `z` ahead. The flow is found again round the shift each plane
would show, and the shift with the least `miss` is given. `focal` (required, > 0) is the focal length
as a share of the picture's width.

The daemon works on it beside the frame loop, on one pair of pictures at a time: a result comes with
a later frame. Pictures that come meanwhile are not read, nor those less than `min_dt_ms` (default 0)
after the last one taken, nor one of the same moment. Each picture taken is compared with the one taken before it, so the first
gives no result, nor does the first after a loaded state.

- `seq`, `t_ms`: the newer picture. `dt_ms`: from the older one to it.
- `cols`, `rows`: the grid's size.
- `dx`, `dy`: for each point of the newer picture, where it lay in the older one less where it is.
  Row by row in 1/16 pixels, base64 of little-endian signed 16-bit integers.
- `miss`: how far from the point the way there and back ends, in 1/16 pixels, base64 of unsigned
  bytes: 255 for 15.94 pixels or more, and for a shift that leads out of the picture.

It has no threshold: the program decides from `miss` which shifts to believe.

`core.color_count@1` takes `min` and `max`, [r, g, b] integers 0..255 with `min` <= `max` per
channel (else -32602), and counts the box's pixels whose every channel lies in `min`..`max`, both
ends included. `fraction` is that count over the box's pixel count (0..1). `mean` is the per-channel
mean of those pixels, 0..255, and `null` (present, not omitted) when no pixel is in range, so every
result has the same fields. Like the other kinds it has no threshold: the reader decides from the
numbers (the fork's advance arrow: `mean` red far above green and blue).

`core.line_shares@1` takes `test`, a non-empty list of comparisons {`weights`: [r, g, b] integers,
`op`: `>`, `>=`, `<` or `<=`, `value`: an integer}; a pixel passes when every comparison
`weights[0]·r + weights[1]·g + weights[2]·b op value` holds (else -32602 for a bad one). `rows` holds
one share per frame row of the box, top to bottom (the pixels passing over the row's width), and
`columns` one per frame column, left to right; both rounded to 1e-6. These are the fork's PLZA
PixelShares tests (`PokemonLZA_PixelShares.cpp`, `PokemonLZA_ControlsHintDetector.cpp`), which compare
channels with each other (sky blue is b > 200, g > 160 and b > r + 60), so no `min`..`max` range can
say them. The fork slides each such box over a range of offsets one line at a time; one probe over
the whole range gives the share of every offset's box as the mean of its rows (a vertical slide) or
columns (a horizontal one), and the reader does the search and keeps the thresholds. Rows and columns
are frame pixels: at 1x (mGBA, the native Switch viewport) they are game pixels.

`core.find@1` runs a fixed pipeline over the box: per range of `filters` (a non-empty list of
{`min`, `max`}, each [r, g, b] as for `core.color_count@1`) a mask of the pixels in it, then its
4-connected blobs (the fork's waterfill fills left, right, up and down), then a size filter, then
the scores asked for. It mirrors `match_template_by_waterfill` (`CommonTools/Images/
WaterfillUtilities.cpp`) and `WaterfillTemplateMatcher` with `ExactImageMatcher`
(`CommonTools/ImageMatch/`). Sizes are in game pixels, as the fork's are in 1080p pixels:
`min_area` (at least 1) and `max_area` bound a blob's pixels, scaled to the frame by both axes' frame
pixels per game pixel and truncated, as the fork scales by the frame's height over 1080; `min_size`
and `max_size`, [w, h], bound its box, both ends included. Every blob that passes is reported, in
filter order, so a reader filters by size to keep the list short.

- `filter`: the index of the range that made the blob. `x`, `y`, `w`, `h`: its bounding box in game
  pixels of the picture (not normalized: the fork's size tests are in pixels, and a fraction would
  round a 26-pixel width to 25.99), rounded to 1e-3. `fill`: its pixels over its box's
  (`WaterfillObject::area_ratio`).
- `space` (v1.30, `"rgb"` or `"hsv"`, default `"rgb"`): with `"hsv"`, each range's `min` and `max`
  are [h, s, v] of the pixel as OpenCV's 8-bit `COLOR_BGR2HSV` gives them (h 0..179, s and v
  0..255), so one range can follow a colour through light and shade. It applies to `filters` and to
  `ground`'s; `template` and `shape` scores are of the frame's own colours either way.
- `ground` (v1.30, {`filters`, `margin`}: a non-empty list of ranges and game pixels, at least 1,
  scaled by the height and rounded): `ground`, the share of the ring around the blob's box (the box
  grown by the margin, clipped to the probe's box, less the box itself) whose pixels are in one of
  those ranges, rounded to 1e-6; 0 when clipping leaves no ring. A blob standing on the ground
  scores near 1, the same colour on a rock or a person near 0.
- `ground_under` (v1.36, a number at least 0; needs `ground`): `ground` is then the share of the
  columns of the blob's box with a ground pixel in the rows right under the box, not of the ring.
  The rows are as many as `ground`'s margin or this share of the box's height, whichever is more,
  clipped to the probe's box; 0 when clipping leaves none. Unlike in the ring, a neighbour touching
  the blob's side does not lower it.
- `open` (v1.36, [w, h] in game pixels, scaled by the width and the height and rounded, at least 1
  frame pixel): each range's mask keeps only the pixels a rectangle of that size covers while inside
  the mask (a morphological opening) before its blobs are found, so two blobs joined by a thin line
  come apart. `fill` and `stray` count the opened mask.
- `margin` (game pixels, scaled by the height and rounded): `stray`, the filter's pixels within
  that margin around the blob's box (inside the probe's box) that are not the blob's, over the blob's
  pixels (AdvanceArrowDetector's stray share, `PokemonLZA_StoryDialogDetector.cpp`).
- `template` (a hash from `probe.upload_template`): `score`, `ExactImageMatcher::rmsd` of the blob's
  box (all its pixels, not just the blob's) against the template, rounded to 1e-3. The box is resized
  to the template's size (nearest neighbour at pixel centres, as the fork's Qt `scaled()`), the
  template's colours scaled per channel by the ratio of the box's mean to the template's over the
  template's opaque pixels (alpha 128 or more; the ratio kept in 0.85..1.15), and the score is the
  square root of the mean over those pixels of the summed squared channel differences: 0 for
  identical pixels, at most 441.7, lower is better. The template is used as uploaded, alpha
  included, at its own size: upload the fork's template already cut to its largest blob, as
  `WaterfillTemplateMatcher` cuts it. The fork's aspect and area-ratio gates are the reader's, from
  `w`, `h` and `fill`.
- `masked` (v1.15, a boolean, default `false`): with `true`, the `score` is of the blob's box with
  every pixel outside the filter's range black, as the fork's `filter_by_mask` before
  MoveEffectivenessSymbol's match.
- `shape` (a hash): `overlap`, the blob's pixels against the shape's opaque pixels (alpha 128 or
  more) sampled at the centres of the blob's box's pixels: pixels in both over pixels in either.
  AdvanceArrowDetector tests the chevron by this overlap with a V (`v_match`), a test of the blob's
  own pixels that a colour score cannot make; the reader uploads the V drawn large, and the overlap
  then equals the fork's to the shape's resolution.

There is no black-screen kind: `core.color_stats@1` gives the mean and stddev over a box, and a
reader decides "black" from those numbers (low mean, low stddev) in OCaml.

## Run records

A daemon that serves many runs (a console's session) keeps each run's records in the run's own folder
(v1.29). `hello`'s `run` names it: `folder` (an absolute path), `checkpoint` (its label) and `record`:
`frames` (the run's frames, as `--record`), `none`, or `on_input` (frames and `inputs.tsv` only while
the connection drives, as `--record-on-input`). From that `hello` until the connection closes:

- the connection's wire log lines, and the daemon's own lines (keep-awake), go to `folder/wire.jsonl`
  (opened for append) as well as to the daemon's own log, which with `--session-log` leaves out the
  run's lines; `t_ms` and `seq` go on from the daemon's, so a run's log does not start near 0, and
  replay takes its clock from the log;
- the watch notes go to `folder` (`daemon.json`, `watch_plan.json`, `watch_run.json`,
  `watch_log.jsonl`), as with `--run-folder`;
- frames are recorded to `folder/frames` by `record`, in place of the daemon's own recording.

One run at a time: a `hello` with `run` while another connection has one is refused with -32602
naming that connection. A `hello` with no `run` (a tool: `gamepilot ctl`, `status`, the hub) changes
nothing.

## Errors

| Code | Meaning |
|---|---|
| -32700 / -32600 / -32601 / -32602 | JSON-RPC parse error / invalid request / unknown method / bad params |
| -32001 | unknown probe kind (`data.kind`) |
| -32002 | backend error (`data.detail`), e.g. load failed |
| -32003 | protocol version mismatch |

## Wire log

The daemon writes every message it sends or receives, except the client's `watch.plan`,
`watch.log`, `watch.run`, `watch.counters` and `watch.boxes`, one per line (`14-wire_log.line.json`):
`dir` (`in` = from the client, `out` = to the client), `t_ms`, `conn` (the connection's number,
from 1 in the order they came), `msg` (the message as sent, so a press's sticks are on its line);
an input line also has `owner`, the lease's owner
(`40-wire_log.input_owner.line.json`). Replay reads this file and follows the program's
connection: the one of the log's first `in` line that is not a `keepawake.set` (the holder's, on a
connection of its own, may come before the program's first message). A log from before v1.9 has no `conn`.
`--session-log FILE` (v1.29) in place of `--log` writes the same lines except `frame` notifications
and a run's lines (see Run records), so a daemon that stays up for days logs tools, leases and
keep-awake, not its frames.
A `daemon` line is the daemon's own act, sent to no one: its keep-awake press, a `keepawake`
notification with the key and how long the console was idle (`34-keepawake.line.json`). Replay
skips it.
