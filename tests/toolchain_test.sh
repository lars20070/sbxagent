#!/usr/bin/env bash
# Smoke-tests the helper toolchain from inside a live sbxagent sandbox
# (sbxclaude, sbxcodex, sbxcursor or sbxpi).
# Keep EXPECTED_* in sync with the pinned installs in kits/*/<kit>.yaml and
# kits/*/<kit>.dockerfile.
#
# `make test-toolchain` passes the toggles the host asked for as
# EXPECTED_SBXAGENT_LITE and EXPECTED_NETWORK_ALLOWLIST, and EXPECTED_GITHUB
# (bound, the default, or unbound) for the GitHub credential, so a lost
# override can never silently test the other branch. EXPECTED_HOST_CHROME_ACCESS
# is false, true (setup only) or live (needs Chrome and the policy rule); unset
# skips it.
set -euo pipefail

# Which kit built this sandbox. The wrapper names every sandbox
# <kit>-<slug>-<hash>, so the prefix is the kit name and the command to rerun.
SANDBOX="${SANDBOX_NAME:-$(hostname)}"
KIT_NAME="${SANDBOX%%-*}"
[[ -n "${KIT_NAME}" ]] || KIT_NAME="sbxclaude"
# How to rebuild this sandbox, on the host from the repo root, as `make` runs
# there: no wrapper needs to be on PATH. sbx refuses to remove a running sandbox.
REBUILD="'sbx stop ${SANDBOX}', './scripts/${KIT_NAME} rm', then './scripts/${KIT_NAME} create'"

EXPECTED_SBX_VERSION="v0.56.0"
EXPECTED_KIT_TCK_VERSION="3.0.0-m.13"
EXPECTED_RUFF_VERSION="0.16.8"
EXPECTED_YAMLLINT_VERSION="1.38.0"
EXPECTED_MARKDOWNLINT_VERSION="0.23.3"
EXPECTED_CSPELL_VERSION="10.3.3"
EXPECTED_PLAYWRIGHT_VERSION="1.63.0"
EXPECTED_MERMAID_VERSION="11.17.0"
EXPECTED_CONTEXT7_MCP_VERSION="4.1.1"
EXPECTED_GITHUB_MCP_VERSION="1.12.2"
EXPECTED_CONTEXT7_PI_VERSION="0.1.3"

TESTS=0

fail() {
	echo "not ok - $*" >&2
	exit 1
}

pass() {
	TESTS=$((TESTS + 1))
	echo "ok ${TESTS} - $*"
}

check_tool() {
	local tool="$1"
	shift
	local output

	command -v "${tool}" >/dev/null 2>&1 ||
		fail "${tool} is not on PATH"
	if ! output="$("$@" 2>&1)"; then
		fail "${tool} version command failed"
	fi
	[[ -n "${output}" ]] || fail "${tool} version command produced no output"
	pass "${tool} is available"
}

check_tool_version() {
	local tool="$1"
	local expected="$2"
	shift 2
	local output

	command -v "${tool}" >/dev/null 2>&1 ||
		fail "${tool} is not on PATH"
	if ! output="$("$@" 2>&1)"; then
		fail "${tool} version command failed"
	fi
	[[ -n "${output}" ]] || fail "${tool} version command produced no output"
	printf '%s\n' "${output}" | grep -Fqw "${expected}" ||
		fail "${tool} version mismatch: expected '${expected}' in: ${output}"
	pass "${tool} is ${expected}"
}

# Workload or distribution tools: presence only.
check_tool jq jq --version
check_tool rg rg --version
check_tool curl curl --version
check_tool python3 python3 --version
check_tool shellcheck shellcheck --version
check_tool git git --version
check_tool tree tree --version
check_tool pandoc pandoc --version
# Debian's golang-go, installed by every kit only as a bootstrap. Presence
# only: its GOTOOLCHAIN=auto default lets go.mod pick the real version, which
# `go` fetches on demand.
check_tool go go version
check_tool node node --version
check_tool npm npm --version
check_tool npx npx --version

# Global npm installs land under NPM_CONFIG_PREFIX, which the agent must own,
# or `npm install -g` needs sudo and the kit's own linters could not have been
# installed there either.
NPM_PREFIX="$(npm config get prefix)"
[[ -n "${NPM_PREFIX}" && -w "${NPM_PREFIX}" ]] ||
	fail "npm's global prefix '${NPM_PREFIX}' is not writable by the sandbox user"
pass "npm's global prefix is writable (${NPM_PREFIX})"

# python3-yaml (PyYAML) has no CLI binary of its own, so it can't use
# check_tool — check the import directly instead.
python3 -c "import yaml" >/dev/null 2>&1 ||
	fail "python3-yaml (PyYAML) is not importable"
pass "python3-yaml (PyYAML) is importable"

# Directly installed tools: exact pinned versions.
check_tool_version ruff "${EXPECTED_RUFF_VERSION}" ruff --version
check_tool_version yamllint "${EXPECTED_YAMLLINT_VERSION}" yamllint --version
check_tool_version markdownlint-cli2 "v${EXPECTED_MARKDOWNLINT_VERSION}" markdownlint-cli2 --version
check_tool_version cspell "${EXPECTED_CSPELL_VERSION}" cspell --version
check_tool_version sbx "${EXPECTED_SBX_VERSION}" sbx version
check_tool_version kit-tck "${EXPECTED_KIT_TCK_VERSION}" kit-tck version
check_tool_version github-mcp-server "${EXPECTED_GITHUB_MCP_VERSION}" \
	github-mcp-server --version

# Kit-specific files below are written by install hooks, which only re-run on
# a rebuild. A sandbox created before a kit change has none of them, and a bare
# "file missing" would read as a broken test rather than a stale sandbox.
REBUILD_HINT="sandbox may predate this kit change — rebuild: ${REBUILD}"

# Playwright, Chromium, mermaid-cli and XeTeX are opt-in: the wrapper passes
# SBXAGENT_LITE to the kit as --kit-arg <kit>.lite=..., and the kit exports it
# back as SBXAGENT_LITE so both directions can be asserted here.
if [[ -n "${EXPECTED_SBXAGENT_LITE:-}" ]]; then
	[[ "${SBXAGENT_LITE:-}" == "${EXPECTED_SBXAGENT_LITE}" ]] ||
		fail "SBXAGENT_LITE is '${SBXAGENT_LITE:-unset}' but the host asked for '${EXPECTED_SBXAGENT_LITE}' (${REBUILD_HINT})"
	pass "SBXAGENT_LITE is ${EXPECTED_SBXAGENT_LITE}, as the host asked"
fi
if [[ "${SBXAGENT_LITE:-}" == "false" ]]; then
	check_tool_version playwright "Version ${EXPECTED_PLAYWRIGHT_VERSION}" playwright --version

	# Chromium must actually launch, not just be present — this is what lets the
	# agent verify UI changes in a real browser. If this fails specifically on
	# sandbox/seccomp setup, retry chromium.launch() with { args: ['--no-sandbox'] }.
	CHROMIUM_VERSION="$(NODE_PATH="$(npm root -g)" node -e '
const { chromium } = require("playwright");
(async () => {
  const browser = await chromium.launch();
  console.log(await browser.version());
  await browser.close();
})();
' 2>&1)" || fail "chromium failed to launch: ${CHROMIUM_VERSION}"
	[[ -n "${CHROMIUM_VERSION}" ]] || fail "chromium launch produced no version output"
	pass "chromium launches headless (${CHROMIUM_VERSION})"

	check_tool_version mmdc "${EXPECTED_MERMAID_VERSION}" mmdc --version

	# Rendering must actually work, not just report a version — this is what
	# proves the mmdc wrapper correctly reuses the Playwright Chromium instead of
	# needing its own.
	LITE_TMPDIR="$(mktemp -d)"
	trap 'rm -rf "${LITE_TMPDIR}"' EXIT
	printf 'graph TD\n  A --> B\n' >"${LITE_TMPDIR}/diagram.mmd"
	mmdc -i "${LITE_TMPDIR}/diagram.mmd" -o "${LITE_TMPDIR}/diagram.png" >/dev/null 2>&1 ||
		fail "mmdc failed to render a diagram"
	[[ -s "${LITE_TMPDIR}/diagram.png" ]] || fail "mmdc produced an empty or missing PNG"
	pass "mmdc renders a diagram using the reused Playwright Chromium"

	check_tool xelatex xelatex --version

	# The point of XeTeX here is pandoc PDF output, so prove that path end to
	# end rather than just the engine binary.
	printf '# Hello\n\nA paragraph.\n' >"${LITE_TMPDIR}/doc.md"
	pandoc "${LITE_TMPDIR}/doc.md" -o "${LITE_TMPDIR}/doc.pdf" --pdf-engine=xelatex >/dev/null 2>&1 ||
		fail "pandoc failed to render a PDF through xelatex"
	[[ -s "${LITE_TMPDIR}/doc.pdf" ]] || fail "pandoc produced an empty or missing PDF"
	pass "pandoc renders a PDF through xelatex"
