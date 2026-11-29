# Run lifecycle browser tests

These tests start the built GamePilot CLI, control hub, and watch daemon on
temporary loopback ports. FFmpeg generates the frames, and the daemon uses
its fake board. Keep the binaries on the same revision.

With Node.js, Python 3, and FFmpeg available on macOS or Linux, build
`src/_build/default/bin/gamepilot.exe` and `daemon/build/gamepilot_daemon`,
then run from this directory.

```sh
npm ci
npx playwright install chromium
npm test
```

Set `GAMEPILOT_TEST_CLI` and `GAMEPILOT_TEST_DAEMON` to use binaries from a
different build directory. Set `GAMEPILOT_TEST_BROWSER=chrome` to use an
installed Chrome.
