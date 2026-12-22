import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const script = fileURLToPath(new URL("../agent-hop.sh", import.meta.url));
const tools = ["bash", "cat", "chmod", "dirname", "env", "grep", "mktemp", "rm", "sed"];
const backgrounded = "\x1b[2mbackgrounded · \x1b[0m\x1b[36mc93fb126\x1b[0m · demo\n  claude attach c93fb126";
const prompt = "fix the 'quoted' \"bug\"\n$(touch pwned) and --flags";

// Runs agent-hop with only stubs and basic tools on PATH, so the real ghostty,
// claude and osascript are never reached.
function hop(t, args, options = {}) {
  const { os = "Linux", ghostty = 0, claude = 0, claudeOut = backgrounded, env = {} } = options;
  const root = realpathSync(mkdtempSync(join(tmpdir(), "agent-hop-test.")));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const bin = join(root, "bin");
  const repo = join(root, "my repo");
  const tmp = join(root, "tmp");
  for (const dir of [bin, repo, tmp]) mkdirSync(dir);
  for (const tool of tools) {
    symlinkSync(execFileSync("bash", ["-c", 'type -P "$1"', "_", tool], { encoding: "utf8" }).trim(), join(bin, tool));
  }

  const stub = (name, body) => writeFileSync(join(bin, name), `#!/usr/bin/env bash\n${body}\n`, { mode: 0o755 });
  const log = (name) => join(root, `${name}.log`);
  const record = (name) => `printf '%s\\0' "$PWD" "$@" >>'${log(name)}'`;
  stub("uname", `echo ${os}`);
  stub("claude", `${record("claude")}\nprintf '%s\\n' "$STUB_CLAUDE_OUT"\nexit ${claude}`);
  stub("codex", record("codex"));
  stub("pi", record("pi"));
  stub("osascript", `${record("osascript")}\ncat >/dev/null`);
  if (ghostty !== null) stub("ghostty", `${record("ghostty")}\nexit ${ghostty}`);

  const childEnv = {
    HOME: root,
    PATH: bin,
    TMPDIR: tmp,
    TERM_PROGRAM: "ghostty",
    GHOSTTY_SURFACE_ID: "0xabc",
    STUB_CLAUDE_OUT: claudeOut,
    ...env,
  };
  const result = spawnSync(join(bin, "bash"), [script, ...args, repo, prompt], { env: childEnv, encoding: "utf8" });
  // Each entry is [cwd, ...args]; null when the stub never ran.
  const calls = (name) => (existsSync(log(name)) ? readFileSync(log(name), "utf8").split("\0").slice(0, -1) : null);
  return { ...result, bin, repo, tmp, calls, childEnv };
}

const attachArgs = ({ bin, repo }) => [
  "+new-tab",
  "--surface-id=0xabc",
  `--working-directory=${repo}`,
  "--title=claude: my repo",
  "-e",
  join(bin, "claude"),
  "attach",
  "c93fb126",
];

// Runs the launcher that the tab was given, and checks what the agent receives.
function assertLauncherRuns(run, agent) {
  const args = run.calls("ghostty").slice(1);
  assert.deepEqual(args.slice(0, -1), [
    "+new-tab",
    "--surface-id=0xabc",
    `--working-directory=${run.repo}`,
    `--title=${agent}: my repo`,
    "-e",
  ]);
  const before = run.calls(agent) ?? [];
  // The tab gets Ghostty's own PATH, which may not include the agent.
  const env = { ...run.childEnv, PATH: `${run.bin}-missing` };
  const launched = spawnSync(join(run.bin, "bash"), [args.at(-1)], { env, encoding: "utf8" });
  assert.equal(launched.stderr, "");
  assert.deepEqual(run.calls(agent).slice(before.length), [run.repo, prompt]);
  assert.deepEqual(readdirSync(run.tmp), []);
}

for (const args of [[], ["--tab"]]) {
  test(`linux claude ${args.join(" ") || "default"} backgrounds once, then attaches a tab`, (t) => {
    const run = hop(t, args);
    assert.equal(run.status, 0, run.stderr);
    assert.deepEqual(run.calls("claude"), [run.repo, "--bg", prompt]);
    assert.deepEqual(run.calls("ghostty").slice(1), attachArgs(run));
    assert.ok(run.stdout.includes(backgrounded));
  });
}

