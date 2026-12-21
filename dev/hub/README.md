# The Control Hub on a Mac

The hub (`gamepilot ui`) and every run it starts use one installed build, not a
worktree's `_build`, so building a branch anywhere never changes what the hub runs:

- `install_build.sh` copies a checkout's built `gamepilot` and `gamepilot_daemon`, with
  the repo files they read at run time (about 60 MB), to
  `~/.local/share/gamepilot/install/<sha>` and points `current` at it. It signs the
  daemon with "GamePilot Local Signing" when the keychain has it, and writes a
  `~/.local/bin/gamepilot` shim, so `gamepilot` works from any shell.
- `update_hub.sh` runs every 10 minutes: when `origin/main` has a commit the install
  does not, and no hub run is running, it checks main out in its own build checkout,
  rebuilds, installs and restarts the hub. Run it by hand to get a fix right after a
  merge.
- `install_launchd.sh` installs both as LaunchAgents.

To hold the hub on a branch for a live test: build the branch, run its
`dev/hub/install_build.sh`, then `touch ~/.local/share/gamepilot/install/pinned`.
Remove `pinned` to go back to main at the next update. To go back one version:
`ln -sfh <previous sha> ~/.local/share/gamepilot/install/current` and restart the hub.
