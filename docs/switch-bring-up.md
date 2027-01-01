# Switch bring-up

The first session of GamePilot on a Switch: FireRed (the Switch release) with a post-game save
loaded, a capture card and a PABotBase2 controller board ([Getting started](getting-started.md)
sets up the hardware).

Run one step at a time, from the repo root after a daemon build, and stop at the first step that
fails. Steps 3 to 6 use `PORT` (the board's serial port) and `INDEX` (the capture card), found in
step 2.

## 1. Free the console

Only one program may drive the console. Stop any other program that holds the board or the card
(Pokémon Automation's Computer Control, an idle daemon) and quit it, so its settings are saved.

Nothing may hold the serial port afterwards:

    lsof PORT    # prints nothing

## 2. Find the devices

Find `PORT` (the board's serial device) and `INDEX` (the capture card: its index, macOS `avf:` id
or device path).
Neither step opens a device.

### macOS

With a Computer Control profile:

    GAMEPILOT_LAB_PROFILE=".../SerialPrograms/Profiles/PROFILE" gamepilot switch-devices
    swift daemon/tools/list_capture_devices.swift

`switch-devices` reads `PORT` and the card's id from the profile. Without a profile, `PORT` is the
board's `/dev/cu.usbmodem*` or `/dev/cu.usbserial*` device. The Swift tool is macOS-only
(AVFoundation) and lists every capture device with its index and id, in the order OpenCV numbers
them; a built daemon prints the same list with `daemon/build/gamepilot_daemon --list-captures`.
Neither opens a card.

On macOS pass the card as `--capture avf:ID` (for example `avf:0x110000534d2109`), not its index:
two identical cards (two MacroSilicon "USB Video") can swap indices between daemon launches, so
`--capture 1` may open the other console's card. The id is the card's USB location plus its vendor
and product ids, so it stays the same while the card stays in the same USB port; `system_profiler
SPCameraDataType` shows it as "Unique ID". The daemon looks the id up when it opens the card and
fails, listing the ids present, if the card is not there. The same value goes in `consoles.json`
(`"capture": "avf:0x110000534d2109"`); `gamepilot setup` suggests it.

### Linux

`daemon/tools/list_capture_devices.swift` is macOS-only (Apple Swift / AVFoundation — do not install
the unrelated `python3-swiftclient` package). Find the devices with standard Linux tools instead:

- **Serial port (`PORT`)**: list `/dev/serial/by-id/` (stable across reboots) or compare
  `ls /dev/ttyACM* /dev/ttyUSB*` before and after plugging in the PABotBase2 board:

      ls -l /dev/serial/by-id/
      ls /dev/ttyACM* /dev/ttyUSB*

  Pass the full `/dev/...` path to `--serial` (for example `/dev/ttyACM0` or
  `/dev/serial/by-id/usb-...`), not a USB `VID:PID` or bus/device number from `lsusb` (which fails
  with `Error = 2`). If opening the port fails with `Error = 13 (permission denied)`, add your user
  to the `dialout` group (`sudo usermod -aG dialout "$USER"`, or `uucp` on Arch) and log out and
  back in (or add a udev rule) rather than running the daemon with `sudo`.

- **Capture card (`INDEX`)**: install `v4l-utils` if needed and list V4L2 devices:

      v4l2-ctl --list-devices

  A UVC capture card typically lists two `/dev/videoN` entries (and a `/dev/mediaM` entry): pick the
  lower-numbered `/dev/videoN` node (the video stream; the higher-numbered one is metadata, and
  `/dev/media*` is not a video stream). `--capture` accepts either the `/dev/videoN` path (for
  example `/dev/video2`) or its numeric index (`2`). On Linux the daemon opens capture devices
  through V4L2 and requests `MJPG` by default so USB 2.0 cards negotiate 1080p at 60 fps instead of
  uncompressed `YUYV` at 10 fps (cards that only support `YUYV` ignore it). If opening `/dev/videoN`
  fails with a permission error, add your user to the `video` group and log back in.

### Windows

- **Serial port (`PORT`)**: open Device Manager → *Ports (COM & LPT)* and note the board's `COM`
  port (for example `COM3`).
- **Capture card (`INDEX`)**: OpenCV numbers capture devices starting at `0` (`0`, `1`, ...). Pass a
  numeric index to `--capture` and verify in step 4 that `frame.png` shows the Switch.

Pick the card by its id or USB path, not its name: several cards can share a name such as "USB
Video". With more than one console attached, check in step 4 that the frame shows FireRed.

## 3. Check the board

GamePilot drives the board as a Pro Controller. By default it checks the mode and never changes it,
so a shared console running Computer Control keeps whatever mode was set:

    daemon/build/gamepilot_daemon --backend switch --serial PORT --board-check

Expect a line such as `board PABotBase2-ESP32-S3, firmware ..., 921600 baud, mode NS1: Wired Pro
Controller`.

A board in another mode (including `None` after a fresh flash or power cycle) fails here
(`board: runs ..., not NS1: Wired Pro Controller`). Either pick `NS1: Wired Pro Controller` in
Computer Control's panel, quit it and rerun, or pass `--set-controller-mode` once to have GamePilot
switch the board to `NS1: Wired Pro Controller` for you:

    daemon/build/gamepilot_daemon --backend switch --serial PORT --board-check --set-controller-mode

After changing the mode, the board check waits up to five seconds for the Switch to see the
controller. It reports the last status if the controller is still connecting when the wait ends; if
it still reports `the console does NOT see the controller`, wait a few seconds and rerun
`--board-check`, or open *Controllers → Change Grip/Order* on the Switch. The board keeps that mode
until it is power-cycled or changed again.

## 4. Check one frame

FireRed on screen in the GBA app:

    daemon/build/gamepilot_daemon --backend switch --capture INDEX --capture-check frame.png

Expect `1920x1080 at 60.00 fps` and `geometry ok: picture 1560x1040 at (180, 5)`, then look at
`frame.png`. A wrong picture box means fixing `nso_gba_viewport()` before anything else. The box was
checked against console frames now kept as reader fixtures
(`src/games/pokemon/frlg/readers/test/images/<theme>/switch/`): the picture fills it, with black bars left and
right.

A full-screen game (Legends Z-A) has no bars. Its registry descriptor says `viewport = Native`
(`docs/guide/README.md`, "Adding a program"), which `run/run_checkpoints_on_switch.sh PROGRAM`
passes to every daemon as `--viewport native`. By hand, use `gamepilot bring-up --program ID` or
the daemon's own `--viewport native`. The check then only asks that the frame is not mostly dark.

`--capture-check` discards all-black frames for up to 5 s after the stream opens (HDMI lock-in, and
some USB cards send seconds of black after opening in MJPG) and prints how many it skipped, e.g.
`1920x1080 at 60.00 fps after 42 black frames`. If `frame.png` is still all black (`lit nothing`):

- confirm the Switch is docked, awake and outputting HDMI on a non-black screen;
- on Linux, list the card's formats with `v4l2-ctl -d /dev/videoN --list-formats-ext`, then ask
  for another one with `--capture-fourcc`: the daemon asks for `MJPG` by default, while players
  such as VLC often use `YUYV`. Try `--capture-fourcc YUYV` (expect a lower frame rate at 1080p on
  USB 2.0); to keep that format on every run without passing the flag, add
  `"capture_fourcc": "YUYV"` to the console's entry in `consoles.json` (or pass
  `--capture-fourcc YUYV` to `gamepilot setup --add-switch`), and say so in an issue with the
  card's name and its format list;
- close any other program that has the card open (VLC, OBS): a second reader may get black frames.

A capture card with no HDMI signal shows its own colour bars (console A's: eight equal bands,
white, yellow, cyan, green, magenta, red, blue, black), which are not dark. `gamepilot bring-up`
resumes the game before the capture check, and that step reads the bars (`Switch.No_signal`): it
presses nothing and fails with `the capture shows no signal (the card's colour bars): check the
console is on and awake, docked, and its HDMI cable plugged in`. A program's start check
(`Switch.Initial_screen`) fails the same way. The daemon's `--capture-check` alone still passes the
bars: look at `frame.png`.

## 5. Press and see it

The player in the overworld, the Start menu closed. If the board line says the console does not see
the controller, press A on the Switch's controller screen and rerun.

    daemon/build/press_latency --serial PORT --capture INDEX --presses 100

It passes on `misses 0` and `spread (p99 - median) ... PASS`, under 50 ms.

## 6. Read the Start menu

The daemon in one terminal, `gamepilot ctl` in another:

    daemon/build/gamepilot_daemon --backend switch --serial PORT --capture INDEX --log wire.jsonl
    gamepilot ctl --owner bring-up press START --hold 100 --wait 500
    gamepilot ctl read frlg_start_menu
    gamepilot ctl --owner bring-up press B --hold 100 --wait 500

Expect `frlg_start_menu` to report the open menu and its rows. Stop the daemon with Ctrl-C.

## 7. Pre-flight

The save loaded, the player in the overworld. Set `GAMEPILOT_SWITCH_SERIAL`,
`GAMEPILOT_SWITCH_CAPTURE` and `GAMEPILOT_LABLOCK` in `~/.config/gamepilot/env`, then:

    sh run/run_checkpoints_on_switch.sh frlg.mail_glitch \
        --from 01-celadon-setup --to 08-activate-and-verify --preflight-only

By hand: `gamepilot run ... --preflight --backend switch --serial PORT --capture INDEX`.

### What it checks

It soft-resets to the save and reads the party, money and items. It compares the place with the
frame kept at 01-celadon-setup's start; the first run has no kept frame, so the place reads NOT READ
until a pass keeps one.

It prints a NEED / READ / VERDICT table: Fly's user, the money the purchases cost, what the
checkpoint before promised, and the free party slots the whole chain needs (two for the Mail Glitch:
Abra and Spearow). Any MISMATCH or NOT READ stops it.

The party is read on each member's summary (species, level, moves), so a field move the plans need
passes when any member knows it.

### A full party

A full party names the members to deposit (`Room_policy`). Never one the plans use, the lead, one
that knows Cut, Fly, Surf or Strength, or the only one that knows a move the plans need. The lowest
level goes first, and nothing is ever released.

With `--make-room MAP` (the save's map, such as `PalletTown`) the runner deposits them itself, as a
generated checkpoint 00-make-room before the chain:

    sh run/run_checkpoints_on_switch.sh src/games/pokemon/frlg/programs/glitch/mail_glitch/plans \
        --from 01-celadon-setup --to 08-activate-and-verify --make-room PalletTown

It makes room for the Pokémon that join between `--from` and `--to`, so give the whole chain.
It Flies to the Center nearest MAP (Viridian from Pallet, which has none), deposits with
`pc_deposit`, and walks out to the Fly landing. Its end check re-reads the party and that a member
still knows each needed field move; a pass is saved like any checkpoint. The script skips the
pre-flight with `--make-room`, since the room row would stop the run 00-make-room is there for.

## 8. First checkpoint

    sh run/run_checkpoints_on_switch.sh frlg.mail_glitch \
        --from 01-celadon-setup --to 01-celadon-setup

On the Switch each checkpoint runs once (`--runs 1`) from the game's last save:

- A run that passes, its end checks included, is saved in the game (`--save-after-pass`, the
  default), and the next checkpoint starts from that save. Only that save answers YES to the
  overwrite question.
- A run that fails soft-resets to the last save, and the series stops.
- A failed or stopped run never saves.

The script takes the console's lock and refuses while anything holds the serial port. It runs steps
3, 4 and 7, then the checkpoint with its watch page. It stops the daemons and releases the lock on
every exit, Ctrl-C included.

`--dry-run` runs all of it on fakes (a fake board, a replayed frame, a scratch lock) without
touching the console.

## 9. Hand the console back

For a configured Switch console, turn it Off so its persistent watch session exits and releases the
hardware (`gamepilot console on --console ID` brings the session back later):

    gamepilot console off --console ID --note "using another app"

For a standalone daemon or harness started by hand, stop it with Ctrl-C or `kill -TERM`: it
releases the keys and closes the port and the card, and the board's mode was never changed. Then
check:

    pgrep -fl 'gamepilot_daemon|press_latency'    # prints nothing
    lsof PORT                                      # prints nothing

## When it fails

The run folder (`$GAMEPILOT_RUNS/<date>-<id>-testing-N`) holds `failure.png`, the recorded frames and
the story log, all on the run's page in the hub (`http://HOST:47901/runs/<folder>/`). The console is
back at the last save.

Look at the failure frame first: the page's "failure" button jumps there, with the frames before it.
Fix, then rerun the same command; it starts from that save.

A run that failed in the soft reset itself (`soft_reset_failed`, `soft_reset_not_taken`) leaves the
game wherever it stopped. Look at the screen, press B out of any menu, and rerun.

Never answer YES to "There is already a saved file" by hand unless the checkpoint just passed.

### The capture card and macOS's camera permission

macOS treats the capture card as a camera, and counts camera access to the app at the top of the
process tree, not to the program that opens the device. So the same daemon opens the card when a run
is started from a terminal that has camera permission, and fails when the run is started from inside
an app that has none (an editor, an agent's shell):

    OpenCV: not authorized to capture video (status 0), requesting...
    daemon: cannot open capture device 0

An app update can change which app that is: on 2026-12-14 a Claude Code update mid-session moved
runs from the terminal's permission to Claude Code's own, which had none. A single `ffmpeg -f
avfoundation` grab hangs while the decision is pending and stops on `kill`, unlike a wedged card.

The permission belongs with the daemon. Started as a launchd job, the daemon has nothing above it
and uses its own grant, whoever starts the run. `dev/macos/daemon_via_launchd.sh` does that: pass it
as the run's daemon, with the real one in `GAMEPILOT_DAEMON_REAL` when it is not this checkout's
`daemon/build/gamepilot_daemon`:

    gamepilot run ... --daemon "$PWD/dev/macos/daemon_via_launchd.sh"

It starts the real daemon with the same arguments under launchd, forwards its output, and removes
the job when the run stops it or the daemon exits. Measured on console A: the daemon opens the card
as a launchd job, and fails as a child of Claude Code, of a shell script under launchd, or of
`gamepilot run` under launchd. The daemon already had its own grant on that machine; a first grant for it was not tried.

The daemon's grant is keyed to its code signature. The linker signs it ad hoc, a signature that
changes with every build, so each rebuild asks for the camera again. Sign it with one local identity
instead and the grant is given once and kept across rebuilds: make the identity once with
`sh dev/macos/make_signing_identity.sh`, set `GAMEPILOT_CODESIGN_IDENTITY="GamePilot Local Signing"`
before configuring `daemon/`, and the build signs `gamepilot_daemon` after linking it.

The other way is to give the starting app the permission (System Settings → Privacy & Security →
Camera), which holds until that app's identity changes again.

## Reference

### Keep-awake

A Switch daemon keeps the console awake by itself (`daemon/src/keep_awake.h`). After 180 s with no
input it nudges the right stick up then down (`RStickNudge`; never B, which crouches in
Scarlet/Violet and backs out of PLZA's menus), but only while no client batch is queued or running and no client submitted in
that window, so never inside a program's batch. It never presses while a client holds the input
lease, and mGBA daemons have it off.

Each press is a `daemon` line in the run's `wire.jsonl` (`"method":"keepawake"`, the key and the
idle time) and a line in `daemon.out`. `--keepawake SECONDS` changes the wait (0 turns it off) and
`--keepawake-key KEY` the key, `RStickNudge` or a button name; `gamepilot run ... --keepawake N` passes it on.

### Looking at the console by hand

On a configured Switch console, `gamepilot ctl --console ID ...` connects straight to the console's
watch session (no port needed). Any number of clients may connect. Reads (`status`, `shot`, `read`)
need no lease and work even while a program is running; a press takes the daemon's input lease and
is refused, naming the holder, while a program or another person holds it. With a standalone daemon
(for example on port 47920), pass `--port 47920` instead:

    gamepilot ctl --port 47920 status                 # health and who holds the lease
    gamepilot ctl --port 47920 shot now.png           # the current frame
    gamepilot ctl --port 47920 read frlg_start_menu   # open, cursor row, the rows' names
    gamepilot ctl --port 47920 --owner me press A --hold 100 --wait 500
    gamepilot ctl --port 47920 dpad DOWN 2
    gamepilot ctl --port 47920 --owner me stick 0 1 --hold 3000   # walk forward 3 s (left stick)
    gamepilot ctl --port 47920 --owner me rstick 1 0 --hold 300   # turn the camera right (right stick)
    gamepilot ctl --port 47920 --owner me run steps.txt

`run` takes a file of lines (`press A 100 800`, `dpad DOWN 160 800`, `stick -0.34 0.94 3000 300`, `wait 1000`, `shot NAME`,
`read READER`, `# comment`). It holds the lease for the whole file, prints `ok N LINE` per line and
stops at the first error. Every press is in the daemon's wire log with its owner.

The readers (`gamepilot` with no arguments lists them) are named after their game, since ctl does
not know which game the console runs: FireRed's `frlg_start_menu`, `frlg_dialog`,
`frlg_party_menu`, `frlg_summary` (species on the info page, moves on the moves page),
`frlg_battle`, `frlg_yes_no`, `frlg_load_menu`, `frlg_bag`, `frlg_trainer_card`; Sword and
Shield's `swsh_battle_menu` (shown, selected pill), `swsh_main_menu` (the X menu),
`swsh_overworld` (the Y-Comm icon: free control), `swsh_area_banner` (the area's name) and
`swsh_dialog`. A name without its game (`read battle`) is an error naming the readers it could
mean. `sh run/test_ctl.sh` checks all of it against the fake board and a replayed capture.

### Recording

A Switch run's daemon saves a 640-wide JPEG of the frame every second, and one at each story event
and at a failure, into the run folder's `frames/`. `index.jsonl` lists them with the step and time,
and `--no-record` turns it off. `--record-every-ms 100 --record-width 1280` on `gamepilot run`
records ten frames a second at twice the width, for a run a reader's work is judged on afterwards
(about 1.3 MB a second). At about 41 KB a frame, that is about 150 MB an hour of console time,
so the frames and the wire log go 2 days after the run ended (`gamepilot runs gc`, `docs/mgba.md`);
kept frames stay in `$GAMEPILOT_KEPT` for good, the failure frame for 30 days unless pinned
(`gamepilot runs keep`).
The hub's page of a finished run scrubs through them (`docs/design/Watch-Page.md`, Past runs).
`gamepilot runs frames RUN_DIR [--step S] [--from S] [--to S] [--out FILE]` puts them in one image,
a grid of 320x180 frames labelled with their time and event: at most 48, spread over the run or one
every `--step` seconds, between `--from` and `--to` seconds (`daemon/build/contact_sheet` draws it).

### Frames to capture for reader fixtures

Save them from the watch page or with `--capture-check`:

- the title screen;
- the recap after CONTINUE, and the black screen after it;
- the Start menu with the cursor on SAVE and on POKéDEX;
- the save info box with "Would you like to save the game?";
- "SAVING... DON'T TURN OFF THE POWER" and "<name> saved the game.";
- a save error, if one ever shows.

The load menu and the overwrite question are already captured.
