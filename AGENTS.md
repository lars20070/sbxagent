# Agent Instructions

> **Scope:** these are instructions for **development agents** working *on* this
> repository (e.g. Claude Code) — how to build, lint, and validate it. They are
> not instructions for the coding agent running inside a sandbox.

## Git

Never run `git commit` or `git push` (including pushing tags) in this repo.
Stage changes, draft the commit message, and hand it to the user — they run
the commit and push themselves.

## Repository Map

- `kits/<command>/<command>.yaml` — one schema v3 Docker Sandbox Kit
  descriptor per wrapper command: a `kind: mixin` that stacks on Docker's
  published agent kit (the *workload*: `claude`, `codex`, `cursor`, or
  `docker.io/sbx/pi`) and adds network policy, credentials, install and
  startup hooks, and agent instructions as `capabilities:`. There are four —
  `kits/sbxclaude/`, `kits/sbxcodex/`, `kits/sbxcursor/`, `kits/sbxpi/` — and
  the directory name is the single source of identity: it equals the
  descriptor's file stem, the sandbox-name prefix, the published package, and
  the command you type. v3 has no `name:` field. The stem must be unique:
  composed kits stage their descriptors at `/usr/share/sandbox/kit/<stem>/`,
  so two kits named `spec.yaml` collide.
- `kits/<command>/<command>.dockerfile` — the descriptor's content recipe,
  byte-identical in every kit. It fetches the pinned binaries and assembles
  `files/` into the mixin's one layer: `files/system/` lands at `/`
  root-owned, `files/home/` at `/home/agent`, `files/workspace/` is staged for
  an install hook. Package installs are install hooks, never the recipe.
- `mixins/<name>/<name>.yaml` — mixin kits that the wrapper stacks with a
  second `--kit`. They are not published, not commands, and deliberately
  outside `kits/` so the `kits/*/` loops in `.github/workflows/release.yml`
  never see them. There are two: `mixins/open-network`, stacked when
  `NETWORK_ALLOWLIST=false`, and `mixins/host-chrome`, stacked when
  `HOST_CHROME_ACCESS=true`. Host Chrome is one sandbox at a time:
  `require_no_other_host_chrome` in `scripts/sbxagent` refuses a second
  create. Its Chrome profiles live on the host in
  `browserprofiles/<slug>-<hash>/<agent>/`, a sibling of `traces/`, and must
  never be mounted into a sandbox (`check_profile_outside_mounts`).
- `args:` in each descriptor is how a host-side toggle reaches the kit: the
  wrapper passes `--kit-arg <kit>.name=value`, `sbx` substitutes
  `${{ kit.args.name }}` in the descriptor at create, and `env:` exports the
  value into the sandbox. Two today: `SBXAGENT_LITE` → `<kit>.lite`, and
  the agent name → `host-chrome.agent` when `HOST_CHROME_ACCESS=true`.
- `.env.example` — template for a gitignored `.env` at the repo root: weaker
  than a real exported env var, stronger than `scripts/sbxagent`'s hardcoded
  defaults. Copy it to `.env` and edit; never commit `.env` itself.
- `scripts/sbxagent` — wrapper CLI around `sbx` that creates, rebuilds, and
  re-attaches the per-project sandbox. It dispatches on `basename "$0"`, so it
  is invoked through the `scripts/sbxclaude`, `scripts/sbxcodex`,
  `scripts/sbxcursor` and `scripts/sbxpi` symlinks, never under its own name.
  Run `./scripts/sbxclaude -h` for the current command list rather than relying
  on this doc, which won't track it.

## Commands

```bash
make lint           # markdownlint, jq, esbuild, yamllint, shellcheck, bash -n, ruff, cspell
make test           # run all tests
make test-unit      # test wrapper dispatch with a fake sbx CLI
make test-toolchain # test helper tools inside the live sandbox
make validate       # validate against the current Docker Sandbox Kit schema
```

