# Host setup

Credentials and model providers, all configured on the host so the sandbox
never holds a real secret. Only Git over HTTPS applies to every agent; the
rest is `sbxpi`.

## Contents

- [Git over HTTPS](#git-over-https)
- [Environment variables](#environment-variables)
- [OpenRouter (`sbxpi`, cloud models)](#openrouter-sbxpi-cloud-models)
- [Ollama (`sbxpi`, local models)](#ollama-sbxpi-local-models)
- [Upgrading to sbx v0.56.0](#upgrading-to-sbx-v0560)
- [When a sandbox will not build](#when-a-sandbox-will-not-build)

## Git over HTTPS

Sandbox network policy allows `github.com:443` but not SSH port 22. Every kit
rewrites `git@github.com:` and `ssh://git@github.com/` remotes to
`https://github.com/` for the sandbox user only, so `git fetch` works without
changing the host checkout's remote URL.

Public Git operations need no token. Store a GitHub token on the host so the
credential proxy can inject it for private repositories, the GitHub MCP
server and an authenticated `gh` — and, on `sbxpi`, Pi's `/share`:

```bash
echo "$(gh auth token)" | sbx secret set github
```

The secret is optional: without it a sandbox is still created, just with no
GitHub token. `make test-toolchain` expects one unless you pass
`EXPECTED_GITHUB=unbound`. A sandbox picks the secret up only when it is
created, so set it before creating the sandbox, or recreate the sandbox
afterwards: `sbx stop "$(sbx<agent> name)"`, `sbx<agent> rm`, then
`sbx<agent> create`. The token is then set in every session, `sbx<agent> exec`
shells included.

## Environment variables

Set before running `sbxclaude`, `sbxcodex`, `sbxcursor`, or `sbxpi` to change
how `scripts/sbxagent` behaves. Three ways to set them, strongest first: a
real exported shell variable, a `.env` file at the repo root, or the built-in
default in the table below.

`.env` is optional and gitignored — create one once per host with:

```bash
cp .env.example .env
```

then uncomment and edit whichever lines you want to change; anything left
commented out keeps its default.

| Var | Default | Does what |
| --- | --- | --- |
| `CROSS_SANDBOX_VISIBILITY` | `true` | `false` hides sibling agents' state folders from a new sandbox and drops its shared message board; an existing board on the host is left in place |
| `XDG_STATE_HOME` | `~/.local/state` | where sbxagent stores its per-project state tree and the per-project, per-agent `HOST_CHROME_ACCESS` Chrome profiles; must be absolute, a relative value falls back to the default |
| `HASH_LENGTH` | `8` | how many hash chars go in sandbox/state folder names |
| `SBXAGENT_LITE` | `true` | `false` also installs Playwright, Chromium, `mmdc` and `xelatex`; takes effect at create time |
| `NETWORK_ALLOWLIST` | `true` | `false` turns the network allow list off so the sandbox can reach any host (organisation-policy and local deny rules still apply); takes effect at create time |
| `HOST_CHROME_ACCESS` | `false` | `true` lets the agent drive a Chrome on the host; you start Chrome and add one network rule, the wrapper prints both. Only one sandbox at a time; a second create fails. See [host-chrome.md](host-chrome.md). Takes effect at create time |

## OpenRouter (`sbxpi`, cloud models)

`sbxpi` is the one kit with a model credential of its own: it talks to
OpenRouter rather than to an agent vendor's API. The credential is optional,
so `sbxpi` also runs with no key against a local Ollama. Docker's Pi workload,
which `sbxpi` stacks on, adds an optional `anthropic` credential of its own
and allows Anthropic's API. Store the key once on the host
as the `openrouter` secret; the credential proxy injects it:

```bash
echo "$OPENROUTER_API_KEY" | sbx secret set openrouter
```

The default model is `qwen/qwen3-coder-next`. It is not available on DeepInfra,
so its `openRouterRouting.ignore` in
[`kits/sbxpi/files/home/.pi/agent/models.json`](../kits/sbxpi/files/home/.pi/agent/models.json)
excludes DeepInfra from routing — OpenRouter picks another backend instead of
forwarding a bring-your-own-key request DeepInfra cannot serve.

`qwen/qwen3-coder`, `moonshotai/kimi-k2.6`, `z-ai/glm-5.2`, and
`deepseek/deepseek-v4-pro` are also defined there, all pinned to the DeepInfra
backend with `allow_fallbacks: false`: an unavailable DeepInfra returns a hard
404 instead of silently rerouting to another provider at another price.

Every upstream provider is reached through OpenRouter and never contacted
directly, so `openrouter.ai` is the only provider host on the allowlist. Change
the default model or any model's routing in `models.json`, not on the command
line — the kit passes no `--provider`/`--model` flags, so `settings.json` is
what decides.

Worth knowing, though it needs no action: if a bring-your-own-key request
fails, OpenRouter may complete it through its own shared capacity and bill
OpenRouter credits. A workspace setting to never use shared capacity closes
that path.

## Ollama (`sbxpi`, local models)

`sbxpi` can also talk to [Ollama](https://ollama.com) running **on your host**,
for work that should not leave the machine or does not warrant a cloud call.
OpenRouter stays the default, so this is opt-in per run and a stopped Ollama
never breaks a session.

Ollama runs on the host, not inside the sandbox, and that is deliberate: the
microVM has no GPU, and models are gigabytes that would be re-pulled on every
rebuild.

Set it up once on the host. Ollama listens on `127.0.0.1` by default, which the
sandbox cannot reach, so it has to be told to listen more widely:

```bash
launchctl setenv OLLAMA_HOST 0.0.0.0   # then restart Ollama; Linux: systemd override
ollama pull qwen2.5-coder:7b
ollama pull qwen3-coder:30b
ollama pull gpt-oss:20b
sbx policy allow network --sandbox "$(sbxpi name)" localhost:11434
```

**`OLLAMA_HOST=0.0.0.0` exposes Ollama to your whole local network, not only to
the sandbox.** Ollama has no authentication, so on an untrusted network bind it
to a specific interface instead, or leave this feature unused.

The `sbx policy allow` line is a host-side step, not something the kit bakes
in, and it cannot be otherwise: the proxy resolves the sandbox's
`host.docker.internal` back to the host's own loopback and checks the rule as
`localhost:11434`, which a kit's allowlist will not accept. Keeping it
`--sandbox`-scoped means only this sandbox gains the path. Undo it with
`sbx policy rm network --sandbox "$(sbxpi name)" --resource localhost:11434`.

Then select it per run, from inside the sandbox:

```bash
pi --provider ollama --model qwen3-coder:30b
```

`qwen3-coder:30b` is the local counterpart of the cloud default: same family as
OpenRouter's `qwen/qwen3-coder`, at a size a laptop can hold. `qwen2.5-coder:7b`
is the fast, small option, and `gpt-oss:20b` the reasoning one.

Two things are non-obvious, and both are already handled in
[`kits/sbxpi/files/home/.pi/agent/models.json`](../kits/sbxpi/files/home/.pi/agent/models.json).
The sandbox has its own `localhost`, so the provider's `baseUrl` points at
`host.docker.internal`, even though the policy rule above names
`localhost:11434` — those are the same connection seen from the two ends.

Adding a model means adding its id to that file and rebuilding: unlike
OpenRouter, a custom provider has no catalogue for Pi to read, so every id must
be listed.

## Upgrading to sbx v0.56.0

Three changes since v0.54.0 can affect an existing host:

- **Save your `DOCKER_SANDBOXES_*` settings first.** `sbx` no longer reads most
  of them. If you require signed kits through
  `DOCKER_SANDBOXES_KIT_REQUIRE_SIGNATURE`, run
  `sbx settings set kit.requireSignature true` before upgrading, or signatures
  become optional. The
  [v0.55.0 release notes](https://github.com/docker/sbx-releases/releases/tag/v0.55.0)
  list every variable and its setting.
- **Start from a project folder, not your home directory.** `sbx` refuses to
  mount a folder that contains its own state or your credential folders. For the
  same reason, keep a custom `XDG_STATE_HOME` outside `sbx`'s own folders.
- **Stop a sandbox before you remove it.** `sbx` refuses to remove a running one.

Then re-create each sandbox, see
[Rebuild after kit changes](toolchain.md#rebuild-after-kit-changes). Read it
first if you stored a secret for one sandbox only: removing the sandbox deletes
it, and the new one is created without it and without an error.

## When a sandbox will not build

Each install step of a kit logs to a file inside the sandbox, one folder per
kit:

```bash
sbx<agent> exec ls /var/log/sbx-kits
sbx<agent> exec cat /var/log/sbx-kits/<kit>/install-<n>.log
```

`sbx` prints the failing step's output at create, too. Steps that run on every
start log to `/var/log/sbx-kit-startup.log` instead, and `sbx` prints the end of
that log when one fails.
