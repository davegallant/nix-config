import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const script = fileURLToPath(new URL("../strip-claude-trailers.sh", import.meta.url));
const claude = "Co-Authored-By: Claude <noreply@anthropic.com>";
const renovate = "Co-authored-by: renovate[bot] <29139614+renovate[bot]@users.noreply.github.com>";
const footer = "🤖 Generated with [Claude Code](https://claude.com/claude-code)";

// A throwaway repo whose only global config is the hook, wired up as home/git.nix does.
function makeRepo(t) {
  const root = mkdtempSync(join(tmpdir(), "strip-claude-test."));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const repo = join(root, "my repo");
  mkdirSync(repo);
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !key.startsWith("GIT_")));
  Object.assign(env, { HOME: root, GIT_CONFIG_GLOBAL: join(root, "gitconfig"), GIT_CONFIG_NOSYSTEM: "1" });
  const run = (args, options = {}) =>
    spawnSync("git", args, { cwd: repo, encoding: "utf8", ...options, env: { ...env, ...options.env } });
  const git = (args, options) => {
    const result = run(args, options);
    assert.equal(result.status, 0, result.stderr);
    return result.stdout;
  };
  git(["config", "--global", "user.name", "Test"]);
  git(["config", "--global", "user.email", "test@example.com"]);
  git(["config", "--global", "hook.strip-claude-trailers.event", "commit-msg"]);
  git(["config", "--global", "hook.strip-claude-trailers.command", `bash '${script}'`]);
  git(["init", "-q"]);
  const message = () => git(["log", "-1", "--format=%B"]).trimEnd();
  const commit = (text, args = []) => {
    git(["commit", "-q", "--allow-empty", ...args, "-F", "-"], { input: text });
    return message();
  };
  const hook = (dir, name, body) => {
    mkdirSync(join(repo, dir), { recursive: true });
    writeFileSync(join(repo, dir, name), `#!/bin/sh\n${body}\n`, { mode: 0o755 });
  };
  return { repo, run, git, commit, message, hook };
}

for (const [name, line] of [
  ["plain", claude],
  ["with a model name", "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>"],
  ["with a context suffix", "Co-Authored-By: Claude Opus 5.6 (1M context) <noreply@anthropic.com>"],
  ["in another case", "co-authored-by: CLAUDE <NoReply@Anthropic.com>"],
  ["with a CRLF ending", `${claude}\r`],
  ["footer", footer],
  ["footer without emoji or link", "Generated with [Claude Code]"],
]) {
  test(`removes the Claude line: ${name}`, (t) => {
    assert.equal(makeRepo(t).commit(`fix: a thing\n\nBody text.\n\n${line}\n`), "fix: a thing\n\nBody text.");
  });
}

test("keeps other co-authors and trailers", (t) => {
  const { commit } = makeRepo(t);
  assert.equal(
    commit(`chore: bump\n\n${footer}\n\n${renovate}\n${claude}\nSigned-off-by: Test <test@example.com>\n`),
    `chore: bump\n\n${renovate}\nSigned-off-by: Test <test@example.com>`,
  );
});

for (const [name, text] of [
  ["no trailer", "feat: add é and 日本語\n\nBody.\n\n- one\n- two"],
  ["Claude in prose", "docs: explain Claude setup\n\nClaude Code reads CLAUDE.md. Generated with [Claude Code] lines are removed.\nThe hook drops Co-Authored-By: Claude <noreply@anthropic.com> trailers."],
  ["a quoted trailer", `docs: show the trailer\n\n    ${claude}\n> ${footer}`],
  ["a person called Claude", "fix: x\n\nCo-authored-by: Claude Martin <claude@example.com>"],
  ["a name that starts with Claude", "fix: x\n\nCo-authored-by: Claudette <noreply@anthropic.com>"],
  ["nothing but the trailer", claude],
]) {
  test(`leaves the message alone: ${name}`, (t) => {
    assert.equal(makeRepo(t).commit(text), text);
  });
}

test("keeps a trailer-only message when the editor leaves comments", (t) => {
  const { git, message } = makeRepo(t);
  git(["commit", "-q", "--allow-empty", "-e", "-m", claude], { env: { GIT_EDITOR: "true" } });
  assert.equal(message(), claude);
});

test("strips on amend and leaves no temporary files", (t) => {
  const { repo, commit } = makeRepo(t);
  commit("fix: first");
  assert.equal(commit(`fix: second\n\n${claude}`, ["--amend"]), "fix: second");
  assert.deepEqual(readdirSync(join(repo, ".git")).filter((f) => f.startsWith("COMMIT_EDITMSG")), ["COMMIT_EDITMSG"]);
});

test("exits 0 when the message file is missing or not given", () => {
  for (const args of [[], ["/nonexistent/COMMIT_EDITMSG"]]) {
    assert.equal(spawnSync("bash", [script, ...args]).status, 0);
  }
});

for (const [name, dir] of [
  [".git/hooks", ".git/hooks"],
  ["a repo-local core.hooksPath (husky)", ".husky"],
]) {
  test(`repo hooks still run from ${name}`, (t) => {
    const { repo, run, git, commit, hook } = makeRepo(t);
    if (dir !== ".git/hooks") git(["config", "core.hooksPath", dir]);
    const events = ["pre-commit", "prepare-commit-msg", "commit-msg", "post-commit"];
    for (const event of events) hook(dir, event, `echo ${event} >>ran.log`);
    assert.equal(commit(`fix: a thing\n\n${claude}`), "fix: a thing");
    assert.deepEqual(readFileSync(join(repo, "ran.log"), "utf8").trim().split("\n"), events);

    hook(dir, "pre-push", "touch pushed");
    git(["init", "-q", "--bare", "../remote.git"]);
    git(["push", "-q", "../remote.git", "HEAD:main"]);
    assert.ok(existsSync(join(repo, "pushed")));

    hook(dir, "commit-msg", "exit 1");
    assert.notEqual(run(["commit", "--allow-empty", "-m", "fix: rejected"]).status, 0);
  });
}
