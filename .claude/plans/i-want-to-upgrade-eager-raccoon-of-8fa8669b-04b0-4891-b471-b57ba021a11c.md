# Upgrade sbx v0.54.0 → v0.56.0, and load the kit instructions at startup

## Context

The repo pins sbx v0.54.0. The target is v0.56.0. The release notes for
v0.54.1, v0.55.0, v0.55.2 and v0.56.0 were read in full, plus the kit-spec
notes for m.13 and m.14.

**Is the #878 fix relevant here? Yes.** There is no workaround to delete (the
user's comment on #878 was about another repo), but this repo has the bug:

- All four kits declare `agent-context@2`, and their comments say the body is
  "always placed inline". It is not.
- In the live sbxclaude sandbox (v0.54.0), `~/.claude/CLAUDE.md` does not hold
  our rules. It links to `~/.claude/kits-agent-context/sbxclaude.md` and says to
  read that "only when a kit becomes relevant".
- Of 22 Claude sessions since 2026-11-19, 2 opened that file.
- Progressive is still the default in v0.56.0. The kits must opt in with
  `delivery: inline`.
- The pinned kit-spec m.12 schema rejects `delivery`
  (`additionalProperties: false`). m.13 accepts it, and m.13 is what the
  v0.56.0 binary bundles. So the frontend and `kit-tck` move to **m.13**, not
  m.14 (repo rule: match the version the pinned sbx bundles).

`kits/sbxpi/files/home/.pi/agent/APPEND_SYSTEM.md` stays. It predates #878 and
is a deliberate backup in case Pi's guard extension is unregistered.

## Release-note items that touch this repo

| Change | Effect here |
| --- | --- |
| `delivery: inline` (0.55) | Add to all four kits |
| `sbx rm` refuses a running sandbox (0.55) | User decision: wrapper `rm` unchanged; docs and hints say stop first |
| Host credentials need HTTPS (0.55) | None: GitHub and OpenRouter use HTTPS; Ollama uses no host credential |
| Bindings without approved destinations count as missing (0.55) | GitHub and OpenRouter are optional, so a create succeeds without them. Host check uses secrets stored before the upgrade |
| `DOCKER_SANDBOXES_*` env vars dropped (0.55) | The repo sets none, but a user may: one who requires signed kits that way silently loses it. Upgrade note |
| Sensitive host paths refused as mounts (0.55) | Default paths should be fine (host check). Running the wrapper from `$HOME`, or an `XDG_STATE_HOME` inside sbx's own folders, can be refused. Upgrade note |
| Failed kit startup command returns HTTP 422 (0.56) | `docs/setup.md` says it is only a warning. Recheck on the host |
| `WORKSPACE_DIR`, `SANDBOX_ID` etc. set by sbx itself (0.56) | Hooks already request `WORKSPACE_DIR` through `env:`. `tests/toolchain_test.sh` overwrites `SANDBOX_ID` with the name; fix |
| `sbx kit add` deprecated (0.56) | None: not used |

## Changes

### 1. Pins

| What | New value | Where |
| --- | --- | --- |
| sbx | `v0.56.0` | `kits/*/*.dockerfile`, `.github/workflows/release.yml`, `tests/toolchain_test.sh`, `docs/toolchain.md` |
| sbx SHA-256 amd64 (= generic Linux asset) | `4fae2e0517af832b9a202ca1d26fa59292ee58be312559cc9b2225e29b455ed8` | recipes, `SBX_SHA256` in `release.yml` |
| sbx SHA-256 arm64 | `a4d4bd73f543b4e1a31804f3c48569c51311aebeec94eb72096d98fc68ff6985` | recipes |
| kit-tck | `3.0.0-m.13` | recipes, `ci.yml`, `release.yml`, `scripts/validate-kit.sh` URL, `tests/toolchain_test.sh`, `docs/toolchain.md` |
| kit-tck SHA-256 amd64 | `9aaf699a662e55c35a2930dd4778a7f4e2317b563d64cc9d21622e6bac6f744c` | recipes, `ci.yml`, `release.yml` |
| kit-tck SHA-256 arm64 | `5da07a878f6d9b24f54c21eb8e047185e378deb4680196750e2c80b5c675828e` | recipes |
| frontend (`# syntax=`) | `docker/sandbox-kit:3@sha256:922fd778877714b2353de978c4993b81fe2e1908793630205eedbd7229ca0a1f` | all 4 kits, both mixins, `docs/toolchain.md` |

The four recipes stay byte-identical (`make lint` checks it). Update the
"v0.54.0 bundles m.12" comments in the descriptors.

The comments in `ci.yml` and `scripts/validate-kit.sh` say v0.54.0 cannot check
a v3 source kit without its daemon. The plan review ran v0.56.0 and got the same
error ("no kit builder configured"). Confirm with the downloaded binary, then
update the version in both comments. Buildx plus `kit-tck` stays.

### 2. Inline instructions

In each `kits/<kit>/<kit>.yaml`:

```yaml
  - type: com.docker.sandbox/agent-context@2
    config:
      delivery: inline
      content: |
```

Fixed value, no kit argument. Rewrite the comment above it: mixin guidance is
progressive by default, and these rules apply to every task, so it must be
inline. The bodies do not change.

### 3. Tests