test("linux omits --surface-id when it is unset", (t) => {
  const run = hop(t, [], { env: { GHOSTTY_SURFACE_ID: "" } });
  assert.deepEqual(
    run.calls("ghostty").slice(1),
    attachArgs(run).filter((arg) => !arg.startsWith("--surface-id")),
  );
});

// Background Claude sessions lose TERM_PROGRAM but keep the surface id.
test("linux opens a tab when only GHOSTTY_SURFACE_ID is set", (t) => {
  const run = hop(t, [], { env: { TERM_PROGRAM: "" } });
  assert.equal(run.status, 0, run.stderr);
  assert.deepEqual(run.calls("ghostty")?.slice(1), attachArgs(run));
});

test("macOS ignores GHOSTTY_SURFACE_ID", (t) => {
  const run = hop(t, [], { os: "Darwin", env: { TERM_PROGRAM: "" } });
  assert.equal(run.calls("osascript"), null);
});

test("linux --bg opens no tab", (t) => {
  const run = hop(t, ["--bg"]);
  assert.equal(run.status, 0, run.stderr);
  assert.deepEqual(run.calls("claude"), [run.repo, "--bg", prompt]);
  assert.equal(run.calls("ghostty"), null);
});

for (const [name, options] of [
  ["the terminal is not Ghostty", { env: { TERM_PROGRAM: "vscode", GHOSTTY_SURFACE_ID: "" } }],
  ["ghostty is not installed", { ghostty: null }],
  ["the id cannot be parsed", { claudeOut: "started; claude attach c93fb126" }],
  ["the tab fails to open", { ghostty: 1 }],
]) {
  test(`linux claude keeps the attach line when ${name}`, (t) => {
    const run = hop(t, [], options);
    assert.equal(run.status, 0, run.stderr);
    assert.deepEqual(run.calls("claude"), [run.repo, "--bg", prompt]);
    assert.match(run.stdout, /claude attach c93fb126/);
    assert.doesNotMatch(run.stdout, /opened a Ghostty tab/);
    if (!("ghostty" in options)) assert.equal(run.calls("ghostty"), null);
  });
}

for (const agent of ["codex", "pi"]) {
  test(`linux ${agent} runs directly in a tab`, (t) => {
    const run = hop(t, ["--agent", agent]);
    assert.equal(run.status, 0, run.stderr);
    assertLauncherRuns(run, agent);
  });
}

test("linux codex reports failure and cleans up when the tab fails to open", (t) => {
  const run = hop(t, ["--agent", "codex"], { ghostty: 1 });
  assert.equal(run.status, 1);
  assert.match(run.stderr, /could not open a Ghostty tab/);
  assert.deepEqual(readdirSync(run.tmp), []);
});

test("linux --tab outside Ghostty fails before starting anything", (t) => {
  const run = hop(t, ["--tab"], { env: { TERM_PROGRAM: "", GHOSTTY_SURFACE_ID: "" } });
  assert.equal(run.status, 1);
  assert.match(run.stderr, /--tab needs Ghostty/);
  assert.equal(run.calls("claude"), null);
});

const untrusted = { claude: 1, claudeOut: "Error: workspace not trusted" };

test("linux untrusted repo runs claude directly in a tab", (t) => {
  const run = hop(t, [], untrusted);
  assert.equal(run.status, 0, run.stderr);
  assertLauncherRuns(run, "claude");
});

test("other claude --bg failures are reported without a tab", (t) => {
  const run = hop(t, [], { claude: 1, claudeOut: "boom" });
  assert.equal(run.status, 1);
  assert.match(run.stderr, /boom/);
  assert.equal(run.calls("ghostty"), null);
});

test("macOS claude runs directly in a tab through osascript", (t) => {
  const run = hop(t, [], { os: "Darwin" });
  assert.equal(run.status, 0, run.stderr);
  assert.equal(run.calls("claude"), null);
  assert.equal(run.calls("ghostty"), null);
  const [, dash, dir, launcher] = run.calls("osascript");
  assert.deepEqual([dash, dir], ["-", run.repo]);
  spawnSync(join(run.bin, "bash"), [launcher], { env: run.childEnv });
  assert.deepEqual(run.calls("claude"), [run.repo, prompt]);
});

test("macOS --bg opens a tab only for an untrusted repo", (t) => {
  assert.equal(hop(t, ["--bg"], { os: "Darwin" }).calls("osascript"), null);
  assert.notEqual(hop(t, ["--bg"], { os: "Darwin", ...untrusted }).calls("osascript"), null);
});
