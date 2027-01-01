# Getting started

From a fresh clone to a first program on mGBA, and where to go from there. GamePilot has two
parts: a small C++ daemon that owns the emulator or the console, and the `gamepilot` command,
written in OCaml, that runs programs through it.

## What you need

- macOS, Linux or Windows. The mGBA runner script and the Switch tools are tested on macOS.
- [opam](https://opam.ocaml.org/doc/Install.html) with OCaml 5.2 or later.
- CMake, Ninja and OpenCV 4.10 or later for the daemon (`brew install cmake ninja opencv@4`, or
  `apt-get install cmake ninja-build libopencv-dev` on Ubuntu 26.04 or later). See
  [OpenCV version](#opencv-version).
- Your own FireRed ROM for mGBA. No ROM is included in or needed by this repository.

## Get the code

```sh
git clone --recurse-submodules https://github.com/dayfine/GamePilot
cd GamePilot
```

In a clone made without `--recurse-submodules`, run `git submodule update --init` once.

In a linked worktree (`git worktree add`), run `sh dev/worktree/link_submodules.sh` instead: its
submodules then borrow the main clone's objects (about 1.3 GB saved per worktree). Run it again in
an older worktree to drop its own copy.

## Build

The OCaml side, from `src/` (the first build installs the dependencies with opam):

```sh
cd src
opam install . --deps-only --with-test --yes
opam exec -- dune build
```

`--with-test` adds the test-only packages: `ounit2`, and `matchers` and `ppx_test_matcher`, which
opam pins from `github.com/dayfine/matchers` at the commit in `src/gamepilot.opam.template`.

The daemon, from the repo root (`daemon/README.md` has the rest of its flags):

```sh
cmake -S daemon -B daemon/build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build daemon/build -j4
```

Homebrew's `opencv@4` is keg-only: add `-DCMAKE_PREFIX_PATH="$(brew --prefix opencv@4)"` to the
first command.

### OpenCV version

The daemon needs OpenCV 4.10 or later, the same floor as the Arduino-Source we pin
(`third_party/Arduino-Source`), whose code it builds on. CI builds against the versions
Arduino-Source uses:

| Platform | OpenCV | Arduino-Source |
|---|---|---|
| Linux | 4.10 (Ubuntu 26.04 `libopencv-dev`) | its Linux CI, `ubuntu-26.04` |
| Windows | 4.12.0 (`choco install opencv --version 4.12.0`) | `3rdParty/opencv-4.12.0`, `opencv_world4120` |
| macOS | Homebrew `opencv@4` | its macOS CI, `brew install opencv@4` |

With Visual Studio 2026, OpenCV 4.12.0's CMake files do not recognise the compiler: add
`-DOpenCV_ARCH=x64 -DOpenCV_RUNTIME=vc16` to the configure command, as CI does.

Older releases fail at configure time. Ubuntu 24.04 (and Linux Mint 22) ship 4.6: build OpenCV
4.10 or later from source there, or upgrade the OS.

When either side bumps OpenCV (a new Arduino-Source pin, a new runner image, or a daemon change
that needs a newer OpenCV), check this table against Arduino-Source again and keep in line with it
the floor in `daemon/CMakeLists.txt`, the versions in `.github/workflows/daemon.yml` and
`release.yml`, and macOS's formula in `dev/ci/install_opencv_macos.sh`.

## Pick a backend

- **mGBA**: the emulator, where every FireRed program is tested first. Set it up with
  [Running on mGBA](mgba.md): mGBA, its Lua bridge and the settings file.
- **The Switch**: a capture card and a PABotBase2 controller board, as Pokémon Automation's
  Computer Control uses them. Set up the hardware with its
  [setup guide](https://pokemonautomation.github.io/SetupGuide/index.html) (steps 1 to 3); its
  app sets the board to NS1 Wired Pro Controller, the mode GamePilot needs and never changes.
  Then follow [Switch bring-up](switch-bring-up.md), one check at a time.

The rest of this page uses mGBA.

## A first run

A good first program is [Supplies](guide/frlg/supplies.md): it stocks Retro Mail and Super Repels
in one checkpoint. Set up `~/.config/gamepilot/env` and a save state saved outdoors in Kanto
([Running on mGBA](mgba.md)), then run it with its watch page:

```sh
sh run/run_checkpoints_on_mgba.sh frlg.supplies --from 01-mail-and-repels --to 01-mail-and-repels
```

It starts mGBA and its own daemon, prints the watch page's URL and the hub's
(`http://127.0.0.1:47901/`), runs the checkpoint, and stops both at the end.

To check a running mGBA session without running a full checkpoint, start a daemon against the
bridge (47801: the port the bridge printed) and read the Start menu with `gamepilot ctl`:

```sh
daemon/build/gamepilot_daemon --backend mgba --mgba-port 47801
cd src && opam exec -- dune exec -- gamepilot ctl read frlg_start_menu
```

## What you see

Open the page URL the run printed, or find it on the hub. The watch page shows the live frame, the
probe boxes a program reads, its plan and log, the daemon's health, and a Stop button:

![The watch page on mGBA](images/watch-page-start-menu-poc.png)

`gamepilot runs` lists the live runs in the terminal, with each page's address:

```
CHECKPOINT MODE         TRIAL  ELAPSED  STATE                                    PAGE
01-mail-and-repels  testing      1/1    0:41     -                                        http://127.0.0.1:47902/
all runs: http://127.0.0.1:47901/
```

`gamepilot runs wait RUN_DIR` (or `--console ID`, for the run holding that console) blocks until the
run ends and prints its result line, `PASS <checkpoint> <run folder>` or `FAIL <checkpoint> at
<event>: <reason> <run folder>`, exiting 0 on a pass; a run that died with no result (no daemon
serves its folder and its wire log is quiet) prints `UNKNOWN (no result, no daemon) <run folder>`.
`--timeout S` gives up after S seconds.

On mGBA (and dry runs), `gamepilot run ... --watch` starts one daemon per run on a free port and
prints its address alongside the hub (`http://127.0.0.1:47901/`). On a configured Switch console,
a persistent watch session (`gamepilot console watch --console ID`, started automatically by
`gamepilot run` or the hub) owns the daemon and serves one fixed page on the console's
`watch_port`; `run` attaches to it, prints its URL, and ignores `--watch-port` with a warning. More
in `docs/design/Console-Watch-Session.md` and `docs/design/Watch-Page.md`.

## Watch from another device

Pages listen on the LAN by default, so a phone or another computer can watch. The runner also
prints the run's LAN address with `?token=...`: open that one to get Stop. To keep pages on this
machine, put `export GAMEPILOT_WATCH_LISTEN=127.0.0.1` in `~/.config/gamepilot/env` (or pass
`--listen 127.0.0.1`). The hub and a page without the token are
read-only.

On macOS with the firewall on, the first run asks "Do you want the application gamepilot_daemon
to accept incoming network connections?": choose Allow (System Settings > Network > Firewall >
Options lists it afterwards). A rebuilt daemon may ask again.

## Where to go next

- `gamepilot programs` lists every program, where it runs and the command that runs it.
- [User guides](guide/README.md): a page per program, with what your save needs and what to
  do when it stops.
- [Running on mGBA](mgba.md): checkpoint runs, the runner script and its settings.
- [Switch bring-up](switch-bring-up.md): the first session on the console.