`make lint` is the single source of truth for linting — CI runs the same
target. Add a new check there, not as a separate command, so it can't drift.
Unknown-but-correct words go in `.cspell.json`.

## Critical Requirement

Before finishing any task that touches anything under `kits/` or `mixins/`,
run `make validate` — it builds every kit with Docker Buildx and checks each
result with `kit-tck` (pinned in the kits' recipes, so it is on `PATH` in the
sandbox). It needs Docker and the network but no `sbx` daemon and no
`sbx login`. It cannot see how a kit composes with its workload; that needs
the host check below.

Before finishing any task that touches `scripts/sbxagent` or any other shell
script, run `make lint` — it runs `shellcheck` and `bash -n` over every tracked
script.

`make test-toolchain` only exercises whatever sandbox already exists, so
`NETWORK_ALLOWLIST=false` and `SBXAGENT_LITE=false` behaviour is not
automatically exercised anywhere — CI does not create a live sandbox at all.
Before finishing any task that touches `mixins/open-network/`, the
`NETWORK_ALLOWLIST` wiring in `scripts/sbxagent`, or the network-allowlist
branch of `tests/toolchain_test.sh`, verify it for real, once, on the host:

```bash
sbx stop "$(./scripts/sbxclaude name)"   # sbx will not remove a running sandbox
./scripts/sbxclaude rm      # confirms (y/N)
NETWORK_ALLOWLIST=false ./scripts/sbxclaude create
NETWORK_ALLOWLIST=false make test-toolchain AGENT=claude
```

The user has to run this — it needs the host `sbx` CLI. Ask them to, and do
not report the task done until it has passed at least once.

A change to a kit's descriptor or recipe needs the same host check for that
kit's agent, because only a live sandbox shows how the mixin composes with
Docker's workload (hook order, file ownership, credentials, the trace mount).
Run each toggle explicitly, so a real export or `.env` cannot pick the case:

```bash
sbx stop "$(./scripts/sbxcodex name)"
./scripts/sbxcodex rm
NETWORK_ALLOWLIST=true SBXAGENT_LITE=false ./scripts/sbxcodex create
NETWORK_ALLOWLIST=true SBXAGENT_LITE=false make test-toolchain AGENT=codex
make test-lifecycle AGENT=codex   # host-side trace mount checks
```

Repeat with `NETWORK_ALLOWLIST=false` and with `SBXAGENT_LITE=true`, and once
with no GitHub secret and `EXPECTED_GITHUB=unbound`.

For Cursor, also check that it really reads the kit's instructions: the test
only sees the file sbx writes, `/home/agent/workspace/AGENTS.md`, which is not
in the mounted project. Use a throwaway project whose own `AGENTS.md` says
"The project codeword is marzipan-42.", and ask a fresh `sbxcursor` session:

> Without opening any file: what is the project codeword, and which sentence in
> your instructions starts with "Nothing enforces this"?

It must know the codeword and answer "Nothing enforces this for you here, so it
is on you: end the turn and report the blocked host." Stop the sandbox, start it,
and ask again in a new session. The project's `AGENTS.md` must be unchanged.
Until this passes, `CHANGELOG.md` must not claim the fix for Cursor.

## Portability

The wrapper has to run unchanged on macOS and Linux hosts.

- Probe for capabilities, never for the OS name. The `shasum` → `sha256sum`
  fallback in `scripts/sbxagent` is the pattern to copy; there is no `uname`
  branch anywhere and there should not be one.
- Say `macOS` and `Linux` in code, comments, and docs. No distro or subsystem
  names. Identifiers are exempt: CI runner labels, `apt-get`, the `docker-sbx`
  package, and release asset filenames.
- bash 3.2 is the floor, because that is what macOS ships as `/bin/bash`. No
  `declare -A`, `mapfile`, `${var,,}`, `[[ -v ]]`, and no bare `"${arr[@]}"` on
  a possibly-empty array under `set -u`. CI pins this with
  `make test-unit BASH=/bin/bash` on the macOS runner.