- `tests/toolchain_test.sh`: for each kit, assert that the startup profile holds
  a distinctive line from our body. No check that the side file is gone: m.13
  does not promise that, and a leftover copy is harmless. Use the paths Docker's
  workloads declare: `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`,
  `~/.pi/agent/AGENTS.md`, `/home/agent/workspace/AGENTS.md` (Cursor).
  For Cursor this proves only that sbx wrote the file, not that Cursor reads it:
  the wrapper's project root is `$WORKSPACE_DIR`, not `/home/agent/workspace`.
  The host check below covers that.
- Same file: `REBUILD_HINT`, `MOUNT_HINT` and the separate "no GitHub token was
  bound" message gain the stop step, with the real sandbox name.
- Same file: derive `KIT_NAME` from `${SANDBOX_NAME:-$(hostname)}` directly and
  drop the `SANDBOX_ID` assignment.
- `tests/lifecycle_test.sh`: already uses `sbx rm --force`, so only the
  v0.54.0 comment in case 7 changes, once the host run confirms the message.

### 4. `rm` on a running sandbox

- `scripts/sbxagent`: `rm` itself is unchanged and never passes `--force`. The
  help line says the sandbox must be stopped. The host-Chrome error
  (`remove it first (sbx rm …)`) adds `sbx stop`. Adjust
  `tests/sbxagent_test.sh` if it matches that text.
- Docs: put `sbx stop "$(sbx<agent> name)"` before `rm` in `README.md`,
  `docs/toolchain.md`, `docs/setup.md`, `docs/agents.md`,
  `docs/host-chrome.md` and `AGENTS.md`.
- `docs/published-kits.md` has no wrapper, so there it is `sbx stop kit-test`,
  then `sbx rm kit-test`.

### 5. Version text and changelog

- `README.md`, `docs/published-kits.md`: this checkout, and kit releases after
  0.5.1, need v0.56.0. Release 0.5.1 is built for v0.54.0, and 0.4.14 for
  v0.50.0. The published `latest` is still 0.5.1, and this wording stays true
  before and after the next release.
- `docs/setup.md`: a short "Upgrading sbx to v0.56.0" note. Save any
  `DOCKER_SANDBOXES_*` overrides with `sbx settings set` before upgrading (link
  the v0.55.0 table, name `kit.requireSignature`). Run the wrapper from a project
  folder, not `$HOME`. Keep a custom `XDG_STATE_HOME` outside sbx's own folders.
- `docs/setup.md`: correct the "only a warning" sentence if the host check below
  shows otherwise.
- `CHANGELOG.md` under `## [Unreleased]`:
  - Changed: sbx v0.56.0 required; kit-spec m.13; stop before `rm`; link to the
    upgrade note.
  - Fixed: in local sandboxes the kits' instructions now load at startup
    (docker/sbx-releases#878). Re-create sandboxes to get it. Name only the
    agents that pass the host check.
- `VERSION` and the kits' `version:` stay at 0.5.1. Cutting a release is a
  separate step.

## Verification

In the sandbox (its own `sbx` and `kit-tck` are the old ones):

1. Download sbx v0.56.0 and kit-tck m.13 into the scratchpad, check the
   SHA-256, and put them first on `PATH`.
2. `make lint`
3. `env -u SBXAGENT_LITE -u NETWORK_ALLOWLIST make test-unit`
4. `make validate`. Also confirm m.12 rejects `delivery`, so the bump is needed.
5. `git diff --summary` shows no file-mode changes.

On the host (the user runs these, after upgrading sbx to v0.56.0). For each
agent in claude, codex, cursor, pi:

```bash
sbx stop "$(./scripts/sbxclaude name)"
./scripts/sbxclaude rm
NETWORK_ALLOWLIST=true SBXAGENT_LITE=false ./scripts/sbxclaude create
NETWORK_ALLOWLIST=true SBXAGENT_LITE=false make test-toolchain AGENT=claude
make test-lifecycle AGENT=claude
```

Then repeat with `NETWORK_ALLOWLIST=false`, with `SBXAGENT_LITE=true`, and once
with no GitHub secret and `EXPECTED_GITHUB=unbound`, as `AGENTS.md` requires.
Every create also proves that m.13's changed `@1`/`@2` selection still composes
with Docker's workloads.

Extra host checks:

1. **Cursor really reads the rules.** In a throwaway project with its own
   `AGENTS.md` holding a made-up rule, start `sbxcursor`. In a fresh session, ask
   it to quote, without opening any file, the made-up rule and our "Prefer `rg`
   over recursive `grep`" line. It must know both, and the project's `AGENTS.md`
   must be unchanged. Stop, start, and ask again in a new session.
2. **Old secrets still work.** Do not set the secrets again after upgrading.
   `make test-toolchain` covers GitHub with a real login. For OpenRouter, run one
   `pi -p` prompt in `sbxpi`.
3. **Only one host-Chrome sandbox.** With Chrome closed, so port 9222 is free:
   create `sbxclaude` with `HOST_CHROME_ACCESS=true` and run
   `EXPECTED_HOST_CHROME_ACCESS=true make test-toolchain AGENT=claude`. Then
   `HOST_CHROME_ACCESS=true ./scripts/sbxcodex create` must fail and name the
   Claude sandbox, both while that one runs and after `sbx stop`. The Codex
   sandbox must not exist beforehand. This checks the wrapper against real
   `sbx inspect` output.
4. **Failing startup step.** Start a throwaway sandbox with a throwaway mixin
   whose startup command is `exit 1`. Note whether `sbx run` only warns.

The work is not done until those pass. If inline delivery fails for an agent,
Cursor included, report it upstream and let the user decide; no fallback is added.

No commit or push: changes are staged and a commit message is drafted.
