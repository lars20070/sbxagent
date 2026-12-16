# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.5.3] - 2026-12-16

Maintenance release. The kits are the same as in 0.5.2, apart from the version
number.

### Changed

- The release workflow uses newer pinned actions: `oras-project/setup-oras`
  `2.0.3` → `2.0.4` and `docker/login-action` `4.7.0` → `4.8.0`.

### Fixed

- Publishing a kit could, in rare cases, stop with a registry error when the
  version was simply not published yet.

## [0.5.2] - 2026-12-10

### Changed

- `sbx` v0.56.0 is now required, up from v0.54.0
  ([v0.55.0](https://github.com/docker/sbx-releases/releases/tag/v0.55.0),
  [v0.56.0](https://github.com/docker/sbx-releases/releases/tag/v0.56.0)). The
  kits move to kit-spec `v3.0.0-m.13`, the version it bundles. Read
  [Upgrading to sbx v0.56.0](docs/setup.md#upgrading-to-sbx-v0560) first: `sbx`
  no longer reads most `DOCKER_SANDBOXES_*` variables.
- Stop a sandbox before `sbx<agent> rm`. `sbx` now refuses to remove a running
  one.
- mermaid-cli `11.17.0` → `12.2.0` (`SBXAGENT_LITE=false` only). Diagrams look
  different: Mermaid 12 has a new default layout and theme. Set `layout: dagre`,
  `theme: default` and `look: classic` in a diagram's config to go back to the
  Dagre layout and classic styling. Sizes can still differ from before, so check
  diagrams that must fit a fixed space. `mmdc` flags changed too:
  - PDFs now fit the diagram by default. Remove `--pdfFit`, which is gone. To
    keep the old default page size, pass `--pdf-paper-format Letter`.
  - `--size` replaces `--width` and `--height`. It is a single limit, not a
    separate page width and height: the longer side of a PNG, or the maximum
    width of an SVG.
- `github-mcp-server` `1.12.2` → `2.3.0`, with new SHA-256 digests.
- Ruff `0.16.8` → `0.17.7`. Its default rules changed, and it assumes Python
  3.11 instead of 3.10 when a project names no version.
- Minor pin bumps: markdownlint-cli2 `0.23.3` → `0.24.2`, CSpell `10.3.3` →
  `10.7.0` (CI installs the same two), Playwright `1.63.0` → `1.65.2`
  (`SBXAGENT_LITE=false` only), the Context7 MCP server `4.1.1` → `4.9.9` in
  every sandbox and host MCP config, and Pi's Context7 package `0.1.3` →
  `0.2.0`.

### Fixed

- `sbxclaude`, `sbxcodex` and `sbxpi`: the kit's instructions, such as reporting
  a blocked host instead of working around it, are now in the file the agent
  loads at startup
  ([docker/sbx-releases#878](https://github.com/docker/sbx-releases/issues/878)).
  Before, the agent only saw a link to them and rarely opened it. This applies to
  local sandboxes; re-create yours to get it. `sbxcursor` is not fixed: `sbx`
  writes its file outside the mounted project, and Cursor does not load it there.

## [0.5.1] - 2026-11-19

### Changed

- Host Chrome profiles are now one per project and agent, in
  `~/.local/state/sbxagent/browserprofiles/<slug>-<hash>/<agent>/`, laid out
  like the session traces. *Motivation:* one shared profile mixed logins and
  tabs from every project. The wrapper creates both folders with mode `0700`
  and refuses to run if either is a symlink.
- Only one sandbox can use host Chrome at a time. A create with
  `HOST_CHROME_ACCESS=true` now fails, before it makes anything, while
  another sandbox created with host Chrome still exists or something already
  listens on host port 9222. *Motivation:* every sandbox with the rule could
  drive whatever Chrome listens on 9222.
- Upgrading from 0.5.0: revoke the old `localhost:9222` rule, quit Chrome,
  remove your host-Chrome sandboxes and create one again. The new profile
  starts empty; the old `browserprofile/` folder stays until you delete it.
  See [docs/host-chrome.md](docs/host-chrome.md#upgrading-from-050).

## [0.5.0] - 2026-11-19

**Why this release exists.** From `sbx` v0.51.0, Docker runs its agents from
its own published kits and no longer lets a kit build on one with `extends:`.
Every kit in this repository was built on `extends:`, so none of them load on
a current `sbx`. This release moves all four kits to the new kit format (a
"mixin" that stacks on Docker's kit) and requires `sbx` v0.54.0. The work
below follows from that move. The one new feature, host Chrome access, is
built on the same mixin mechanism.

### Added

- `HOST_CHROME_ACCESS=true` lets the agent drive a Chrome on the host over the
  Chrome DevTools Protocol, through the new `mixins/host-chrome` kit (all four
  agents). *Motivation:* the sandbox's own headless Chromium has no logins, so
  the agent could not work in sites where you are already signed in. The
  wrapper prints the two host-side commands: one `sbx policy allow` rule for
  `localhost:9222` and the Chrome launch line. Opt-in and create-time only;
  see [docs/host-chrome.md](docs/host-chrome.md). Verified on macOS; Linux
  hosts are untested.
  - Chrome runs with its own profile in
    `$XDG_STATE_HOME/sbxagent/browserprofile`, never your everyday one. The
    wrapper refuses to start if that folder overlaps anything it mounts into
    the sandbox.
  - Inside the sandbox, `socat` forwards `localhost:9222` through the sandbox
    proxy and the Playwright MCP server (`playwright`) talks to it.
  - What you grant: the agent controls the whole Chrome profile (tabs,
    cookies, logins), and the browser's own requests are not limited by the
    sandbox network allow list. Use a dedicated profile.
- `scripts/validate-kit.sh`, the check behind `sbx<agent> kit validate` and
  `make validate`: it builds the kit with Docker Buildx and checks the result
  with `kit-tck`.
- The release workflow builds each kit for `linux/amd64` and `linux/arm64`
  with QEMU and Buildx, checks it with a checksum-verified `kit-tck`, and
  uploads that same build with `oras`. CI does the same build and check on
  every pull request.

### Changed

- `sbx` v0.54.0 is now required, up from v0.50.0
  ([v0.51.0](https://github.com/docker/sbx-releases/releases/tag/v0.51.0),
  [v0.53.0](https://github.com/docker/sbx-releases/releases/tag/v0.53.0),
  [v0.54.0](https://github.com/docker/sbx-releases/releases/tag/v0.54.0)).
  Since v0.51.0, `sbx` runs its agents from Docker's published kits and no
  longer lets a kit build on one with `extends:`, so the old kits no longer
  load.
- All four kits are now schema v3 mixins on Docker's own agent kits (`claude`,
  `codex`, `cursor` and `docker.io/sbx/pi`) instead of standalone kits. Those agent
  kits run on Docker Hardened Images (Debian 13), and they track Docker's
  latest releases, so Pi is no longer pinned to one version. A published kit
  now runs as `sbx run claude --kit ghcr.io/lars20070/sbxclaude:<version>`
  (likewise `codex`, `cursor`, and `docker.io/sbx/pi` for `sbxpi`).
- Kit files were renamed and reorganized. Each kit's descriptor is now
  `kits/<kit>/<kit>.yaml` (was `spec.yaml`), next to a `<kit>.dockerfile`
  recipe that fetches the pinned tools and assembles `files/`. A kit's name is
  its directory name; v3 has no `name:` field. The mixin `open-network` was
  renamed the same way. `make lint` now fails on a leftover `spec.yaml`, a
  descriptor name used twice (composed kits would collide), or a recipe that
  differs between kits.
- The wrapper passes the kit as `--kit <kit>` plus Docker's agent kit as the
  positional operand, and the `lite` toggle as `--kit-arg <kit>.lite=...`.
  `SBXAGENT_LITE`, `NETWORK_ALLOWLIST` and `HOST_CHROME_ACCESS` behave as
  before.
- The wrapper no longer runs `sbx kit validate` before creating a sandbox.
  `sbx` v0.54.0 cannot check a v3 kit without its daemon, so that step could
  not stay.
- Agent traces reach the host through a direct mount onto the agent's own
  trace folder, set up by the wrapper. *Motivation:* before, each kit ran a
  script at start that bind-mounted the host folder over the trace path, and
  when that script failed the agent refused to start (or traces were lost).
  Now nothing inside the sandbox has to run, so `mount-state.sh` and its
  tests are gone. Traces already on the host carry over. The folders are
  `projects` (Claude Code and Cursor) and `sessions` (Codex and Pi) under the
  agent's state folder.
- Existing sandboxes keep their old setup when you reattach. To upgrade one,
  first check its traces are in the host state folder and copy out anything
  that lives only inside it, then run `sbx<agent> rm` and `sbx<agent>`. `sbx`
  may also ask you to approve the kits' permissions again.
- The `github` and `openrouter` credentials are optional: a sandbox is
  created even when no secret is bound. Docker's Pi kit also asks for an
  optional Anthropic credential and allows Anthropic's API.
- `sbxpi`'s Pi settings and MCP config templates moved to
  `/usr/local/share/sbxagent/pi/` and are merged into Pi's config at start,
  because Docker's Pi kit now owns `~/.pi`.
- The CI `validate` job runs on Linux only and needs Docker, because the
  macOS runners have none. The wrapper's unit tests still run on both.
- A published kit's SLSA provenance now comes from Docker Buildx and sits
  inside the kit's image index, one attestation per platform. Read its source
  commit with `docker buildx imagetools inspect` (see
  `docs/published-kits.md`); `sbx kit provenance` does not find it.

### Fixed

- The GitHub token is set in `sbx<agent> exec` sessions too, not only in the
  agent session the old entrypoint started.
- `sbxcodex exec gh` uses the proxy-managed GitHub credential directly. A
  small `gh` wrapper in the kit passes `GITHUB_PERSONAL_ACCESS_TOKEN` on as
  `GH_TOKEN` when you have set neither.
- The release workflow's probe check looked for `kits/<kit>/spec.yaml`, which
  no longer exists; it now looks for `kits/<kit>/<kit>.yaml`.

### Removed

- `sbx<agent> kit validate` no longer runs offline. It builds the kit with
  Docker and checks it with `kit-tck`, because `sbx` v0.54.0 cannot check a
  kit in the new format without its daemon.
- `mount-state.sh` and `tests/mount_state_test.sh` in every kit, replaced by
  the wrapper's direct trace mount (see "Changed").
- The dev-only mirrors `kits/network-block.jq` and `kits/network-block.ts`.
  Each kit's recipe now ships the guard as a real file under
  `files/system/`, so `make lint` checks the shipped copy directly
  ([docker/sbx-releases#581](https://github.com/docker/sbx-releases/issues/581)).
  The jq filter still exists once per kit, because a kit can only build from
  its own folder; `make lint` fails if the copies differ.

### Security

- The network-block guard now prints a `sbx policy` command only for a plain
  host name, with an optional port. A host in a block message that holds shell
  syntax, a policy wildcard such as `**`, or a leading `-` gets a stop notice
  that points to `sbx policy ls --wide` and `sbx policy log` instead. The host
  comes from tool output, which a fetched page can influence.

## [0.4.14] - 2026-10-27

### Security

- `sbx` v0.50.0 is now required, up from v0.49.2
  ([release notes](https://github.com/docker/sbx-releases/releases/tag/v0.50.0)).
  It hardens the host side of the sandbox: host Git commands no longer run
  programs a sandbox configured through the workspace's `.git` directory,
  `sbx cp` rejects symlinks that escape the workspace through an alternate
  host path, browser, clipboard and self-update helpers only run from trusted
  system locations, and MCP OAuth blocks cross-origin credential redirects.
  The first `sbx<agent>` after upgrading rebuilds the local kit once.

## [0.4.13] - 2026-10-22

### Changed

- `sbxpi` runs Pi `1.4.0`, up from `1.3.0`. Compaction and branch summaries
  now use the model's own output limit, so `compaction.reserveTokens` only
  decides when compaction starts. The kit's override for
  `ollama/qwen2.5-coder:7b` keeps working unchanged. Everything else that
  changed upstream is in
  [Pi's changelog](https://github.com/earendil-works/pi/blob/v1.4.0/packages/coding-agent/CHANGELOG.md).
- `read-pi-session-traces` reads Pi `1.4.0` traces. The trace format did not
  change, so older traces read the same way.
- `sbx<agent>` and `sbx<agent> create` now pass `--pull always` when they
  create a sandbox, so `sbx` refreshes the images the current kit selects
  instead of reusing a stale cached copy. A digest-pinned image, like
  `sbxpi`'s, still only changes with a new release. Re-attaching to an
  existing sandbox does not pull.

### Security

- `sbx` v0.49.2 is now required, up from v0.49.1. It is Docker's response to
  the
  [eMudhra certificate authority compromise](https://docs.docker.com/security/security-announcements/#docker-sandboxes-response-to-emudhra-ca-compromise)
  ([release notes](https://github.com/docker/sbx-releases/releases/tag/v0.49.2)).
  Docker rebuilt its base images with updated CA certificates. Upgrading the
  host `sbx` alone does **not** fix sandboxes that already exist. For every
  agent you use, save any files and unpushed commits that live only inside
  the sandbox, then recreate it:

  ```bash
  ./scripts/sbx<agent> rm
  ./scripts/sbx<agent> create
  ```

## [0.4.12] - 2026-10-21

### Added

- `sbxpi` runs the GitHub MCP server (`github-mcp-server` `1.12.2`, the same
  SHA-256-pinned binary as the other kits), now that Pi has a built-in MCP
  client (Pi 0.99.0,
  [earendil-works/pi#10040](https://github.com/earendil-works/pi/pull/10040)).
  It is configured in `~/.pi/agent/mcp.json`. Its tools are deferred: Pi's
  `tool_search`, now on by default, loads the ones a task needs. `autoEnableCodemode` is off, so MCP
  does not switch codemode on by itself, but codemode scripts can still call
  the GitHub tools once you enable it. The network-block guard does not
  inspect GitHub MCP results.
- `sbxpi` declares the `github` credential itself, as the other kits inherit
  it from their parent, so `gh`, `git` over HTTPS and Pi's `/share` are now
  authenticated. This needs the `github` secret bound before the sandbox is
  created (see `docs/setup.md`), and so does `make test-toolchain AGENT=pi`.
- `sbxpi` gives the small local `ollama/qwen2.5-coder:7b` model its own
  compaction budget (`reserveTokens` 4096, `keepRecentTokens` 8192). With
  Pi's defaults, its 32K context window compacted at half full and kept
  nearly everything each time.
- `sbxpi`'s `settings.json` and `models.json` declare Pi's published
  `$schema`, for editor completion and validation. Pi itself ignores it.

### Changed

- `sbxpi` runs Pi `1.3.0`, up from `0.84.4`. Pi now comes prebuilt in
  Docker's own Pi image, `docker.io/sbx/pi-image`
  ([`docker/sbx-kits-contrib`](https://github.com/docker/sbx-kits-contrib/tree/main/pi)),
  pinned by digest, instead of a kit-time `npm install -g`. Pi stopped
  shipping a lockfile in 1.0.1
  ([earendil-works/pi#5653](https://github.com/earendil-works/pi/issues/5653)),
  so npm no longer pins Pi's dependencies: the image's install resolved them
  when Docker built it, the digest freezes that result, and Pi's own
  `protobufjs` override is not applied. The digest also freezes the
  `shell-docker` template beneath it, which used to float, so template fixes
  now arrive only with a digest bump. `fd` comes from the image too, as both
  `fd` and `fdfind`. Since Pi 1.0.0 the TUI runs fullscreen by default; set
  `tuiMode` to `"regular"` to keep the terminal's own scrollback. Everything
  else that changed upstream is in
  [Pi's changelog](https://github.com/earendil-works/pi/blob/v1.3.0/packages/coding-agent/CHANGELOG.md),
  0.85.0 to 1.3.0.
- `sbxpi`'s Context7 Pi package is `0.1.3`, up from `0.1.2`. Upstream only
  updated the Next.js examples in its tool descriptions
  ([changelog](https://github.com/upstash/context7/blob/master/packages/pi/CHANGELOG.md)).
- `read-pi-session-traces` reads Pi `1.3.0` traces. `inspect` now counts
  standalone `usage` entries, such as prompt-cache warming, under a new
  `auxiliary` source and in a new `usage.total`; before, that spend was
  silently left out. It also counts a codemode script's inner tool calls
  under `nestedTools`, apart from direct calls. `show` lists system messages
  by section and tool names only, never their prompt text, and marks an entry
  that a later `context_edit` hides or replaces.
- `sbx` v0.49.1 is now required, up from v0.48.0. There was no v0.49.0; see
  the [v0.49.1 release notes](https://github.com/docker/sbx-releases/releases/tag/v0.49.1).
  Among its fixes, `sbxcursor` no longer shows a Workspace Trust prompt for a
  project path that contains characters such as `.` or `_`.
- `sbx<agent> kit validate` and the check before a new sandbox starts now run
  `sbx kit validate --offline`, so they no longer need `sbx login` or a
  running daemon
  ([docker/sbx-releases#685](https://github.com/docker/sbx-releases/issues/685),
  fixed in v0.49.1). Inside a sandbox, `make validate`,
  `sbx kit validate --offline` and `sbx kit inspect --offline` work again.
  `scripts/publish-kit.sh` validates and inspects each kit again instead of
  using `sbx kit pack`.

### Security

- On `sbxpi`, trusting a project now also applies its `.pi/mcp.json`, which
  can add MCP servers or override the kit's — a stdio server is an arbitrary
  command — and switch `autoEnableCodemode` back on. The kit keeps
  `defaultProjectTrust: "ask"`, so Pi asks before a project's config applies.
  See `docs/agents.md`.
- Pi's `/share`, now authenticated on `sbxpi`, uploads the session as a secret
  GitHub gist. A secret gist is unlisted, not private: anyone with the link
  can read it, and the transcript holds everything the session saw. Read a
  session before you share it, and remove the gist with `gh gist delete <id>`
  when you are done.

## [0.4.11] - 2026-10-18

### Changed

- `sbx` v0.48.0 is now required, up from v0.46.0.
- Inside a sandbox, `sbx kit validate` and `sbx kit inspect` need a Docker
  sign-in
  ([docker/sbx-releases#685](https://github.com/docker/sbx-releases/issues/685),
  still open as of v0.48.0). `scripts/publish-kit.sh` and every kit's
  in-sandbox instructions now use `sbx kit pack` as a temporary offline
  schema check instead.
- OpenRouter setup needs one secret, not two, now that
  [docker/sbx-releases#25](https://github.com/docker/sbx-releases/issues/25)
  is fixed for sandbox-scoped GitHub credentials; `docs/setup.md` no longer
  tells you to also register a sandbox-scoped custom secret for
  `OPENROUTER_API_KEY`.
- Trace folders are bound only by each kit's startup step, now that
  [docker/sbx-releases#420](https://github.com/docker/sbx-releases/issues/420)
  is fixed in v0.48.0 (startup steps are replayed after a daemon restart).
  The duplicate `mount-state.sh` call from each kit's entrypoint is gone.

### Removed

- The virtiofs cache workaround, now that
  [docker/sbx-releases#629](https://github.com/docker/sbx-releases/issues/629)
  (virtiofs `link()`/`fsync()`) is fixed in v0.48.0.
- The `sbx kit sign` GHCR-405 exception in `scripts/publish-kit.sh`, now that
  [docker/sbx-releases#553](https://github.com/docker/sbx-releases/issues/553)
  is fixed. A failing `sbx kit sign` now fails the release instead of being
  logged as an expected `NOTICE` and left to `sbx kit verify` alone.

## [0.4.10] - 2026-09-29

### Added

- `read-pi-session-traces`, a repository skill for exploring the Pi session
  traces `sbxpi` preserves (see `docs/traces.md`), however large. Its
  `pi-trace.py` command lists Pi sessions from their headers, searches them,
  shows a bounded slice of one branch around any entry, and inspects a
  session's structure, tools and recorded usage. Output never exceeds a
  character budget, opaque payloads such as images and signatures are never
  printed, and a path a trace names is never opened. It needs Python 3.9 or
  newer. Checked against Pi `0.84.4`.

### Changed

- `sbx` v0.46.0 is now required, up from v0.45.0. Every sandbox ships the
  same version for its offline `sbx kit` commands.
- On a Linux arm64 host, a sandbox now gets at most 16 CPUs by default. This
  cap comes from `sbx` v0.46.0.

## [0.4.9] - 2026-09-21

### Added

- `read-claude-code-session-traces`, a repository skill for reading Claude Code
  JSONL session transcripts: render a session readable, search across session
  history, and account for its tokens and cost. It ships the transcript schema
  as a reference plus `index`, `transcript`, `search` and `audit` scripts, and
  pairs with the session traces the sandboxes already preserve
  (see `docs/traces.md`).

### Changed

- **The message board moved from `messageboard/` to `messageboards/`.** The
  per-project board is now at
  `${XDG_STATE_HOME:-~/.local/state}/sbxagent/messageboards/<slug>-<hash>`,
  matching the plural `traces/` sibling next to it. A board created under the
  0.4.8 path is not migrated and becomes stale; move or delete it by hand.
  Existing sandboxes keep the old mount until they are removed and recreated.
- The pinned in-sandbox `sbx` CLI moved from `v0.43.0` to `v0.45.0` in all
  four kits, with updated SHA-256 digests, and the release workflow's
  host-side `sbx` moved with it. There was no `v0.44.0` release, so this
  carries everything since `v0.43.0`. None of the upstream breaking changes
  applies here: nothing in this repo runs the removed `sbx mcp catalog`, and
  nothing scripts `sbx secret rm` or `sbx mcp rm`, which now error on a
  missing target. The kits stay on `schemaVersion: "2"`, which `v0.45.0`
  continues to support; its new v3 kits have no published spec yet and are
  not accepted by `sbx kit validate`.
- Routine pin bumps across all four kits, none a new major: Ruff `0.16.2`
  → `0.16.8`, markdownlint-cli2 `0.23.2` → `0.23.3`, CSpell `10.0.1` →
  `10.3.3` (CI installs the same two), Playwright `1.62.1` → `1.63.0` and
  mermaid-cli `11.16.0` → `11.17.0` (`SBXAGENT_LITE=false` only), the
  Context7 MCP server `4.0.0` → `4.1.1` in every sandbox and host MCP
  config, and `github-mcp-server` `1.11.0` → `1.12.2` with new SHA-256
  digests in the three kits that install it. Pi stays at `0.84.4`: `0.87.0`
  changes extension loading and session handling and needs its own trial.

## [0.4.8] - 2026-09-17

### Added

- A per-project message board at
  `${XDG_STATE_HOME:-~/.local/state}/sbxagent/messageboard/<slug>-<hash>`,
  mounted read-write at the same absolute path into every sandbox for that
  project, so sibling agents have a shared place to leave each other notes.
  `XDG_STATE_HOME` must be absolute, as XDG requires; a relative value is
  ignored and the board falls back to `~/.local/state`.
  Unlike session traces it is one folder with no per-agent subfolder, and it
  needs no kit-side relocation — the wrapper mounts it directly. Gated by the
  existing create-time `CROSS_SANDBOX_VISIBILITY` setting: `false` mounts no
  board into a new sandbox but never deletes one already on the host. Nothing
  writes to the board yet; see `docs/messageboard.md`.
- `NETWORK_ALLOWLIST` host setting (env var or `.env`). `false` turns the
  network allow list off at create time by stacking the new
  `mixins/open-network` mixin kit, so the sandbox can reach any host that no
  local deny rule blocks. Default `true` keeps the per-kit allow list. This
  only widens what the kit itself allows: under organisation network
  governance, only the organisation's own allow list grants access, so the
  flag is a no-op there.

### Fixed

- The network-block guard no longer stops the turn on output that merely
  quotes a block message. It matched the block strings anywhere in a tool's
  output, so a successful fetch of release notes or docs that mention
  `Blocked by org policy` read as a block. Block strings must now start a
  line, as the proxy's real message does; a `WebFetch` that returned HTTP 403
  still escalates wherever the message appears in its body.

## [0.4.7] - 2026-09-15

### Added

- `pandoc` in all four sandboxes, for converting between document formats
  (e.g. Markdown, HTML, docx). Tracks the distribution version, like `rg`
  or `jq`.
- `SECURITY.md`: a "Why the wrapper is a plain shell script" section. Unlike
  tools installed via `curl | sh` or a postinstall hook, `scripts/sbxagent`
  has no install step, build step, or external dependencies, so its full
  behaviour is readable end to end before it is trusted. Distinguishes this
  from kit verification, which still needs signing because kits bundle setup
  commands and get network access.
- `.env` file support for `scripts/sbxagent`'s configuration variables
  (`HASH_LENGTH`, `CROSS_SANDBOX_VISIBILITY`, `XDG_STATE_HOME`): copy
  `.env.example` to `.env` at the repo root and edit it, for defaults that
  persist across shells without exporting them for real. Weaker than a real
  exported environment variable, stronger than the built-in default; `.env`
  itself is gitignored and never committed.
- `SBXAGENT_LITE` (default `true`): set `false` to install Playwright,
  Chromium, mermaid-cli and XeTeX in the sandbox. Passed to the kit as
  `--kit-arg lite=...` and exported inside the sandbox as `SBXAGENT_LITE`.
- XeTeX (`texlive-xetex` plus the `texlive-fonts-recommended`,
  `texlive-latex-extra` and `lmodern` packages pandoc lists for PDF output)
  in all four sandboxes when `SBXAGENT_LITE=false`, so
  `pandoc doc.md -o doc.pdf --pdf-engine=xelatex` works.

### Changed

- The pinned in-sandbox `sbx` CLI moved from `v0.42.1` to `v0.43.0` in all
  four kits, with updated SHA-256 digests, and the release workflow's
  host-side `sbx` moved with it. Neither of the upstream breaking changes
  applies here: this repo has no `sbxenv.yaml` (so the `shareSkills` to
  `skills` rename is moot) and registers `context7` and `github` as local
  stdio MCP servers, so the `mcp:<server>:client_secret` rename touches no
  stored secret.

- Generated sandbox names are now truncated to the 63-character limit `sbx`
  v0.43.0 enforces. A project directory whose basename exceeded roughly 44
  characters used to produce a name the new validator rejects; the slug is
  now cut to fit and any trailing hyphen left by the cut is stripped. The
  path digest is unaffected, so truncated sibling directories still get
  distinct names. Affected sandboxes get a new name and are recreated on the
  next run.

- From `sbx` v0.43.0, `sbxagent create` sandboxes stop by themselves once
  idle, and host skills are shared into the sandbox read-only by default.
  The wrapper passes no `--skills` flag and so takes that default.

- All four kits: Playwright, Chromium and mermaid-cli are now opt-in. A
  sandbox created without `SBXAGENT_LITE=false` no longer has `playwright`
  or `mmdc`; existing sandboxes keep whatever they were built with until
  removed and recreated.

- All four kits: the wrapper-managed per-project state folder now lives under
  `${XDG_STATE_HOME:-$HOME/.local/state}/sbxagent/traces/<slug>-<hash>/<agent>/`
  (an extra `traces/` level under `sbxagent/`), leaving room for future
  non-trace state without mixing it into the same folder. Existing state
  folders at the old path are not migrated and become stale; delete them by
  hand if you want the space back.

### Removed

- All four kits: `mount-state.sh` no longer detects a symlinked stock trace
  path and refuses early with `exit 2` (the safety net for sandboxes left
  over from the pre-0.4.6 symlink design). Removed along with its test case
  and the docs describing it; a sandbox still carrying that old symlink now
  falls through to the ordinary bind-mount steps instead of an explicit
  error.

## [0.4.6] - 2026-09-13

### Changed

- Project hashes in generated sandbox names and state-directory paths now
  default to eight hexadecimal characters instead of six, reducing collision
  risk. Set `HASH_LENGTH` to choose another length.
- All four kits: bound the apt setup step. `apt-get update` and `apt-get
  install` now retry a flaky mirror (`Acquire::Retries=3`) and time out on a
  hung one (`Acquire::{http,https}::Timeout=30`), and each call runs under a
  600-second `timeout`, matching the `--retry 3 --max-time 600` already used
  by the kits' `curl` downloads. The installed packages are unchanged.

### Added

- All four kits: install `build-essential` and `python3-dev` so `uv`/`pip`
  can build Python C extensions from source when no matching wheel exists.
- All four kits: allow `proxy.golang.org` and `sum.golang.org`, so Go can
  fetch modules and the toolchain version a project's `go.mod` asks for.
- All four kits: mount a wrapper-managed, per-project state folder under
  `${XDG_STATE_HOME:-$HOME/.local/state}/sbxagent`, shared read-only across
  every agent's sandbox for the same project, with a per-agent subfolder
  writable only by that agent's own sandbox. `CROSS_SANDBOX_VISIBILITY=false`
  at create time mounts only the agent's own subfolder.
- All four kits: preserve native session traces in each agent's state
  subfolder. With the default cross-sandbox visibility, sibling agents for the
  same project can read the complete traces; set
  `CROSS_SANDBOX_VISIBILITY=false` when creating them to keep traces private.

### Fixed

- All four kits: a sandbox could no longer be started once its session traces
  had been relocated. Relocation replaced the agent's stock trace folder with a
  symlink, but the agent's own persistent volume is mounted at that path, and
  the sandbox runtime — which recreates that mount destination on every start —
  refuses to do so through a symlink. Every start after the first failed with
  `failed to start runtime: 500 Internal Server Error`. The stock folder now
  stays a real directory and the state subfolder is bind-mounted over it at
  each start instead. A sandbox already stuck this way has to be removed and
  recreated.
- All four kits: session traces now reach the state folder in sessions that do
  not launch the agent, such as `sbxclaude exec bash`. Relocation previously
  happened only when the agent itself started, so anything written by another
  session went to the stock path inside the sandbox and was lost when the
  sandbox was removed.
- All four kits now refuse to launch their agent whenever the session-trace
  folder cannot be relocated onto the state folder, rather than falling back to
  the stock path. Traces written to the stock path are lost when the sandbox is
  removed, so a partial relocation is no longer treated as good enough. A
  sandbox created without the wrapper still keeps the agent's default location,
  as before.

## [0.4.5] - 2026-09-11

### Changed

- Bump the pinned in-sandbox `sbx` CLI (and its release-workflow install)
  from `v0.42.0` to `v0.42.1`, with updated SHA-256 digests. The upstream
  release fixes the sandbox proxy mis-framing body-less HTTP/2 upstream
  responses as chunked.

## [0.4.4] - 2026-09-11

### Added

- `SECURITY.md`: how to report a vulnerability privately, what the sandbox
  does and does not protect, and how to verify a published kit.
- Dependabot for GitHub Actions, so the SHA-pinned actions in the workflows
  are kept current.
- OpenSSF Scorecard workflow and README badge: a weekly automated audit of
  the repository's supply-chain hygiene, published to scorecard.dev.

### Removed

- `sbxpi` no longer installs `github-mcp-server`. Pi has no MCP support, so
  the binary was never run; GitHub work in that sandbox goes through `gh`,
  as before. The other three kits are unchanged.

### Security

- The release workflow now verifies the SHA-256 of the `sbx` CLI it
  publishes with, against the same digest the kits pin, before extracting
  or running anything from the archive.

## [0.4.3] - 2026-09-09

### Removed

- Trimmed the `skill-creator` skill down to writing and editing `SKILL.md`
  files. Removed the eval-loop, benchmarking, and packaging tooling (grader,
  analyzer, and comparator agents, eval/report scripts, schema references,
  and the HTML eval viewer).

## [0.4.2] - 2026-09-07

### Added

- `tree` is preinstalled in all four sandboxes, for viewing directory
  structure at a glance. It tracks the distribution like the other apt tools,
  so it is not pinned.
- `python3-yaml` (PyYAML) is preinstalled in all four sandboxes, so `import
  yaml` works in scripts without a separate install. It tracks the
  distribution like the other apt tools, so it is not pinned.

### Changed

- Bump the pinned in-sandbox `sbx` CLI (and its release-workflow install)
  from `v0.39.0` to `v0.42.0`, with updated SHA-256 digests.
- The wrapper now passes the kit as `sbx run`/`sbx create`'s first positional
  operand instead of through `--kit`, which `sbx` v0.42.0 deprecated for that
  purpose and warns about on every invocation. `--kit` remains the way to
  stack a mixin on top of a kit.
- **Running a published kit without the wrapper changed shape** for the same
  reason: `sbx run ghcr.io/lars20070/sbxclaude:<version>` replaces
  `sbx run --kit ghcr.io/lars20070/sbxclaude:<version> sbxclaude`. The agent
  is now read from the kit's own spec, so its name is no longer repeated as a
  trailing operand, and stacking a mixin becomes
  `sbx run <kit-ref> --kit ./my-extras`. `README.md` and
  [`docs/published-kits.md`](docs/published-kits.md) show the new form.

### Fixed

- `sbxclaude`, `sbxcodex` and `sbxcursor` no longer carry hand-written
  workarounds for
  [docker/sbx-releases#415](https://github.com/docker/sbx-releases/issues/415)
  now that `sbx` v0.42.0 merges a child kit's `setup:` with its parent's
  instead of replacing it. Removed: the `chown` ownership fixups from the
  `sbxclaude` and `sbxcodex` entrypoints, the replicated `~/.codex`
  config/auth seeding and MCP-gateway registration steps from `sbxcodex`, and
  the replicated `~/.cursor` ownership, workspace pre-trust, `cli-config.json`
  seeding and apt-cache steps from `sbxcursor`. The parent kits supply all of
  these again.
- `sbxclaude` registers the `context7` and `github` MCP servers again. They
  shipped as `files/home/.claude.json`, but a kit's `files/home/` tree does not
  overwrite a file that already exists, and from `sbx` v0.42.0 the parent
  `claude` kit's own setup creates `~/.claude.json` first — so the shipped copy
  was silently skipped and Claude Code started with neither server. They are
  now merged into whatever `~/.claude.json` holds by a `startup:` step, which
  keeps the parent's `mcp-gateway` entry and every key Claude Code writes for
  itself.

## [0.4.1] - 2026-09-06

### Added

- Pushing a `vX.Y.Z` tag now also creates the **GitHub Release**, alongside
  publishing the kits. The notes are that version's own `CHANGELOG.md` section,
  printed by `scripts/release-notes.sh`. The `verify` job runs the same script
  before anything is published, so a version whose changelog section is empty
  fails the run early rather than halfway through. Re-running a release reuses
  an existing Release instead of creating a second one.

### Changed

- `README.md` is now a front page rather than a manual: 525 lines down to 190.
  It keeps what you need to evaluate the project and reach a first successful
  run — the diagram, the agent table, install, quick start and the command
  table — and links out for the rest. Nothing was deleted; the depth moved into
  a new `docs/` folder:
  - [`docs/agents.md`](docs/agents.md) — how strongly each agent enforces a
    blocked network request, and how each wires up the GitHub MCP server.
  - [`docs/toolchain.md`](docs/toolchain.md) — what is installed in every
    sandbox, which versions are pinned, and how to rebuild after a change.
  - [`docs/setup.md`](docs/setup.md) — host-side credentials: a GitHub token,
    an OpenRouter key, and optional local models through Ollama.
  - [`docs/published-kits.md`](docs/published-kits.md) — running a kit from the
    registry without cloning this repository.

## [0.4.0] - 2026-09-05

### Added

- Every kit is now published to GitHub Container Registry on release, as an OCI
  artifact per kit: `ghcr.io/lars20070/sbxclaude`, `.../sbxcodex`,
  `.../sbxcursor` and `.../sbxpi`. Pushing a `vX.Y.Z` tag publishes all four at
  `X.Y.Z` and re-points `latest` at the same digest — one push and an `oras`
  re-tag, never a second push, so both tags share one digest, one signature and
  one provenance attestation. This makes a kit usable without cloning the repo:
  `sbx run --kit ghcr.io/lars20070/sbxclaude:X.Y.Z sbxclaude`. See
  "Using a published kit" in `README.md`, including the `kit.allowedSources`
  setting a consumer may need and the `sbx kit verify` invocation.
  Artifacts are signed keyless through the workflow's GitHub OIDC identity and
  carry a SLSA provenance attestation. Signing is a step of its own after the
  push rather than `sbx kit push --sign`, so a signing failure leaves a
  correctly published artifact that a re-run signs in place.
  The packages are **public only after a one-time visibility flip** per package
  in GHCR, which creates every new package private; until then a consumer gets
  a 404 rather than an authentication error.
- `deepseek/deepseek-v4-pro` on `sbxpi`, pinned through OpenRouter to DeepInfra
  with `allow_fallbacks: false` (same routing as `qwen/qwen3-coder`). The
  default model is unchanged.
- `z-ai/glm-5.2` on `sbxpi`, pinned through OpenRouter to DeepInfra with
  `allow_fallbacks: false` (same routing as `qwen/qwen3-coder`). The default
  model is unchanged.
- `moonshotai/kimi-k2.6` on `sbxpi`, pinned through OpenRouter to DeepInfra
  with `allow_fallbacks: false` (same routing as `qwen/qwen3-coder`). The
  default model is unchanged.
- `qwen/qwen3-coder-next` on `sbxpi`, now the default model over OpenRouter.
  It is not available on DeepInfra, so its `openRouterRouting.ignore` in
  `models.json` excludes DeepInfra from routing instead of BYOK-forwarding a
  request DeepInfra cannot serve. `qwen/qwen3-coder`, still pinned to
  DeepInfra, remains available as a non-default model.
- Local [Ollama](https://ollama.com) models on `sbxpi`, alongside OpenRouter.
  Ollama is declared as a custom provider in `models.json` — it has no built-in
  catalogue in Pi, so each model id is listed explicitly; `qwen2.5-coder:7b`,
  `qwen3-coder:30b` and `gpt-oss:20b` ship. OpenRouter remains the default provider, so this is opt-in
  per run (`pi --provider ollama --model <id>`) and a stopped Ollama cannot
  break a session.
  Reaching Ollama needs two host-side steps that the kit deliberately does not
  bake in: `OLLAMA_HOST=0.0.0.0`, so Ollama listens where the microVM can see
  it, and a network rule,
  `sbx policy allow network --sandbox <sbxpi-sandbox> localhost:11434`. The
  rule cannot live in the kit: the sandbox reaches the host at
  `host.docker.internal`, but the proxy resolves that back to the host's own
  loopback and checks `localhost:11434`, a form a kit allowlist rejects. Note
  that `OLLAMA_HOST=0.0.0.0` exposes Ollama to the local network, and that this
  is the first path in any kit pointing inward at the user's own machine.

## [0.3.0] - 2026-09-04

### Added

- `sbxpi`, a fourth kit and command, running the
  [Pi](https://pi.dev) coding agent. It is the first kit with **no parent
  kit** — `sbx` ships no Pi agent, so it builds on the bare `shell-docker`
  template and installs the whole sibling toolchain itself, including the
  `sbx` CLI, Playwright and mermaid-cli.
- `sbxpi` calls **OpenRouter**, with model calls pinned to the **DeepInfra**
  backend for `qwen/qwen3-coder` and `allow_fallbacks: false`, so an
  unavailable DeepInfra fails loudly instead of rerouting to another provider.
  `openrouter.ai` is the only provider host on its allowlist; the key is
  proxy-managed through a new `openrouter` credential.
- A network-block escalation guard for `sbxpi`, sharing the same filter
  `sbxclaude` and `sbxcodex` use. It ships as a Pi extension that runs in two
  phases, because a Pi `tool_result` handler can patch a result but not stop a
  run: the blocked command's output is replaced with the remedy, then the next
  tool call is refused and the run ends. **It is weaker than the `sbxclaude`
  guard in one way**: Pi has no managed-settings tier, so the extension is
  registered in `~/.pi/agent/settings.json`, which the agent can edit, and a
  trusted project's own `.pi/settings.json` can displace it. The extension
  file is root-owned and outside `$HOME`, so it can be unregistered but not
  rewritten.
- `kits/network-block.ts`, a dev-only mirror of that extension, alongside the
  existing `kits/network-block.jq`. `make lint` type-strips it with `esbuild`
  and fails if it disagrees with the heredoc any kit ships.
- **No MCP on `sbxpi`.** Pi has no built-in MCP support, so the kit registers
  no MCP servers: Context7 is installed as a native Pi package, and GitHub
  work goes through `git` and `gh`. `github-mcp-server` is still installed, to
  keep the toolchain identical across kits.
- `fd-find` on `sbxpi`, because Pi's file-search tool otherwise downloads an
  unpinned `fd` binary from GitHub releases at first launch. Ubuntu names the
  binary `fdfind`, which Pi accepts natively.
- `github.githubassets.com:443` on every kit's network allowlist, so github.com
  pages render with their CSS and JavaScript in the sandbox's Playwright
  browser instead of loading as unstyled HTML.
- A network-block escalation hook for `sbxcodex`, sharing the filter
  `sbxclaude` already uses. It is registered as a managed Codex `PostToolUse`
  hook in root-owned `/etc/codex/requirements.toml`, which user and project
  config cannot override. **It is weaker than the `sbxclaude` guard**: Codex
  replaces the blocked tool's result with the stop notice and lets the model
  continue, rather than ending the turn, because no Codex hook output ends a
  turn. The agent is told the host to allow and instructed to stop; nothing
  forces it to. All three guards match shell commands only, so a block
  surfacing solely in an MCP response is not caught.
- `sbxcodex` now sets `allow_managed_hooks_only`, so Codex ignores all user,
  project, session and plugin hooks in that sandbox and only the managed guard
  runs. This is stricter than `sbxclaude`, which leaves user hooks alone.

### Changed

- `sbxclaude` gains an `ALLOW_WEB` switch (default `true`) in its own setup
  step, which merges `permissions.deny` for the built-in `WebSearch` and
  `WebFetch` tools into the same admin-tier
  `/etc/claude-code/managed-settings.json` as the network-block escalation
  hook when flipped to `false`. Flip it in `kits/sbxclaude/spec.yaml` and
  rebuild the kit to deny both tools — they call out from Anthropic's
  servers, not the sandbox, so they would otherwise side-step the sbx
  network allow list.
- `sbxcodex` gains a matching `ALLOW_WEB` switch (default `true`). Codex has
  only one hosted internet tool, `web_search` (no separate fetch tool); when
  flipped to `false` the setup step prepends `web_search = "disabled"` to
  `~/.codex/config.toml`, before any `[table]` header, so the key stays top
  level regardless of `SBX_CRED_OPENAI_MODE`. Flip it in
  `kits/sbxcodex/spec.yaml` and rebuild the kit to deny it.
- `sbxcursor` now launches Cursor's CLI as `agent` rather than `cursor-agent`.
  Cursor made `agent` the primary entrypoint on 2026-01-08 and kept
  `cursor-agent` only as a backward-compatible alias, which it now prints a
  deprecation tip for. The sbx kit name is unaffected — `sbx run cursor` and
  `extends: cursor` are a different layer and unchanged. The Cursor CLI stays
  deliberately unpinned; it auto-updates in place, so a pin would not hold.

### Fixed

- The network-block guard's `self_reference` exemption no longer lets a network
  command suppress a real block. It matched any Bash command mentioning
  `AGENTS.md`, `CLAUDE.md`, `spec.yaml`, `network-block` or `toolchain_test`,
  so `curl https://blocked  # see spec.yaml` returned "no action" and the agent
  never saw the stop notice — the one outcome the guard exists to prevent. The
  exemption now also requires the command to show no sign of network egress, so
  a command that both reads one of those files and reaches out fails safe and
  fires. Local readers, including `git diff` and `git show`, stay exempt.
  Applies to `sbxclaude` and `sbxcodex`.
- The guard no longer tells the user to run `sbx policy allow` for a block
  caused by a local **deny** rule. Deny rules take precedence over allow rules,
  so that advice could never work; the message now points at `sbx policy ls
  --wide` and `sbx policy rm network --resource "<host>"` (with the `--sandbox`
  form for a sandbox-scoped rule) instead. Default-deny blocks still get
  `sbx policy allow`, and organisation-policy blocks still say to contact IT.
  The README and each kit's agent instructions were overstating this too, and
  now name all three remedies.

## [0.2.0] - 2026-09-01

### Added

- `sbxcodex` and `sbxcursor`, running Codex and Cursor on the same toolchain,
  network allowlist and agent instructions as `sbxclaude`. Each gets its own
  sandbox and its own credentials, so all three can run against one project at
  the same time.
- One script, `scripts/sbxagent`, serving all three commands. It dispatches on
  the name it was invoked as, so `sbxclaude`, `sbxcodex` and `sbxcursor` are
  symlinks to it. Run directly, or copied to an unrecognised name, it refuses
  and prints the `ln -s` recipe rather than guessing an agent.
- MCP servers for the two new agents, in each one's native form: `sbxcodex`
  appends `[mcp_servers.*]` to `~/.codex/config.toml` from `setup:`, because its
  parent kit rewrites that file on every create; `sbxcursor` ships
  `files/home/.cursor/mcp.json`, and pre-approves both servers so Cursor does
  not prompt for them.

### Changed

- **Breaking — the install path moved.** `scripts/sbxclaude` is now a symlink to
  `scripts/sbxagent`. Re-link the wrapper, once per agent you want:

  ```bash
  ln -s /path_to_sbxagent_repo/scripts/sbxagent ~/.local/bin/sbxclaude
  ln -s /path_to_sbxagent_repo/scripts/sbxagent ~/.local/bin/sbxcodex
  ln -s /path_to_sbxagent_repo/scripts/sbxagent ~/.local/bin/sbxcursor
  ```

- **Breaking — delete existing sandboxes before the first rebuild.** The
  `sbxclaude` sandbox name is unchanged and the wrapper's attach path never
  consults the kit, so a leftover sandbox is silently re-attached with the old
  kit baked in. Remove them on the host first (`sbx ls`, then `sbx rm <name>`).
  Not `sbx reset` — that also wipes network policies and the `github` secret.
- The kit moved from `sbxclaude/` to `kits/sbxclaude/`, alongside
  `kits/sbxcodex/` and `kits/sbxcursor/`. The guard filter it installs moved
  from `/usr/local/lib/sbxclaude/` to `/usr/local/lib/sbxagent/`.
- The network-block escalation hook remains **`sbxclaude` only**. It is built on
  Claude Code's managed-settings hook JSON, and neither Codex nor Cursor exposes
  a verified equivalent. In those two sandboxes the agent is asked to report a
  blocked host, but nothing enforces it.
- The baked-in `github` MCP server now runs `github-mcp-server` `1.11.0`
  locally over stdio instead of calling GitHub's hosted server at
  `api.githubcopilot.com`. The hosted endpoint is a Copilot endpoint and needs
  a fine-grained PAT with the Copilot Requests permission, so it rejected
  tokens that work fine for `git` and `gh` with
  `401 unauthorized: AuthenticateToken authentication failed`
  ([docker/sbx-releases#231](https://github.com/docker/sbx-releases/issues/231)).
  The local server talks to `api.github.com`, which the credential proxy
  already authenticates, so `sbx secret set github` is now the only credential
  the GitHub MCP tools need. The host now needs `brew install github-mcp-server`.
- Network allowlist: `api.githubcopilot.com:443` replaced by
  `api.github.com:443`.
- Project-scope MCP configs (`.mcp.json`, `.cursor/mcp.json`,
  `.vscode/mcp.json`) now match their kit counterparts so the mounted project
  and user scope do not disagree about the endpoint.

### Removed

- `scripts/sbxclaude` as a real file. It is a symlink to `scripts/sbxagent`
  now, and `scripts/sbxagent` refuses to run under its own name.

## [0.1.0] - 2026-08-22

### Added

- Initial Docker Sandbox Kit for running Claude Code with Docker, passwordless
  `sudo`, and the host project mounted as the workspace.
- `sbxclaude` wrapper with per-project sandbox naming and commands to attach,
  create, remove, inspect, execute commands, validate the kit, and inspect
  network policy.
- Interactive and piped command execution with appropriate TTY and stdin
  handling.
- Pre-installed `jq`, `ripgrep`, `curl`, Python 3, ShellCheck, Ruff,
  yamllint, markdownlint-cli2, and CSpell tooling.
- Pre-installed Playwright with headless Chromium, so the agent can load
  pages, take screenshots, and read console output to verify UI changes
  before reporting them done.
- Pre-installed mermaid-cli (`mmdc`), reusing the existing Playwright
  Chromium, so the agent can render Mermaid diagrams to PNG/SVG from the
  terminal.
- In-sandbox `sbx` CLI (pinned release, architecture-matched, checksum
  verified) for daemon-free kit commands (`version`, `kit validate`,
  `kit inspect`, `kit pack`), so the kit can be validated from inside the
  sandbox.
- Agent instructions covering the sandbox environment, the limits of the
  in-sandbox `sbx`, and the pre-installed toolchain.
- Network-block escalation hook: when the sandbox network policy blocks a
  request, the agent's turn now ends and the host to allow is printed to your
  terminal, instead of the agent quietly working around the block. Installed
  as root-owned managed settings so the agent cannot disable it with an
  ordinary file edit.
- ELI5 output style, available to Claude Code inside the sandbox.
- Installation, usage, shell-access, rebuild, and direct-`sbx` documentation.
- Install instructions and host requirements for Linux alongside macOS.
- `sbxclaude help` and `sbxclaude name` work before the `sbx` CLI is installed,
  and the commands that need it report both install recipes when it is missing.
- Context7 and GitHub MCP servers baked into every sandbox as user-scope MCP
  servers (`sbxclaude/files/home/.claude.json`), so they are available
  regardless of whether the target project defines its own. The GitHub server
  authenticates with a `GITHUB_TOKEN` custom secret stored on the host.

### Changed

- Sandbox size follows the host (every CPU, half the memory capped at 32 GiB)
  instead of a fixed 8 CPUs and 24 GB, so the kit also starts on smaller hosts.
  Uncomment `resources:` in `sbxclaude/spec.yaml` to pin a fixed size.

- Pin directly installed sandbox and CI tooling to exact versions (in-sandbox
  `sbx` `v0.39.0` with SHA-256 verification, Ruff `0.16.2`, yamllint
  `1.38.0`, markdownlint-cli2 `0.23.2`, CSpell `10.0.1`) and pin Context7
  MCP to `4.0.0`. The CI validate job still installs the latest `sbx` CLI so
  schema drift surfaces immediately.

### Fixed

- The wrapper no longer needs GNU `readlink -f`, so the symlink install works on
  macOS releases before 12.3.
- Sandbox names for projects whose directory name contains non-ASCII characters
  are derived consistently, and no longer risk aborting the wrapper.
- Repository-defined GitHub and Context7 MCP servers are reachable through the
  sandbox network allowlist.
- `git fetch` against GitHub SSH remotes works inside the sandbox by rewriting
  them to HTTPS on the allowlisted port 443, without changing the host
  checkout's remote URL.

### Security

- Claude Code runs without `--dangerously-skip-permissions`.
- Network access is default-deny with an explicit host allowlist.
- Unused OpenRouter and Pi hosts are no longer allowed network access.
- The kit ships no pre-approved Bash permissions, so tool use inside the
  sandbox still goes through Claude Code's own approval.
- Sandbox removal retains `sbx` confirmation, and invalid wrapper commands fail
  before invoking `sbx`.