else
	! command -v playwright >/dev/null 2>&1 ||
		fail "playwright is installed but SBXAGENT_LITE is not false (${REBUILD_HINT})"
	! command -v mmdc >/dev/null 2>&1 ||
		fail "mmdc is installed but SBXAGENT_LITE is not false (${REBUILD_HINT})"
	! command -v xelatex >/dev/null 2>&1 ||
		fail "xelatex is installed but SBXAGENT_LITE is not false (${REBUILD_HINT})"
	pass "playwright, mmdc and xelatex are not installed (SBXAGENT_LITE=${SBXAGENT_LITE:-unset})"
fi

CA_BUNDLE="/etc/ssl/certs/ca-certificates.crt"
[[ -s "${CA_BUNDLE}" ]] || fail "CA certificate bundle is missing or empty"
pass "CA certificate bundle is available"

# The network allow list is opt-out: the wrapper stacks mixins/open-network
# with a second --kit when NETWORK_ALLOWLIST=false, and that mixin exports the
# flag back so both directions can be asserted here. Without the mixin the
# variable is unset, which means the allow list is on.
if [[ -n "${EXPECTED_NETWORK_ALLOWLIST:-}" ]]; then
	[[ "${NETWORK_ALLOWLIST:-true}" == "${EXPECTED_NETWORK_ALLOWLIST}" ]] ||
		fail "NETWORK_ALLOWLIST is '${NETWORK_ALLOWLIST:-unset}' but the host asked for '${EXPECTED_NETWORK_ALLOWLIST}' (${REBUILD_HINT})"
	pass "NETWORK_ALLOWLIST is ${EXPECTED_NETWORK_ALLOWLIST}, as the host asked"
fi
# example.com is on no kit's
# allow list, so it is reachable only when the allow list is off. A
# host-side deny rule for it would fail the false branch — remove it first.
NETWORK_PROBE_STATUS="$(curl -sI -o /dev/null -w '%{http_code}' --max-time 20 https://example.com 2>/dev/null)" || true
if [[ "${NETWORK_ALLOWLIST:-}" == "false" ]]; then
	[[ "${NETWORK_PROBE_STATUS}" == "200" ]] ||
		fail "example.com returned '${NETWORK_PROBE_STATUS}', not 200, with NETWORK_ALLOWLIST=false (${REBUILD_HINT})"
	pass "the network allow list is off: example.com is reachable"
else
	[[ "${NETWORK_PROBE_STATUS}" == "403" ]] ||
		fail "example.com returned '${NETWORK_PROBE_STATUS}', not the proxy's 403, with NETWORK_ALLOWLIST=${NETWORK_ALLOWLIST:-unset} (${REBUILD_HINT})"
	pass "the network allow list is on: example.com is blocked (NETWORK_ALLOWLIST=${NETWORK_ALLOWLIST:-unset})"
fi

# HOST_CHROME_ACCESS: false = nothing of the mixin is present; true = setup
# only (no Chrome needed); live = also a real MCP round trip to the host Chrome.
# Unset skips the whole block so ordinary runs never need Chrome.
host_chrome_entry_count() {
	local n=0 f
	for f in "${HOME}/.claude.json" "${HOME}/.cursor/mcp.json" "${HOME}/.pi/agent/mcp.json"; do
		if [[ -f "${f}" ]] && jq -e '.mcpServers.playwright' "${f}" >/dev/null 2>&1; then
			n=$((n + 1))
		fi
	done
	if [[ -f "${HOME}/.codex/config.toml" ]]; then
		n=$((n + $(grep -c '^\[mcp_servers\.playwright\]' "${HOME}/.codex/config.toml" || true)))
	fi
	printf '%s\n' "${n}"
}
HOST_CHROME_FORWARDER="socat TCP-LISTEN:9222,bind=127.0.0.1,fork,reuseaddr PROXY:gateway.docker.internal:host.docker.internal:9222,proxyport=3128"
case "${EXPECTED_HOST_CHROME_ACCESS:-}" in
"") ;;
false)
	[[ -z "${HOST_CHROME_ACCESS:-}" ]] ||
		fail "HOST_CHROME_ACCESS is '${HOST_CHROME_ACCESS}' but the host asked for false (${REBUILD_HINT})"
	! (exec 3<>/dev/tcp/127.0.0.1/9222) 2>/dev/null || fail "something listens on 9222 with HOST_CHROME_ACCESS off"
	[[ "$(host_chrome_entry_count)" == "0" ]] || fail "a playwright MCP entry exists with HOST_CHROME_ACCESS off"
	! command -v playwright-mcp >/dev/null 2>&1 || fail "playwright-mcp is installed with HOST_CHROME_ACCESS off"
	pass "host Chrome access is off: no forwarder, no playwright entry, no playwright-mcp"
	;;
