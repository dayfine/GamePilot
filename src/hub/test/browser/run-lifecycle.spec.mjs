import { expect, test } from '@playwright/test';
import { execFileSync, spawn } from 'node:child_process';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { once } from 'node:events';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { resolve, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../../../', import.meta.url));
const cli = resolve(root, process.env.GAMEPILOT_TEST_CLI ?? 'src/_build/default/bin/gamepilot.exe');
const daemon = resolve(root, process.env.GAMEPILOT_TEST_DAEMON ?? 'daemon/build/gamepilot_daemon');
const shim = fileURLToPath(new URL('./replay-daemon.py', import.meta.url));
const program = 'bdsp.battle_catch';
const runArgs = ['run', program, '--console', 'test', '--mode', 'testing', '--no-record'];

test.use(process.env.GAMEPILOT_TEST_BROWSER ? {
  launchOptions: { channel: process.env.GAMEPILOT_TEST_BROWSER }
} : {});
test.setTimeout(45000);

async function freePort() {
  const server = createServer();
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  const { port } = server.address();
  await new Promise(resolve => server.close(resolve));
  return port;
}

function running(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (err) {
    if (err.code === 'ESRCH') return false;
    throw err;
  }
}

function origin(port) {
  return 'http://127.0.0.1:' + port;
}

async function fixture(body) {
  const temp = await mkdtemp(join(tmpdir(), 'gamepilot-browser-'));
  const runsDir = join(temp, 'runs');
  const config = join(temp, 'consoles.json');
  const video = join(temp, 'battle.mp4');
  const watchPort = await freePort();
  const uiPort = await freePort();
  const env = {
    ...process.env,
    GAMEPILOT_RUNS: runsDir,
    GAMEPILOT_CONFIG: temp,
    GAMEPILOT_CONSOLE_LOCKS: join(temp, 'locks'),
    GAMEPILOT_DAEMON: shim,
    GAMEPILOT_TEST_DAEMON: daemon,
    GAMEPILOT_TEST_VIDEO: video,
    GAMEPILOT_WATCH_LISTEN: '127.0.0.1',
  };
  const children = [];
  function start(args) {
    const child = spawn(cli, args, { cwd: root, env, stdio: 'ignore' });
    children.push(child);
    return child;
  }
  function command(...args) {
    return execFileSync(cli, args, { cwd: root, env, encoding: 'utf8' });
  }
  async function active() {
    const { runs } = await (await fetch(origin(uiPort) + '/api/runs')).json();
    return runs.find(run => run.status === 'running' && run.program === program);
  }
  try {
    execFileSync('ffmpeg', ['-loglevel', 'error', '-f', 'lavfi', '-i',
      'color=gray:s=1280x720:r=30', '-t', '60', '-c:v', 'libx264',
      '-preset', 'ultrafast', '-pix_fmt', 'yuv420p', video]);
    await writeFile(config, JSON.stringify({ consoles: [{
      id: 'test', name: 'Test Switch', backend: 'switch', serial: 'fake-board',
      capture: 'fake-video', watch_port: watchPort,
    }] }));
    start(['ui', '--port', String(uiPort), '--config', config]);
    await expect.poll(async () => {
      try { return (await fetch(origin(uiPort) + '/api/runs')).status; }
      catch { return 0; }
    }).toBe(200);
    await body({ start, command, active, watchPort, uiPort, config });
  } finally {
    const run = await active().catch(() => undefined);
    if (run) {
      await fetch(origin(uiPort) + '/api/runs/' + run.id + '/stop', { method: 'POST' });
      await expect.poll(() => running(run.pid)).toBe(false);
    }
    for (const child of children.reverse()) {
      if (child.exitCode !== null || child.signalCode !== null) continue;
      const exited = once(child, 'exit');
      child.kill('SIGTERM');
      await exited;
    }
    await rm(temp, { recursive: true, force: true });
  }
}

async function openWatch(context, card) {
  const [watch] = await Promise.all([
    context.waitForEvent('page'),
    card.getByRole('link', { name: 'Open Watch Page' }).click(),
  ]);
  await expect(watch.getByRole('button', { name: 'Stop Run', exact: true })).toBeVisible();
  return watch;
}

test('launch from the hub, close and reopen the watch, then stop in the hub', async ({ page, context }) => {
  await fixture(async ({ active, uiPort }) => {
    await page.goto(origin(uiPort));
    await page.locator('.console-card').filter({ hasText: 'Test Switch' }).click();
    await page.locator('#progSelect').selectOption(program);
    await page.getByRole('button', { name: 'Run (--watch)', exact: true }).click();
    const card = page.locator('.run-item').filter({ hasText: program });
    await expect(card).toContainText(/runner PID \d+/);
    const watch = await openWatch(context, card);
    const run = await active();
    expect(run.id).toMatch(/^run-/);
    expect(run.daemon_pid).toBeGreaterThan(0);
    await page.getByRole('button', { name: 'Run (--watch)', exact: true }).click();
    await expect(page.locator('#launchErr')).toContainText('already has a running program');
    await watch.close();
    expect((await active()).id).toBe(run.id);
    await (await openWatch(context, card)).close();
    await card.getByRole('button', { name: 'Stop Run', exact: true }).click();
    await expect(card.locator('.pill').filter({ hasText: /^stopped$/ })).toBeVisible();
    expect(running(run.daemon_pid)).toBe(false);
  });
});

test('detached CLI run appears in the hub and can stop from the watch page', async ({ page, context }) => {
  await fixture(async ({ command, active, uiPort }) => {
    const launch = command(...runArgs, '--detach');
    const [, id, runnerPid] = launch.match(/(run-[a-f0-9]+), runner PID (\d+)/);
    await page.goto(origin(uiPort));
    const card = page.locator('.run-item').filter({ hasText: id });
    await expect(card).toContainText('runner PID ' + runnerPid);
    const watch = await openWatch(context, card);
    const run = await active();
    watch.once('dialog', dialog => dialog.accept());
    await watch.getByRole('button', { name: 'Stop Run', exact: true }).click();
    await expect.poll(() => running(run.daemon_pid)).toBe(false);
    await expect.poll(async () => (await active())?.id).toBeUndefined();
  });
});

test('disable keep-awake and stop a standalone console session from the watch', async ({ page }) => {
  await fixture(async ({ start, watchPort, config }) => {
    const child = start(['console', 'watch', '--console', 'test', '--config', config, '--port', '0']);
    await expect.poll(async () => {
      try { return (await fetch(origin(watchPort) + '/controls')).status; }
      catch { return 0; }
    }).toBe(200);
    await page.goto(origin(watchPort));
    await page.getByRole('button', { name: 'Keep Awake On' }).click();
    await expect(page.getByRole('button', { name: 'Keep Awake Off' })).toBeVisible();
    page.once('dialog', dialog => dialog.accept());
    const exited = once(child, 'exit');
    await page.getByRole('button', { name: 'Stop Console Session' }).click();
    expect(await exited).toEqual([0, null]);
  });
});

test('foreground headless run is visible and stops by run ID or Ctrl-C', async ({ page }) => {
  await fixture(async ({ start, command, active, uiPort }) => {
    await page.goto(origin(uiPort));
    for (const stop of ['run ID', 'Ctrl-C']) {
      const child = start([...runArgs, '--no-watch']);
      const exited = once(child, 'exit');
      await expect.poll(async () => (await active())?.daemon_pid).toBeGreaterThan(0);
      const run = await active();
      const card = page.locator('.run-item').filter({ hasText: run.id });
      await expect(card).toContainText('runner PID ' + child.pid);
      await expect(card.getByRole('link', { name: 'Open Watch Page' })).toBeHidden();
      if (stop === 'run ID') command('stop', run.id);
      else child.kill('SIGINT');
      expect(await exited).toEqual([130, null]);
      expect(running(run.daemon_pid)).toBe(false);
      await expect(card).toHaveCount(0);
    }
  });
});