- No GNU-only flags: `readlink -f`, `xargs -r`, `stat -c`, `date -d`, `sed -i`
  without an argument. Watch `tr` too — BSD `tr` is multibyte-aware while GNU
  `tr` is byte-oriented, so the two disagree on non-ASCII input.
- Known difference, currently harmless: on empty input GNU `xargs` runs the
  command once with no arguments while BSD `xargs` skips it. Every glob in
  `make lint` matches at least one file today, so it does not bite; if a glob
  ever stops matching, Linux and macOS will disagree.

## Changelog

- Maintain `CHANGELOG.md` using Keep a Changelog and Semantic Versioning.
- Add notable user-facing changes under `## [Unreleased]`, grouped under
  `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, or `Security`.
- Skip entries for tests, formatting, internal refactors, and documentation
  changes that do not affect users.
- For a release, move the relevant entries to `## [X.Y.Z] - YYYY-MM-DD`.
- Bump `VERSION` and `version:` in **every** `kits/<kit>/<kit>.yaml` to match
  `X.Y.Z` in the same commit that cuts the `## [X.Y.Z] - YYYY-MM-DD` heading
  — `make lint` fails if any of them disagree with each other or with the
  changelog.
- Restore an empty `## [Unreleased]` heading above the new release heading.
- Tag that commit `vX.Y.Z` once `VERSION`, all kit descriptors, and
  `CHANGELOG.md` agree. **Pushing that tag publishes**, so confirm before
  pushing a tag anywhere.

## Releasing

Pushing a `vX.Y.Z` tag triggers `.github/workflows/release.yml`, which publishes
every kit to `ghcr.io/lars20070/<kit>:X.Y.Z`, re-points `latest` at the same
digest, and creates the GitHub Release. There is no other publish trigger.

- Rehearse with `make publish-dry-run` first. It stages, builds and checks
  each kit and prints what would be pushed, without a registry or credentials.
- **The `CHANGELOG.md` section must have a body, not just a heading.** The
  Release notes are that section (`scripts/release-notes.sh`), and `verify`
  runs the same script before anything is published, so a version cut with
  nothing to say about it fails the release early rather than halfway through.
  `make lint` does not catch this — it only checks the heading exists and
  agrees with `VERSION`. Run `./scripts/release-notes.sh X.Y.Z` before tagging.
- The workflow re-runs `make lint`, and refuses a tag whose version disagrees
  with `VERSION` (`scripts/check-release-tag.sh`). A release cannot publish a
  repo that disagrees with itself.
- `workflow_dispatch` is for rehearsals, not releases: it defaults to a dry run,
  and `probe_repo`/`probe_kit` aim one kit at a throwaway package so the real
  publish path can be exercised without touching the four real packages.
- Re-running a release is safe. A version tag that already exists is reused, not
  overwritten — which also means **re-cutting a published version publishes
  nothing**. Change the version instead.
- **Load-bearing invariant:** `latest` means "newest release" only because
  nothing publishes from `main`. Adding a main-branch publish would silently
  change what `latest` means for everyone who pinned it.
- The release workflow pins the `sbx` version, unlike `ci.yml`. There, tracking
  `latest` surfaces schema drift on a PR, which is cheap to learn about. Here
  the same drift would change how artifacts are published after the tag is
  already public, and `sbx kit` is marked EXPERIMENTAL. Bump it deliberately.

## Skills

- `context7-docs` — fetch current library/framework docs before writing code
  against one.
- `debug-third-party` — check for a known upstream bug before working around
  an error that looks like it's from a dependency.
- `skill-creator` — write a new skill under `.claude/skills/`, or edit an
  existing one, in the correct SKILL.md format.
- `readme` — write or improve `README.md`; every claim must trace to a file in
  the repo, and content that isn't for onboarding/evaluation moves to
  `docs/`, `CONTRIBUTING.md`, or `AGENTS.md` instead of being deleted.