true | live)
	[[ "${HOST_CHROME_ACCESS:-}" == "true" ]] ||
		fail "HOST_CHROME_ACCESS is '${HOST_CHROME_ACCESS:-unset}' but the host asked for true (${REBUILD_HINT})"
	command -v socat >/dev/null 2>&1 || fail "socat is missing"
	command -v playwright-mcp >/dev/null 2>&1 || fail "playwright-mcp is missing"
	forwarder_listener_pid() {
		local inode f
		inode="$(cat /proc/net/tcp /proc/net/tcp6 2>/dev/null | awk '$4 == "0A" && $2 ~ /:2406$/ { print $10; exit }')"
		[[ -n "${inode}" ]] || return 1
		for f in /proc/[0-9]*/fd/*; do
			if [[ "$(readlink "${f}" 2>/dev/null)" == "socket:[${inode}]" ]]; then
				f="${f#/proc/}"
				echo "${f%%/*}"
				return 0
			fi
		done
		return 1
	}
	fwd_pid="$(forwarder_listener_pid)" || fail "nothing owns the listening socket on 9222"
	[[ "$(tr '\0' ' ' <"/proc/${fwd_pid}/cmdline")" == "${HOST_CHROME_FORWARDER} " ]] ||
		fail "the listener on 9222 is not our socat forwarder"
	[[ "$(host_chrome_entry_count)" == "1" ]] || fail "expected exactly one playwright MCP entry, found $(host_chrome_entry_count)"
	case "${KIT_NAME}" in
	sbxclaude)
		cfg="${HOME}/.claude.json"
		jq -e '.mcpServers.playwright.command == "playwright-mcp" and (.mcpServers | has("context7") and has("github"))' "${cfg}" >/dev/null ||
			fail "playwright entry or the kit's own MCP servers are missing from ${cfg}"
		;;
	sbxcodex)
		cfg="${HOME}/.codex/config.toml"
		python3 -c 'import sys,tomllib; d=tomllib.load(open(sys.argv[1],"rb"))["mcp_servers"]; assert "playwright" in d and "context7" in d and "github" in d' "${cfg}" ||
			fail "playwright table or the kit's own MCP servers are missing from ${cfg}"
		;;
	sbxcursor)
		cfg="${HOME}/.cursor/mcp.json"
		jq -e '.mcpServers | has("playwright") and has("context7") and has("github")' "${cfg}" >/dev/null ||
			fail "playwright entry or the kit's own MCP servers are missing from ${cfg}"
		;;
	sbxpi)
		cfg="${HOME}/.pi/agent/mcp.json"
		jq -e '.mcpServers | has("playwright") and has("github")' "${cfg}" >/dev/null ||
			fail "playwright entry or github server missing from ${cfg}"
		;;
	*) fail "unknown kit ${KIT_NAME}" ;;
	esac
	[[ "$(stat -c %U "${cfg}" 2>/dev/null || stat -f %Su "${cfg}")" == "$(id -un)" ]] ||
		fail "${cfg} is not owned by the agent user"
	pass "host Chrome access is set up: forwarder running, one playwright entry in ${cfg}"
	if [[ "${EXPECTED_HOST_CHROME_ACCESS}" == "live" ]]; then
		version_json="$(curl -sf --max-time 10 http://localhost:9222/json/version)" ||
			fail "http://localhost:9222/json/version failed: is Chrome running and the policy rule added? See docs/host-chrome.md"
		printf '%s' "${version_json}" | jq -e '.webSocketDebuggerUrl | startswith("ws://localhost:9222/")' >/dev/null ||
			fail "Chrome's WebSocket URL is not ws://localhost:9222/..."
		# One real MCP round trip: initialize, then list the open tabs.
		mcp_out="$({
			printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"toolchain-test","version":"0"}}}'
			printf '%s\n' '{"jsonrpc":"2.0","method":"notifications/initialized"}'
			printf '%s\n' '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"browser_tabs","arguments":{"action":"list"}}}'
			sleep 8
		} | timeout 30 playwright-mcp --cdp-endpoint http://localhost:9222 2>/dev/null)" || true
		# The answer to id 2 must be a successful result, not an error, and must
		# mention a tab Chrome itself reports (a real browser_tabs listing).
		tab_url="$(curl -sf --max-time 10 http://localhost:9222/json/list | jq -r '[.[] | select(.type == "page")][0].url // empty')" ||
			fail "could not list Chrome's tabs"
		[[ -n "${tab_url}" ]] || fail "Chrome has no open tab; open one and retry"
		printf '%s\n' "${mcp_out}" | jq -e -s --arg url "${tab_url}" '
			[.[] | select(.id == 2)] | length == 1 and
			(.[0] | has("error") | not) and
			(.[0].result.isError // false | not) and
			([.[0].result.content[]?.text] | join(" ") | contains($url))' >/dev/null ||
			fail "browser_tabs did not return a successful listing containing ${tab_url}: ${mcp_out}"
		curl -sf --max-time 10 http://localhost:9222/json/version >/dev/null ||
			fail "Chrome stopped answering after the MCP session ended"
		pass "a real MCP round trip to the host Chrome works and leaves Chrome running"
	fi
	;;
*) fail "EXPECTED_HOST_CHROME_ACCESS must be false, true or live, not '${EXPECTED_HOST_CHROME_ACCESS}'" ;;
esac

# Sandbox policy allows github.com:443 but not SSH port 22; the kit rewrites
# GitHub SSH remotes to HTTPS so fetches stay on the allowlist.
INSTEAD_OF="$(git config --global --get-all url.https://github.com/.insteadOf || true)"
printf '%s\n' "${INSTEAD_OF}" | grep -Fxq 'git@github.com:' ||
	fail "missing insteadOf rewrite for git@github.com:"
printf '%s\n' "${INSTEAD_OF}" | grep -Fxq 'ssh://git@github.com/' ||
	fail "missing insteadOf rewrite for ssh://git@github.com/"
pass "GitHub SSH remotes rewrite to HTTPS"

# The wrapper mounts this agent's trace folder in the host's project state
# straight onto the agent's native session-trace directory. Nothing in the
# sandbox sets it up, so nothing here can fail to: what is checked is that the
# directory is that mount and takes writes. That the writes land in the right
# host folder, and survive a restart, is tests/lifecycle_test.sh's job, which
# looks from the host side.
case "${KIT_NAME}" in
sbxclaude) TRACE_DIR="${HOME}/.claude/projects" ;;
sbxcodex) TRACE_DIR="${HOME}/.codex/sessions" ;;
sbxcursor) TRACE_DIR="${HOME}/.cursor/projects" ;;
sbxpi) TRACE_DIR="${HOME}/.pi/agent/sessions" ;;
*) fail "unknown kit name ${KIT_NAME}" ;;
esac
MOUNT_HINT="this sandbox was not created by the wrapper, or predates the trace mount — rebuild: ${REBUILD}"
[[ -d "${TRACE_DIR}" && ! -L "${TRACE_DIR}" ]] ||
	fail "${TRACE_DIR} is not a directory (${MOUNT_HINT})"
# A mount point is exactly a directory whose own entry in /proc/self/mountinfo
# names it as the mount target (field 5).
awk -v d="${TRACE_DIR}" '$5 == d { found = 1 } END { exit !found }' /proc/self/mountinfo ||
	fail "${TRACE_DIR} is not a mount point (${MOUNT_HINT})"
TRACE_MARKER="${TRACE_DIR}/.toolchain-test-$$"
printf 'toolchain\n' >"${TRACE_MARKER}" ||
	fail "${TRACE_DIR} is not writable through the mount"
rm -f "${TRACE_MARKER}"
pass "the native session-trace folder is the wrapper's host mount, and takes writes"

# The kit's instructions must be in the file the agent loads at startup, not
# only in a per-kit file it has to decide to open (`delivery: inline` in the
# descriptor). The paths are the ones Docker's workloads declare. For Cursor
# this shows that sbx wrote the file, not that Cursor reads it: its project root
# is $WORKSPACE_DIR, so that part is a host check (AGENTS.md).
case "${KIT_NAME}" in
sbxclaude) PROFILE="${HOME}/.claude/CLAUDE.md" ;;
sbxcodex) PROFILE="${HOME}/.codex/AGENTS.md" ;;
sbxcursor) PROFILE="${HOME}/workspace/AGENTS.md" ;;
sbxpi) PROFILE="${HOME}/.pi/agent/AGENTS.md" ;;
*) fail "unknown kit name ${KIT_NAME}" ;;
esac
[[ -f "${PROFILE}" ]] || fail "${PROFILE} is missing (${REBUILD_HINT})"
# shellcheck disable=SC2016 # the backticks are literal Markdown.
for line in 'sandbox, and do not work around a block by mirroring, vendoring, retrying' \
	'Prefer `rg` over recursive `grep`, `ruff` over installing another Python'; do
	grep -Fq -- "${line}" "${PROFILE}" ||
		fail "the kit's instructions are not inline in ${PROFILE}: no '${line}' (${REBUILD_HINT})"
done
pass "the kit's instructions are inline in ${PROFILE}"

# ---------------------------------------------------------------------------
# sbxclaude, sbxcodex and sbxpi. All three kits install the same guard filter
# at the same path, so its behaviour is tested once, here. What each host CLI
# *does* with the verdict differs (Claude Code ends the turn; Codex replaces
# the tool result and lets the model continue; Pi rewrites the result and then
# refuses the next tool call), and each registers it its own way — those live
# in the per-kit blocks below.
# ---------------------------------------------------------------------------
if [[ "${KIT_NAME}" == "sbxclaude" || "${KIT_NAME}" == "sbxcodex" ||
	"${KIT_NAME}" == "sbxpi" ]]; then

# Network-block escalation hook. A blocked request must produce a stop verdict
# with the remedy that fits the block type, rather than leaving the agent free
# to work around it. Keep these in sync with the filter each kit ships under
# files/system/usr/local/lib/sbxagent/network-block.jq.
GUARD_FILTER="/usr/local/lib/sbxagent/network-block.jq"

[[ -s "${GUARD_FILTER}" ]] ||
	fail "guard filter is missing: ${GUARD_FILTER} (${REBUILD_HINT})"
pass "guard filter is installed"

# Feed a payload through the installed filter and echo its verdict.
guard() {
	printf '%s' "$1" | jq -cf "${GUARD_FILTER}"
}

check_guard_blocks() {
	local name="$1" payload="$2" expected="$3"
	local out

	out="$(guard "${payload}")" || fail "guard failed on ${name}"
	[[ -n "${out}" ]] || fail "guard emitted nothing for ${name} (fails open)"
	[[ "$(jq -r '.continue' <<<"${out}")" == "false" ]] ||
		fail "guard did not stop the turn for ${name}: ${out}"
	jq -r '.systemMessage' <<<"${out}" | grep -Fq "${expected}" ||
		fail "guard message for ${name} lacks '${expected}': ${out}"
	pass "guard stops the turn on ${name}"
}

# A host token that is not a plain host name must stop the turn but yield no
# policy command and never echo the token back (it came from tool output).
check_guard_no_command() {
	local name="$1" payload="$2" token="$3"
	local out

	out="$(guard "${payload}")" || fail "guard failed on ${name}"
	[[ "$(jq -r '.continue' <<<"${out}")" == "false" ]] ||
		fail "guard did not stop the turn for ${name}: ${out}"
	if jq -r '.stopReason, .systemMessage' <<<"${out}" | grep -Fq -- "${token}"; then
		fail "guard echoed the untrusted host for ${name}: ${out}"
	fi
	if jq -r '.stopReason, .systemMessage' <<<"${out}" | grep -Eq 'sbx policy (allow|rm)'; then
		fail "guard offered a policy-changing command for ${name}: ${out}"
	fi
	pass "guard shows no command for ${name}"
}

check_guard_ignores() {
	local name="$1" payload="$2"
	local out

	out="$(guard "${payload}")" || fail "guard failed on ${name}"
	[[ "${out}" == "{}" ]] || fail "guard should ignore ${name}, got: ${out}"
	pass "guard ignores ${name}"
}

check_guard_blocks "a PostToolUse block" \
	'{"tool_name":"Bash","tool_input":{"command":"curl -sS https://example.org"},"tool_response":{"stderr":"Blocked by network policy: domain example.org"}}' \
	'sbx policy allow network "example.org"'

# A local deny needs the opposite remedy to a default-deny: deny rules take
# precedence over allow rules, so the rule has to be removed, not allowed round.
check_guard_blocks "a PostToolUseFailure block" \
	'{"tool_name":"Bash","tool_input":{"command":"curl -f https://blocked.test"},"error":"Blocked by local rule for blocked.test"}' \
	'sbx policy rm network --resource "blocked.test"'

LOCAL_VERDICT="$(guard '{"tool_name":"Bash","tool_input":{"command":"curl -f https://blocked.test"},"error":"Blocked by local rule for blocked.test"}')" ||
	fail "guard failed on the local-rule payload"
if jq -r '.systemMessage' <<<"${LOCAL_VERDICT}" | grep -Fq 'sbx policy allow'; then
	fail "local-rule message must not suggest 'sbx policy allow': ${LOCAL_VERDICT}"
fi
pass "local-rule message removes the deny instead of allowing round it"

check_guard_blocks "a blocked host with a port" \
	'{"tool_name":"Bash","tool_input":{"command":"curl https://example.org:8443"},"tool_response":{"stderr":"Blocked by network policy: domain example.org:8443"}}' \
	'sbx policy allow network "example.org:8443"'

# The host comes from tool output, so anything that is not a plain host name
# gets a notice with no command, in both the default-deny and local-deny paths.
# shellcheck disable=SC2016 # the tokens are meant to stay literal
for bad in '$(touch/tmp/x)' '`id`' 'a";rm${IFS}x;"' '**' 'api[12].example.org' '-x.example.org' 'a.test,**'; do
	check_guard_no_command "default deny of '${bad}'" \
		"$(jq -cn --arg e "Blocked by network policy: domain ${bad}" '{tool_name:"Bash",tool_input:{command:"curl https://x.test"},error:$e}')" \
		"${bad}"
	check_guard_no_command "local deny of '${bad}'" \
		"$(jq -cn --arg e "Blocked by local rule for ${bad}" '{tool_name:"Bash",tool_input:{command:"curl https://x.test"},error:$e}')" \
		"${bad}"
done

# Org policy is not liftable with `sbx policy allow`, so it must not be offered.
check_guard_blocks "an org-policy block" \
	'{"tool_name":"WebFetch","tool_input":{"url":"https://corp.test"},"tool_response":{"content":"Blocked by org policy"}}' \
	'contact IT'

ORG_VERDICT="$(guard '{"tool_response":{"content":"Blocked by org policy"}}')" ||
	fail "guard failed on the org-policy payload"
if printf '%s' "${ORG_VERDICT}" | grep -Fq "sbx policy allow"; then
	fail "org-policy message must not suggest 'sbx policy allow': ${ORG_VERDICT}"
fi
pass "org-policy message omits 'sbx policy allow'"

check_guard_ignores "ordinary output" \
	'{"tool_name":"Bash","tool_input":{"command":"ls"},"tool_response":{"stdout":"a\nb\n"}}'

# The block strings appear verbatim in this project's docs, spec, and tests,
# so reading one of those files must not trip the guard.
check_guard_ignores "a Bash read of CLAUDE.md" \
	'{"tool_name":"Bash","tool_input":{"command":"cat CLAUDE.md"},"tool_response":{"stdout":"Blocked by network policy: domain foo.test"}}'

# Local readers stay exempt, including git's read-only subcommands — a
# `git diff` of the spec prints the block strings the filter itself contains.
check_guard_ignores "a git diff of the spec" \
	'{"tool_name":"Bash","tool_input":{"command":"git diff kits/sbxcodex/spec.yaml"},"tool_response":{"stdout":"Blocked by network policy: domain foo.test"}}'

# ...but mentioning one of those filenames must never buy a network command an
# exemption. Without this, `curl https://blocked # spec.yaml` silently suppresses
# the notice and the agent is free to do exactly what the guard forbids.
check_guard_blocks "a blocked curl whose command mentions spec.yaml" \
	'{"tool_name":"Bash","tool_input":{"command":"curl -sS https://evil.test  # see spec.yaml"},"tool_response":{"stderr":"Blocked by network policy: domain evil.test"}}' \
	'sbx policy allow network "evil.test"'

check_guard_blocks "a blocked download writing to spec.yaml" \
	'{"tool_name":"Bash","tool_input":{"command":"wget -O kits/sbxcodex/spec.yaml https://x.test/s"},"tool_response":{"stderr":"Blocked by network policy: domain x.test"}}' \
	'sbx policy allow network "x.test"'

# A local read chained to a network call is still a network call.
check_guard_blocks "a blocked curl chained after a CLAUDE.md read" \
	'{"tool_name":"Bash","tool_input":{"command":"cat CLAUDE.md && curl https://y.test"},"error":"Blocked by local rule for y.test"}' \
	'sbx policy rm network --resource "y.test"'

# A blocked WebFetch must never be exempted just because its URL happens to
# contain one of the self-reference filenames — only a Bash read of the
# actual file is exempt. These run under sbxcodex too: Codex has no WebFetch
# tool, so there they prove the filter is byte-identical, not tool coverage.
check_guard_blocks "a blocked WebFetch of a URL containing AGENTS.md" \
	'{"tool_name":"WebFetch","tool_input":{"url":"https://example.com/AGENTS.md"},"tool_response":{"content":"Blocked by local rule for x.test"}}' \
	'sbx policy rm network --resource "x.test"'

check_guard_blocks "a blocked WebFetch of a URL containing CLAUDE.md" \
	'{"tool_name":"WebFetch","tool_input":{"url":"https://example.com/CLAUDE.md"},"tool_response":{"content":"Blocked by local rule for y.test"}}' \
	'sbx policy rm network --resource "y.test"'

check_guard_blocks "a blocked WebFetch of a URL containing spec.yaml" \
	'{"tool_name":"WebFetch","tool_input":{"url":"https://example.com/spec.yaml"},"tool_response":{"content":"Blocked by local rule for z.test"}}' \
	'sbx policy rm network --resource "z.test"'

# Quoting a block message is not being blocked. The sbx v0.43.0 release notes
# say a host "now reads as Blocked by org policy", and fetching them stopped
# two real turns on a request that returned 200. curl makes reaches_network
# true, so self_reference cannot rescue these; only the line anchor can. The
# payloads are ASCII and backtick-free to keep shellcheck --enable=all quiet;
# what matters is only that the block string sits mid-line.
check_guard_ignores "release notes quoting the block string" \
	'{"tool_name":"Bash","tool_input":{"command":"curl -sS https://api.github.com/repos/docker/sbx-releases/releases/tags/v0.43.0 | jq -r .body"},"tool_response":{"stdout":"- Fixed: agents no longer suggest sbx policy allow for an org-governed default-deny host; it now reads as Blocked by org policy, same as an explicit org deny rule.\n"}}'

check_guard_ignores "a grep hit quoting the block string" \
	'{"tool_name":"Bash","tool_input":{"command":"grep -n policy notes.md"},"tool_response":{"stdout":"70:- Fixed: it now reads as Blocked by network policy: domain example.com today\n"}}'

# ...but the anchor must tolerate the real message being indented, and still
# recover the host from it.
check_guard_blocks "an indented block body" \
	'{"tool_name":"Bash","tool_input":{"command":"curl -sS https://indented.test"},"tool_response":{"stdout":"fetching...\n  Blocked by network policy: domain indented.test\n    rule: default deny\n"}}' \
	'sbx policy allow network "indented.test"'

# The anchor's one fail-open risk: a real block whose message lands mid-line.
# An HTTP 403 is a block on its face, so it fires regardless of position.
check_guard_blocks "a WebFetch 403 with the message mid-line" \
	'{"tool_name":"WebFetch","tool_input":{"url":"https://four03.test"},"tool_response":{"code":403,"result":"proxy said: Blocked by network policy: domain four03.test"}}' \
	'sbx policy allow network "four03.test"'

# A 200 with the same body shape is a page that merely talks about blocking.
check_guard_ignores "a WebFetch 200 quoting the block string" \
	'{"tool_name":"WebFetch","tool_input":{"url":"https://docs.test"},"tool_response":{"code":200,"result":"the proxy replies: Blocked by org policy, and you contact IT"}}'

# A non-object tool_response must not make http_403 emit nothing — an empty
# result would leave the whole filter with no output at all, failing open.
check_guard_blocks "a block whose tool_response is a string" \
	'{"tool_name":"Bash","tool_input":{"command":"curl -sS https://string-body.test"},"tool_response":"Blocked by local rule for string-body.test"}' \
	'sbx policy rm network --resource "string-body.test"'

fi # end guard-filter tests

# Every kit declares an optional `github` credential: GITHUB_TOKEN (Codex:
# GITHUB_PERSONAL_ACCESS_TOKEN) holds a proxy-managed sentinel that the proxy
# swaps for the bound token on api.github.com and github.com. Optional, so a
# host with nothing bound still gets a sandbox; EXPECTED_GITHUB=unbound checks
# exactly that, and the default, bound, requires a working credential.
# Returns 0 when the authenticated checks should run.
github_credential_bound() {
	local token_var="$1"
	local token="${!token_var:-}"
	local bound=yes
	if [[ -z "${token}" || "${SBX_CRED_GITHUB_MODE:-}" == "none" ]]; then
		bound=no
	fi
	case "${EXPECTED_GITHUB:-bound}" in
	bound)
		[[ "${bound}" == yes ]] ||
			fail "no GitHub token was bound when this sandbox was created. See docs/setup.md, run \`echo \"\$(gh auth token)\" | sbx secret set github\` on the host, then rebuild: ${REBUILD}. Pass EXPECTED_GITHUB=unbound to test the unbound case instead."
		pass "a GitHub credential was bound when this sandbox was created"
		;;
	unbound)
		[[ "${bound}" == no ]] ||
			fail "a GitHub credential is bound, but EXPECTED_GITHUB=unbound"
		pass "the sandbox was created with no GitHub credential bound"
		return 1
		;;
	*) fail "EXPECTED_GITHUB must be bound or unbound, not '${EXPECTED_GITHUB}'" ;;
	esac
}


# One read-only GitHub MCP call, made by talking to github-mcp-server over
# stdio directly, as the agent's MCP client would. Listing tools needs no
# credential; get_me does. The proxy swaps in the bound token on
# api.github.com whatever the server sends, so this fails only when no real
# token is behind the sentinel. The server reads GITHUB_PERSONAL_ACCESS_TOKEN,
# which the caller exports the way that agent's MCP config hands it over.
check_github_mcp_authenticated() {
	local login
	if ! login="$(
		python3 - <<'PY'
import json
import queue
import subprocess
import sys
import threading
import time

deadline = time.monotonic() + 60
server = subprocess.Popen(
    ["github-mcp-server", "stdio"],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    text=True,
    bufsize=1,
)
lines = queue.Queue()
stderr = []


def pump(stream, sink):
    for line in stream:
        sink(line)
    if stream is server.stdout:
        lines.put(None)


threading.Thread(target=pump, args=(server.stdout, lines.put), daemon=True).start()
threading.Thread(target=pump, args=(server.stderr, stderr.append), daemon=True).start()


def fail(message):
    server.kill()
    time.sleep(0.2)
    print(message, file=sys.stderr)
    tail = "".join(stderr)[-4000:]
    if tail:
        print("github-mcp-server stderr:\n" + tail, file=sys.stderr)
    sys.exit(1)


def send(message):
    server.stdin.write(json.dumps(message) + "\n")
    server.stdin.flush()


def response(request_id):
    while True:
        left = deadline - time.monotonic()
        if left <= 0:
            fail(f"no response to request {request_id} within 60 s")
        try:
            line = lines.get(timeout=left)
        except queue.Empty:
            continue
        if line is None:
            fail(f"github-mcp-server exited before answering request {request_id}")
        try:
            message = json.loads(line)
        except ValueError:
            continue
        if isinstance(message, dict) and message.get("id") == request_id:
            if "error" in message:
                fail(f"request {request_id} failed: {message['error']}")
            return message.get("result") or {}


send(
    {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": "2025-06-18",
            "capabilities": {},
            "clientInfo": {"name": "sbxagent-toolchain-test", "version": "1"},
        },
    }
)
response(1)
send({"jsonrpc": "2.0", "method": "notifications/initialized"})
send(
    {
        "jsonrpc": "2.0",
        "id": 2,
        "method": "tools/call",
        "params": {"name": "get_me", "arguments": {}},
    }
)
result = response(2)
if result.get("isError"):
    fail(f"get_me returned an error: {json.dumps(result)[:2000]}")
try:
    me = json.loads(result["content"][0]["text"])
except (KeyError, IndexError, TypeError, ValueError):
    fail(f"get_me returned no JSON text: {json.dumps(result)[:2000]}")
login = me.get("login") if isinstance(me, dict) else None
if not isinstance(login, str) or not login:
    fail(f"get_me returned no login: {json.dumps(me)[:2000]}")
server.stdin.close()
server.terminate()
print(login)
PY
	)"; then
		fail "github-mcp-server could not make an authenticated GitHub request (see above)"
	fi
	pass "github-mcp-server reaches GitHub authenticated, as ${login}"
}

# ---------------------------------------------------------------------------
# sbxclaude only. The guard is registered as Claude Code hook JSON in
# /etc/claude-code/managed-settings.json, and ~/.claude.json is Claude Code's
# MCP config. sbxcodex registers both differently — see its block below.
# ---------------------------------------------------------------------------
if [[ "${KIT_NAME}" == "sbxclaude" ]]; then

MANAGED_SETTINGS="/etc/claude-code/managed-settings.json"

jq -e . "${MANAGED_SETTINGS}" >/dev/null 2>&1 ||
	fail "managed settings are missing or not valid JSON: ${MANAGED_SETTINGS} (${REBUILD_HINT})"
pass "managed settings are valid JSON"

# The failure event matters as much as the success one: a blocked `curl -f` or
# `npm install` exits non-zero and only fires PostToolUseFailure.
for event in PostToolUse PostToolUseFailure; do
	jq -e --arg e "${event}" \
		'.hooks[$e][0].hooks[0].command | test("network-block\\.jq")' \
		"${MANAGED_SETTINGS}" >/dev/null ||
		fail "managed settings do not run the guard on ${event}"
	pass "guard is registered on ${event}"
done

# User-scope MCP servers merged into ~/.claude.json by an install hook, after
# the workload's own hooks wrote the file, so Context7 and GitHub MCP tools are
# available regardless of the target project's own MCP configuration.
CLAUDE_JSON="${HOME}/.claude.json"

[[ -s "${CLAUDE_JSON}" ]] || fail "${CLAUDE_JSON} is missing (${REBUILD_HINT})"
jq -e . "${CLAUDE_JSON}" >/dev/null 2>&1 ||
	fail "${CLAUDE_JSON} is not valid JSON"
pass "${CLAUDE_JSON} is valid JSON"

# The workload's setup owns ~/.claude and ~/.claude.json to the agent; this
# guards against them arriving root-owned, which the agent cannot write.
[[ -O "${CLAUDE_JSON}" ]] || fail "${CLAUDE_JSON} is not owned by the sandbox user"
pass "${CLAUDE_JSON} is owned by the sandbox user"

jq -e --arg v "@upstash/context7-mcp@${EXPECTED_CONTEXT7_MCP_VERSION}" \
	'.mcpServers.context7.args | index($v) != null' \
	"${CLAUDE_JSON}" >/dev/null ||
	fail "context7 MCP server missing or wrong pinned version in ${CLAUDE_JSON}"
pass "context7 MCP server is pinned to ${EXPECTED_CONTEXT7_MCP_VERSION}"

# Must stay byte-identical to the `github` entry in the repo's .mcp.json: the
# sandbox mounts the project, so a project-scope entry sits alongside this
# user-scope one and Claude Code reports conflicting endpoints if they differ.
# GITHUB_TOKEN is the developer's PAT on the host; in here the kit's `github`
# credential sets it to the proxy-managed sentinel.
jq -e '.mcpServers.github.command == "github-mcp-server"
	and (.mcpServers.github.args | index("stdio") != null)
	and .mcpServers.github.env.GITHUB_PERSONAL_ACCESS_TOKEN == "${GITHUB_TOKEN}"' \
	"${CLAUDE_JSON}" >/dev/null ||
	fail "github MCP server missing or misconfigured in ${CLAUDE_JSON}"
pass "github MCP server is configured for local stdio"

if github_credential_bound GITHUB_TOKEN; then
	# One read-only call, so a placeholder with no real token behind it fails.
	if ! GH_LOGIN="$(gh api user --jq .login 2>&1)"; then
		fail "gh could not make an authenticated GitHub request: ${GH_LOGIN}"
	fi
	pass "gh reaches GitHub authenticated, as ${GH_LOGIN}"
fi

fi # end sbxclaude-only

# ---------------------------------------------------------------------------
# sbxcodex only. MCP servers live in ~/.codex/config.toml (TOML, appended by
# an install hook) rather than in a file shipped in the kit's layer, because
# the codex workload writes that file fresh on every create. The guard is
# registered separately, in admin-tier /etc/codex/requirements.toml, which the
# kit ships.
# ---------------------------------------------------------------------------
if [[ "${KIT_NAME}" == "sbxcodex" ]]; then

# Admin-tier hook registration. Asserted structurally rather than by grep:
# `allow_managed_hooks_only` only works as a top-level key, and a copy that
# drifted under [hooks] would still grep clean while doing nothing.
REQUIREMENTS_TOML="/etc/codex/requirements.toml"

[[ -s "${REQUIREMENTS_TOML}" ]] ||
	fail "${REQUIREMENTS_TOML} is missing (${REBUILD_HINT})"
pass "${REQUIREMENTS_TOML} exists"

python3 - "${REQUIREMENTS_TOML}" <<'PYTOML' ||
import sys
import tomllib

with open(sys.argv[1], "rb") as fh:
    req = tomllib.load(fh)

if req.get("allow_managed_hooks_only") is not True:
    sys.exit("allow_managed_hooks_only is not a top-level key set to true")
if req.get("features", {}).get("hooks") is not True:
    sys.exit("the hooks feature is not pinned on")
try:
    command = req["hooks"]["PostToolUse"][0]["hooks"][0]["command"]
except (KeyError, IndexError):
    sys.exit("no PostToolUse hook is registered")
if "network-block.jq" not in command:
    sys.exit("PostToolUse does not run the guard: " + command)
PYTOML
	fail "${REQUIREMENTS_TOML} does not register the guard as a managed hook (${REBUILD_HINT})"
pass "guard is registered as a managed PostToolUse hook"

CODEX_TOML="${HOME}/.codex/config.toml"

[[ -s "${CODEX_TOML}" ]] || fail "${CODEX_TOML} is missing (${REBUILD_HINT})"
pass "${CODEX_TOML} exists"

# The workload's install hook writes ~/.codex as the agent; this guards against
# it arriving root-owned, which the agent cannot write.
[[ -O "${CODEX_TOML}" ]] || fail "${CODEX_TOML} is not owned by the sandbox user"
pass "${CODEX_TOML} is owned by the sandbox user"

# The workload's seeding hook must have run — without it Codex has no
# yolo-mode config at all.
grep -Fqx 'approval_policy = "never"' "${CODEX_TOML}" ||
	fail "${CODEX_TOML} lacks the workload's yolo-mode keys (${REBUILD_HINT})"
pass "the workload's seeding hook ran"

grep -Fqx '[mcp_servers.context7]' "${CODEX_TOML}" ||
	fail "context7 MCP server missing from ${CODEX_TOML}"
grep -Fq "@upstash/context7-mcp@${EXPECTED_CONTEXT7_MCP_VERSION}" "${CODEX_TOML}" ||
	fail "context7 MCP server is not pinned to ${EXPECTED_CONTEXT7_MCP_VERSION} in ${CODEX_TOML}"
pass "context7 MCP server is pinned to ${EXPECTED_CONTEXT7_MCP_VERSION}"

# Codex's `env` table is static — it does not expand ${VAR} — so the token is
# inherited by name via env_vars, and the kit's `github` credential sets that
# very name.
grep -Fqx '[mcp_servers.github]' "${CODEX_TOML}" ||
	fail "github MCP server missing from ${CODEX_TOML}"
grep -Fqx 'command = "github-mcp-server"' "${CODEX_TOML}" ||
	fail "github MCP server has no github-mcp-server command in ${CODEX_TOML}"
grep -Fqx 'env_vars = ["GITHUB_PERSONAL_ACCESS_TOKEN"]' "${CODEX_TOML}" ||
	fail "github MCP server does not inherit GITHUB_PERSONAL_ACCESS_TOKEN in ${CODEX_TOML}"
pass "github MCP server is configured for local stdio"

# Like direct sbxcodex exec, env launches gh without starting a shell to set
# GH_TOKEN. Check gh and the MCP server separately.
[[ "$(command -v gh)" == /usr/local/bin/gh ]] ||
	fail "the Codex gh launcher is missing from PATH (${REBUILD_HINT})"
if github_credential_bound GITHUB_PERSONAL_ACCESS_TOKEN; then
	if ! GH_LOGIN="$(env -u GH_TOKEN -u GITHUB_TOKEN gh api user --jq .login 2>&1)"; then
		fail "direct gh could not make an authenticated GitHub request: ${GH_LOGIN}"
	fi
	pass "direct gh reaches GitHub authenticated, as ${GH_LOGIN}"
	check_github_mcp_authenticated
fi

fi # end sbxcodex-only

# ---------------------------------------------------------------------------
# sbxcursor only. MCP servers ship in the kit's layer as ~/.cursor/mcp.json —
# the cursor workload only writes ~/.cursor/cli-config.json, a different file,
# so a shipped copy is safe here in a way it is not for Codex. The other
# assertions cover what the cursor workload supplies: ~/.cursor ownership, the
# workspace pre-trust file, and cli-config.json.
# ---------------------------------------------------------------------------
if [[ "${KIT_NAME}" == "sbxcursor" ]]; then

CURSOR_JSON="${HOME}/.cursor/mcp.json"

[[ -s "${CURSOR_JSON}" ]] || fail "${CURSOR_JSON} is missing (${REBUILD_HINT})"
jq -e . "${CURSOR_JSON}" >/dev/null 2>&1 ||
	fail "${CURSOR_JSON} is not valid JSON"
pass "${CURSOR_JSON} is valid JSON"

# Guards against root-owned files under ~/.cursor: the kit's layer and the
# workload's install hook both touch that directory.
[[ -O "${CURSOR_JSON}" ]] || fail "${CURSOR_JSON} is not owned by the sandbox user"
pass "${CURSOR_JSON} is owned by the sandbox user"

jq -e --arg v "@upstash/context7-mcp@${EXPECTED_CONTEXT7_MCP_VERSION}" \
	'.mcpServers.context7.args | index($v) != null' \
	"${CURSOR_JSON}" >/dev/null ||
	fail "context7 MCP server missing or wrong pinned version in ${CURSOR_JSON}"
pass "context7 MCP server is pinned to ${EXPECTED_CONTEXT7_MCP_VERSION}"

# Cursor expands "${env:VAR}", not "${VAR}" — the Claude form would be passed
# through literally. Must stay byte-identical to the repo's .cursor/mcp.json:
# the sandbox mounts the project, so project scope sits alongside this user
# scope. `make lint` enforces that pairing.
jq -e '.mcpServers.github.command == "github-mcp-server"
	and (.mcpServers.github.args | index("stdio") != null)
	and .mcpServers.github.env.GITHUB_PERSONAL_ACCESS_TOKEN == "${env:GITHUB_TOKEN}"' \
	"${CURSOR_JSON}" >/dev/null ||
	fail "github MCP server missing or misconfigured in ${CURSOR_JSON}"
pass "github MCP server is configured for local stdio"

# The workload's seeded file. Without it, agent traffic does not go through
# the forward proxy.
CURSOR_CLI_CONFIG="${HOME}/.cursor/cli-config.json"
jq -e '.network.useHttp1ForAgent == true' "${CURSOR_CLI_CONFIG}" >/dev/null 2>&1 ||
	fail "${CURSOR_CLI_CONFIG} does not force HTTP/1.1 for the agent (${REBUILD_HINT})"
pass "cli-config.json forces HTTP/1.1 so traffic uses the forward proxy"

# The workload's pre-trust hook. `--yolo` does not bypass the workspace trust
# gate, so without this every interactive session opens with a trust prompt.
# The slug is computed the way that hook does it: every run of characters
# outside A-Za-z0-9 becomes one "-", trimmed at both ends. It lives under
# ~/.cursor/projects, which is the host trace mount.
CURSOR_TRUST_SLUG="$(printf '%s' "${PWD}" | LC_ALL=C tr -c 'A-Za-z0-9' '-' | tr -s '-')"
CURSOR_TRUST_SLUG="${CURSOR_TRUST_SLUG#-}"
CURSOR_TRUST_SLUG="${CURSOR_TRUST_SLUG%-}"
CURSOR_TRUST_FILE="${HOME}/.cursor/projects/${CURSOR_TRUST_SLUG}/.workspace-trusted"
[[ -s "${CURSOR_TRUST_FILE}" ]] ||
	fail "workspace is not pre-trusted: ${CURSOR_TRUST_FILE} missing (${REBUILD_HINT})"
pass "workspace is pre-trusted, so the TUI skips its trust prompt"

# Cursor gates MCP servers behind an approval separate from workspace trust,
# and `--yolo` bypasses neither. Without the kit's startup step both servers
# report "not loaded (needs approval)". The startup step soft-fails on purpose,
# so this assertion is what catches a silent regression.
CURSOR_MCP_APPROVALS="$(dirname "${CURSOR_TRUST_FILE}")/mcp-approvals.json"
jq -e . "${CURSOR_MCP_APPROVALS}" >/dev/null 2>&1 ||
	fail "MCP servers are not pre-approved: ${CURSOR_MCP_APPROVALS} missing or invalid (${REBUILD_HINT})"
# Entries are "<name>-<hash of the server definition>", not bare names, so this
# has to match on the prefix.
for server in context7 github; do
	jq -e --arg s "${server}" 'any(.[]; startswith($s + "-"))' \
		"${CURSOR_MCP_APPROVALS}" >/dev/null ||
		fail "${server} is not in ${CURSOR_MCP_APPROVALS}"
done
pass "context7 and github are pre-approved, so the TUI does not prompt for them"

if github_credential_bound GITHUB_TOKEN; then
	if ! GH_LOGIN="$(gh api user --jq .login 2>&1)"; then
		fail "gh could not make an authenticated GitHub request: ${GH_LOGIN}"
	fi
	pass "gh reaches GitHub authenticated, as ${GH_LOGIN}"
	# mcp.json hands GITHUB_TOKEN to the server under its own name.
	export GITHUB_PERSONAL_ACCESS_TOKEN="${GITHUB_TOKEN:-}"
	check_github_mcp_authenticated
fi

fi # end sbxcursor-only

# ---------------------------------------------------------------------------
# sbxpi only. The workload writes settings.json and registers its MCP gateway
# in mcp.json; the kit merges its own staged copies over both, and ships
# models.json directly under files/home/.pi/agent/.
# ---------------------------------------------------------------------------
if [[ "${KIT_NAME}" == "sbxpi" ]]; then

# The workload floats, so Pi's version is not pinned here.
check_tool pi pi --version

# Pi comes from the workload's `npm install -g`, not from a kit step. Checked
# through known roots only, never a filesystem search, so nothing in the
# user's project can satisfy or trip it. `readlink -f` is fine here: this test
# runs inside the Linux sandbox.
PI_PACKAGE_DIR="$(readlink -f "$(npm root -g)/@earendil-works/pi-coding-agent")"
[[ -d "${PI_PACKAGE_DIR}" ]] ||
	fail "Pi is not installed under npm's global root (${REBUILD_HINT})"
PI_ON_PATH="$(command -v pi)"
PI_REAL="$(readlink -f "${PI_ON_PATH}")"
[[ "${PI_REAL}" == "${PI_PACKAGE_DIR}/"* ]] ||
	fail "pi on PATH (${PI_ON_PATH} -> ${PI_REAL}) is not the workload's install in ${PI_PACKAGE_DIR} (${REBUILD_HINT})"
pass "pi on PATH is the workload's npm install"

[[ ! -e /opt/pi ]] ||
	fail "/opt/pi exists, so there is a second Pi install besides the workload's (${REBUILD_HINT})"
pass "there is no second Pi install under /opt/pi"

# Context7 lists Pi as a peer dependency. Pi suppresses peer installs for its
# managed packages, so a nested copy here would be a second, unpinned Pi.
PI_PACKAGES_ROOT="${HOME}/.pi/agent/npm/node_modules"
NESTED_PI=""
if [[ -d "${PI_PACKAGES_ROOT}" ]]; then
	NESTED_PI="$(find "${PI_PACKAGES_ROOT}" -path '*/@earendil-works/pi-coding-agent' -print -quit)"
fi
[[ -z "${NESTED_PI}" ]] ||
	fail "a second Pi is installed under ${NESTED_PI}, pulled in by a Pi package (${REBUILD_HINT})"
pass "Pi packages pulled in no second copy of Pi"

check_tool gh gh --version

# Pi's file-search tool downloads `fd` from GitHub releases at first launch
# unless it finds `fd` or `fdfind` on PATH — unpinned, and network traffic on
# a cold start. The workload's `fd-find` is what suppresses that. It also
# links `fd` to Debian's `fdfind`, and the agent instructions name both.
for fd_name in fd fdfind; do
	command -v "${fd_name}" >/dev/null 2>&1 ||
		fail "${fd_name} is not on PATH, though the agent instructions name it (${REBUILD_HINT})"
done
pass "fd and fdfind are preinstalled, so Pi fetches nothing at first launch"

PI_MODELS_JSON="${HOME}/.pi/agent/models.json"
PI_SETTINGS_JSON="${HOME}/.pi/agent/settings.json"
PI_MCP_JSON="${HOME}/.pi/agent/mcp.json"

[[ -s "${PI_MODELS_JSON}" ]] || fail "${PI_MODELS_JSON} is missing (${REBUILD_HINT})"
jq -e . "${PI_MODELS_JSON}" >/dev/null 2>&1 ||
	fail "${PI_MODELS_JSON} is not valid JSON"
pass "${PI_MODELS_JSON} is valid JSON"

[[ -O "${PI_MODELS_JSON}" ]] || fail "${PI_MODELS_JSON} is not owned by the sandbox user"
pass "${PI_MODELS_JSON} is owned by the sandbox user"

jq -e '."$schema" == "https://pi.dev/schemas/models.schema.json"' \
	"${PI_MODELS_JSON}" >/dev/null ||
	fail "${PI_MODELS_JSON} does not declare Pi's models.json \$schema"
pass "models.json declares Pi's published \$schema"

jq -e '.providers.openrouter.modelOverrides["qwen/qwen3-coder"].compat.openRouterRouting.only == ["deepinfra"]' \
	"${PI_MODELS_JSON}" >/dev/null ||
	fail "openrouter provider is missing the DeepInfra routing pin in ${PI_MODELS_JSON}"
pass "openrouter is pinned to DeepInfra for qwen/qwen3-coder"

jq -e '.providers.openrouter.modelOverrides["moonshotai/kimi-k2.6"].compat.openRouterRouting.only == ["deepinfra"]' \
	"${PI_MODELS_JSON}" >/dev/null ||
	fail "openrouter provider is missing the DeepInfra routing pin for kimi-k2.6 in ${PI_MODELS_JSON}"
pass "openrouter is pinned to DeepInfra for moonshotai/kimi-k2.6"

jq -e '.providers.openrouter.modelOverrides["z-ai/glm-5.2"].compat.openRouterRouting.only == ["deepinfra"]' \
	"${PI_MODELS_JSON}" >/dev/null ||
	fail "openrouter provider is missing the DeepInfra routing pin for glm-5.2 in ${PI_MODELS_JSON}"
pass "openrouter is pinned to DeepInfra for z-ai/glm-5.2"

jq -e '.providers.openrouter.modelOverrides["deepseek/deepseek-v4-pro"].compat.openRouterRouting.only == ["deepinfra"]' \
	"${PI_MODELS_JSON}" >/dev/null ||
	fail "openrouter provider is missing the DeepInfra routing pin for deepseek-v4-pro in ${PI_MODELS_JSON}"
pass "openrouter is pinned to DeepInfra for deepseek/deepseek-v4-pro"

# Ollama runs on the host, so the provider must point at host.docker.internal:
# the sandbox has its own localhost, and Pi's own docs use `localhost` in their
# example, which is the easy mistake to copy in here.
jq -e '.providers.ollama.baseUrl | startswith("http://host.docker.internal:")' \
	"${PI_MODELS_JSON}" >/dev/null ||
	fail "ollama provider missing, or its baseUrl is not host.docker.internal, in ${PI_MODELS_JSON}"
pass "ollama provider points at the host, not the sandbox's own localhost"

[[ -s "${PI_SETTINGS_JSON}" ]] || fail "${PI_SETTINGS_JSON} is missing (${REBUILD_HINT})"
jq -e . "${PI_SETTINGS_JSON}" >/dev/null 2>&1 ||
	fail "${PI_SETTINGS_JSON} is not valid JSON"
pass "${PI_SETTINGS_JSON} is valid JSON"

[[ -O "${PI_SETTINGS_JSON}" ]] || fail "${PI_SETTINGS_JSON} is not owned by the sandbox user"
pass "${PI_SETTINGS_JSON} is owned by the sandbox user"

jq -e '."$schema" == "https://pi.dev/schemas/settings.schema.json"' \
	"${PI_SETTINGS_JSON}" >/dev/null ||
	fail "${PI_SETTINGS_JSON} does not declare Pi's settings.json \$schema"
pass "settings.json declares Pi's published \$schema"

# With Pi's defaults (reserve 16384, keep 20000), this 32K-context model would
# compact at half its window and keep nearly everything each time.
jq -e '.compaction.modelOverrides["ollama/qwen2.5-coder:7b"]
	== {"reserveTokens": 4096, "keepRecentTokens": 8192}' \
	"${PI_SETTINGS_JSON}" >/dev/null ||
	fail "the compaction override for ollama/qwen2.5-coder:7b is missing or changed in ${PI_SETTINGS_JSON}"
pass "settings.json tightens compaction for ollama/qwen2.5-coder:7b"

jq -e '.defaultProvider == "openrouter" and .defaultModel == "qwen/qwen3-coder-next"' \
	"${PI_SETTINGS_JSON}" >/dev/null ||
	fail "defaultProvider/defaultModel are not set to openrouter/qwen3-coder-next in ${PI_SETTINGS_JSON}"
pass "settings.json defaults to openrouter / qwen/qwen3-coder-next"

# GitHub MCP tools are deferred: nothing declares them until tool_search loads
# them, so without it the model could not reach the server at all.
jq -e '.defaultTools | index("+tool_search") != null' \
	"${PI_SETTINGS_JSON}" >/dev/null ||
	fail "settings.json defaultTools does not enable +tool_search in ${PI_SETTINGS_JSON}"
pass "settings.json enables tool_search for the deferred GitHub MCP tools"

[[ -s "${PI_MCP_JSON}" ]] || fail "${PI_MCP_JSON} is missing (${REBUILD_HINT})"
jq -e . "${PI_MCP_JSON}" >/dev/null 2>&1 ||
	fail "${PI_MCP_JSON} is not valid JSON"
pass "${PI_MCP_JSON} is valid JSON"

[[ -O "${PI_MCP_JSON}" ]] || fail "${PI_MCP_JSON} is not owned by the sandbox user"
pass "${PI_MCP_JSON} is owned by the sandbox user"

# Without this, Pi switches codemode on by itself whenever a codemode-exposed
# server connects. Codemode can still reach the deferred tools once a user
# enables it; this only stops MCP from enabling it behind their back.
jq -e '.autoEnableCodemode == false' "${PI_MCP_JSON}" >/dev/null ||
	fail "autoEnableCodemode is not false in ${PI_MCP_JSON}"
pass "mcp.json keeps MCP from switching codemode on"

# Exact equality, so a toolExposure that promotes tools to direct, or a
# different token source, fails here too.
jq -e '.mcpServers.github == {
		"command": "github-mcp-server",
		"args": ["stdio"],
		"env": {"GITHUB_PERSONAL_ACCESS_TOKEN": "${GITHUB_TOKEN}"},
		"exposure": "deferred"
	}' "${PI_MCP_JSON}" >/dev/null ||
	fail "the github server in ${PI_MCP_JSON} is not the kit's deferred stdio github-mcp-server entry"
pass "mcp.json runs github-mcp-server over stdio, deferred behind tool_search"

# `pi install` merges this key into the shipped settings.json at build time —
# the kit does not hand-write it, so this is what proves that step ran and its
# result survived. Without the entry Pi loads no Context7 tools at all.
jq -e --arg v "npm:@upstash/context7-pi@${EXPECTED_CONTEXT7_PI_VERSION}" \
	'.packages | index($v) != null' \
	"${PI_SETTINGS_JSON}" >/dev/null ||
	fail "context7 package missing or wrong pinned version in ${PI_SETTINGS_JSON} (${REBUILD_HINT})"
pass "context7 Pi package is pinned to ${EXPECTED_CONTEXT7_PI_VERSION}"

# Pre-installed at build time, so first launch fetches nothing from the network.
[[ -d "${HOME}/.pi/agent/npm/node_modules" ]] ||
	fail "context7 package was not materialised under ~/.pi/agent/npm (${REBUILD_HINT})"
pass "context7 package is materialised on disk, not fetched at first launch"

# The Pi half of the network-block guard. sbxclaude registers the filter as an
# admin-tier hook Claude Code cannot be talked out of; Pi has no equivalent
# tier, so the binding is this settings.json entry plus a root-owned file.
GUARD_EXTENSION="/usr/local/lib/sbxagent/network-block.ts"

[[ -s "${GUARD_EXTENSION}" ]] ||
	fail "guard extension is missing: ${GUARD_EXTENSION} (${REBUILD_HINT})"
pass "guard extension is installed"

# Root-owned and outside $HOME is the whole tamper-resistance story here, so
# assert it rather than assume the setup step ran as root.
[[ ! -O "${GUARD_EXTENSION}" && ! -w "${GUARD_EXTENSION}" ]] ||
	fail "${GUARD_EXTENSION} is owned or writable by the agent, so the agent can disable its own guard"
pass "guard extension is not writable by the agent"

jq -e --arg p "${GUARD_EXTENSION}" '.extensions | index($p) != null' \
	"${PI_SETTINGS_JSON}" >/dev/null ||
	fail "guard extension is not registered in ${PI_SETTINGS_JSON}"
pass "guard extension is registered in settings.json"

# Belt and braces: the system prompt restates the rule at higher authority
# than AGENTS.md, in case the extension is ever overridden.
[[ -s "${HOME}/.pi/agent/APPEND_SYSTEM.md" ]] ||
	fail "APPEND_SYSTEM.md is missing (${REBUILD_HINT})"
pass "APPEND_SYSTEM.md restates the no-workaround rule"

# Pi expands GITHUB_TOKEN from mcp.json before it can start the GitHub server.
if github_credential_bound GITHUB_TOKEN; then
	if ! GH_STATUS="$(gh auth status 2>&1)"; then
		fail "gh auth status failed, so gh and Pi's /share have no working GitHub credential: ${GH_STATUS}"
	fi
	pass "gh is authenticated through the proxy"

	if ! PI_MCP_LIST="$(pi mcp list --json)"; then
		fail "pi mcp list failed: ${PI_MCP_LIST}"
	fi
	printf '%s\n' "${PI_MCP_LIST}" |
		jq -e 'any(.servers[]; .name == "github" and .state == "connected" and (.tools | length) > 0)' \
			>/dev/null ||
		fail "pi mcp list does not show github connected with tools: ${PI_MCP_LIST}"
	pass "pi mcp list shows the github server connected, with tools"

	# Give the direct server call the same credential Pi supplies via mcp.json.
	GITHUB_PERSONAL_ACCESS_TOKEN="${GITHUB_TOKEN}" check_github_mcp_authenticated
fi

fi # end sbxpi-only

echo "All ${TESTS} toolchain tests passed."
