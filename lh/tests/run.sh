#!/usr/bin/env bash
# Tests for lh. External programs (bootc, flatpak, brew, distrobox,
# systemctl, sudo and friends) are replaced by one fake program that logs
# every call and answers from a list of rules, so nothing on the machine
# running the tests is changed.
#
# Run it in a Fedora container (needs bash 5 and python3):
#   podman run --rm -v "$PWD/lh:/lh:ro" quay.io/fedora/fedora:45 bash /lh/tests/run.sh
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LH_SRC="$(dirname "${HERE}")"
LH="${LH_SRC}/lh"

if ((BASH_VERSINFO[0] < 5)); then
    echo "These tests need bash 5 or newer (this is ${BASH_VERSION})." >&2
    exit 1
fi
if ! command -v python3 >/dev/null; then
    echo "These tests need python3. In a Fedora container: dnf5 install -y python3" >&2
    exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
BIN="${WORK}/bin"
FIX="${WORK}/fixtures"
STUB="${WORK}/stub"
STUB_LOG="${WORK}/calls.log"
STUB_RULES="${WORK}/rules"
STUB_DEFAULTS="${WORK}/defaults"
SYS_PATH="${PATH}"
mkdir -p "${FIX}"

# ---------------------------------------------------------------------------
# The fake program
# ---------------------------------------------------------------------------

cat >"${STUB}" <<'EOF'
#!/usr/bin/env bash
name="${0##*/}"
call="${name} $*"
printf '%s\n' "${call}" >>"${STUB_LOG}"
case "${name}" in
    sudo)
        [[ "${1:-}" == "-v" ]] && exit 0
        [[ "${1:-}" == "--" ]] && shift
        exec env LH_EUID=0 "$@"
        ;;
    pkexec)
        exec env LH_EUID=0 "$@"
        ;;
esac
for rules in "${STUB_RULES}" "${STUB_DEFAULTS}"; do
    [[ -f "${rules}" ]] || continue
    while IFS=$'\t' read -r pattern rc out; do
        # shellcheck disable=SC2053
        [[ "${call}" == ${pattern} ]] || continue
        if [[ -n "${out:-}" ]]; then
            target=""
            if [[ "${name}" == "curl" ]]; then
                args=("$@")
                for ((i = 0; i < ${#args[@]}; i++)); do
                    [[ "${args[i]}" == "-o" ]] && target="${args[i + 1]:-}"
                done
            fi
            if [[ -n "${target}" && "${target}" != "/dev/null" ]]; then
                cat "${out}" >"${target}"
            else
                cat "${out}"
            fi
        fi
        exit "${rc}"
    done <"${rules}"
done
exit 0
EOF
chmod +x "${STUB}"

STUB_NAMES=(bootc flatpak brew distrobox systemctl sudo pkexec curl git timedatectl df)

# The rest of the system's programs, minus the ones above, so that a test
# can make a program "missing" and lh never reaches the real one (a real
# sudo would reset the environment and run outside the test).
SYS_BIN="${WORK}/sys"
mkdir -p "${SYS_BIN}"
IFS=: read -r -a path_dirs <<<"${SYS_PATH}"
for dir in "${path_dirs[@]}"; do
    for prog in "${dir}"/*; do
        name="${prog##*/}"
        [[ -x "${prog}" && ! -d "${prog}" && ! -e "${SYS_BIN}/${name}" ]] || continue
        [[ " ${STUB_NAMES[*]} " == *" ${name} "* ]] && continue
        ln -s "${prog}" "${SYS_BIN}/${name}"
    done
done
SYS_PATH="${SYS_BIN}"

RULE_N=0
# rule PATTERN RC [OUTPUT]: the first matching rule answers. Test rules are
# checked before the defaults.
rule_into() {
    local file="$1" pattern="$2" rc="$3" out=""
    if (($# > 3)); then
        RULE_N=$((RULE_N + 1))
        out="${WORK}/out.${RULE_N}"
        printf '%s\n' "$4" >"${out}"
    fi
    printf '%s\t%s\t%s\n' "${pattern}" "${rc}" "${out}" >>"${file}"
}
rule() { rule_into "${STUB_RULES}" "$@"; }
rule_file() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"${STUB_RULES}"; }
hide() { rm -f "${BIN}/$1"; }

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

BOOTED='{"image":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry"},"version":"45.20261129.7","timestamp":"2026-11-29T02:09:08Z","imageDigest":"sha256:18208c"},"cachedUpdate":null,"incompatible":false,"pinned":false,"store":"ostreeContainer","ostree":{"stateroot":"default","checksum":"6cd0","deploySerial":0}}'
STAGED='{"image":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry"},"version":"45.20261130.2","timestamp":"2026-11-30T02:10:00Z","imageDigest":"sha256:99aa"},"cachedUpdate":null,"incompatible":false,"pinned":false,"store":"ostreeContainer","ostree":{"stateroot":"default","checksum":"77ee","deploySerial":0}}'
ROLLBACK='{"image":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry"},"version":"45.20261128.3","timestamp":"2026-11-28T02:23:01Z","imageDigest":"sha256:6263"}}'

host_json() {
    # host_json STAGED ROLLBACK [SIGNATURE] [BOOTORDER] [BOOTED]
    local sig="${3:-\"containerPolicy\"}" order="${4:-default}" booted="${5:-${BOOTED}}"
    printf '{"apiVersion":"org.containers.bootc/v1","kind":"BootcHost","metadata":{"name":"host"},"spec":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry","signature":%s},"bootOrder":"%s"},"status":{"staged":%s,"booted":%s,"rollback":%s}}\n' \
        "${sig}" "${order}" "$1" "${booted}" "$2"
}

host_json null null >"${FIX}/booted-only.json"
host_json "${STAGED}" "${ROLLBACK}" >"${FIX}/staged.json"
host_json null "${ROLLBACK}" >"${FIX}/rollback.json"
host_json null "${ROLLBACK}" '"containerPolicy"' rollback >"${FIX}/rollback-queued.json"
host_json null "${ROLLBACK}" '"insecure"' >"${FIX}/insecure.json"
host_json null null '"containerPolicy"' default null >"${FIX}/nulls.json"
echo 'error: This command requires root privileges' >"${FIX}/bootc-error.txt"

cat >"${FIX}/os-release" <<'EOF'
NAME="LinuxHint OS"
ID=linuxhint
ID_LIKE=fedora
VERSION_ID=45
PRETTY_NAME="LinuxHint OS Desktop 45"
IMAGE_ID="linuxhint-os"
IMAGE_VERSION="45.20261129.7"
EOF

cat >"${FIX}/tips.txt" <<'EOF'
# comment line
The only tip for tests.
EOF

# A fake Homebrew installer: puts the fake brew where the real one would go.
cat >"${FIX}/brew-installer.sh" <<EOF
mkdir -p "\${LH_BREW_PREFIX}/bin"
ln -sf "${STUB}" "\${LH_BREW_PREFIX}/bin/brew"
echo "fake homebrew installer ran"
EOF

DF_HEADER='Filesystem     1024-blocks      Used Available Capacity Mounted on'
df_out() { printf '%s\n/dev/vda3 100000000 %s %s x%% /\n' "${DF_HEADER}" "$((100000000 - $1 * 1000000))" "$(($1 * 1000000))"; }

LAST_RUN="$(date -d '1 day ago' '+%a %Y-%m-%d %H:%M:%S UTC')"
OLD_RUN="$(date -d '30 days ago' '+%a %Y-%m-%d %H:%M:%S UTC')"

write_defaults() {
    : >"${STUB_DEFAULTS}"
    local d="${STUB_DEFAULTS}"
    printf '%s\t0\t%s\n' 'bootc status*' "${FIX}/booted-only.json" >>"${d}"
    rule_into "${d}" 'bootc upgrade*' 0 'Fetching ghcr.io/linuxhint/linuxhint-os:stable'
    rule_into "${d}" 'bootc rollback*' 0
    rule_into "${d}" 'flatpak search*' 0 'No matches found'
    rule_into "${d}" 'flatpak info*' 1
    rule_into "${d}" 'flatpak list*' 0 ''
    rule_into "${d}" 'flatpak remotes*' 0 'flathub'
    rule_into "${d}" 'brew search*' 0 ''
    rule_into "${d}" 'brew list*' 1
    rule_into "${d}" 'distrobox list*' 0 'ID           | NAME                 | STATUS             | IMAGE'
    rule_into "${d}" 'systemctl show bootc-fetch-apply-updates.timer -p LoadState*' 0 'loaded'
    rule_into "${d}" 'systemctl show bootc-fetch-apply-updates.timer -p ActiveState*' 0 'active'
    rule_into "${d}" 'systemctl show bootc-fetch-apply-updates.timer -p LastTriggerUSec*' 0 "${LAST_RUN}"
    rule_into "${d}" 'systemctl show bootc-fetch-apply-updates.service -p Result*' 0 'success'
    rule_into "${d}" 'systemctl show greenboot-healthcheck.service -p LoadState*' 0 'loaded'
    rule_into "${d}" 'systemctl show greenboot-healthcheck.service -p Result*' 0 'success'
    rule_into "${d}" 'systemctl show greenboot-healthcheck.service -p ExecMainStartTimestamp*' 0 "${LAST_RUN}"
    rule_into "${d}" 'systemctl is-active greenboot-healthcheck.service' 0 'active'
    rule_into "${d}" 'systemctl --user is-enabled podman.socket' 1 'disabled'
    rule_into "${d}" 'systemctl --user is-active*' 3
    rule_into "${d}" 'timedatectl*' 0 'yes'
    rule_into "${d}" 'curl -s -o /dev/null*' 0 '200'
    rule_into "${d}" 'df*' 0 "$(df_out 60)"
}

reset() {
    rm -rf "${BIN}" "${WORK:?}/home" "${WORK:?}/linuxbrew" "${WORK:?}/power"
    mkdir -p "${BIN}" "${WORK}/home" "${WORK}/power"
    local n
    for n in "${STUB_NAMES[@]}"; do
        ln -s "${STUB}" "${BIN}/${n}"
    done
    : >"${STUB_LOG}"
    : >"${STUB_RULES}"
    write_defaults
    INPUT=""
    EXTRA_ENV=()
}

# ---------------------------------------------------------------------------
# Running lh and checking results
# ---------------------------------------------------------------------------

OUT="" RC=0 INPUT="" EXTRA_ENV=()
run_lh() {
    local input_file="${WORK}/input"
    printf '%s' "${INPUT}" >"${input_file}"
    [[ -n "${INPUT}" ]] && printf '\n' >>"${input_file}"
    OUT="$(cd "${WORK}" && env -i \
        PATH="${BIN}:${SYS_PATH}" \
        HOME="${WORK}/home" \
        XDG_RUNTIME_DIR=/run/user/1000 \
        LANG=C.UTF-8 \
        STUB_LOG="${STUB_LOG}" STUB_RULES="${STUB_RULES}" STUB_DEFAULTS="${STUB_DEFAULTS}" \
        LH_OS_RELEASE="${FIX}/os-release" \
        LH_TIPS_FILE="${FIX}/tips.txt" \
        LH_CONFIG_DIR="${WORK}/home/.config/linuxhint" \
        LH_ENV_DIR="${WORK}/home/.config/environment.d" \
        LH_BREW_PREFIX="${WORK}/linuxbrew" \
        LH_POWER_SUPPLY_DIR="${WORK}/power" \
        LH_DISK_PATHS="/" \
        LH_ARCH=x86_64 \
        LH_EUID=1000 \
        "${EXTRA_ENV[@]}" \
        "${LH}" "$@" 2>&1 <"${input_file}")"
    RC=$?
}

PASSED=0 FAILED=0 CURRENT=""
FAILED_NAMES=()

t() {
    CURRENT="$1"
    reset
}

fail() {
    FAILED=$((FAILED + 1))
    FAILED_NAMES+=("${CURRENT}: $1")
    printf 'FAIL  %s: %s\n' "${CURRENT}" "$1"
    printf '      output was:\n'
    local line
    while IFS= read -r line; do
        printf '        | %s\n' "${line}"
    done <<<"${OUT}"
}

pass() {
    PASSED=$((PASSED + 1))
}

expect_rc() {
    if [[ "${RC}" == "$1" ]]; then pass; else fail "expected exit code $1, got ${RC}"; fi
}
expect_out() {
    if [[ "${OUT}" == *"$1"* ]]; then pass; else fail "expected output to contain: $1"; fi
}
expect_no_out() {
    if [[ "${OUT}" != *"$1"* ]]; then pass; else fail "expected output NOT to contain: $1"; fi
}
expect_called() {
    if grep -qxF -- "$1" "${STUB_LOG}"; then pass; else
        fail "expected call: $1 (calls were: $(tr '\n' ';' <"${STUB_LOG}"))"
    fi
}
expect_called_like() {
    if grep -qE -- "$1" "${STUB_LOG}"; then pass; else
        fail "expected a call matching: $1 (calls were: $(tr '\n' ';' <"${STUB_LOG}"))"
    fi
}
expect_not_called_like() {
    if ! grep -qE -- "$1" "${STUB_LOG}"; then pass; else
        fail "did not expect a call matching: $1 (calls were: $(tr '\n' ';' <"${STUB_LOG}"))"
    fi
}

# ---------------------------------------------------------------------------
# help, version, lab, unknown commands
# ---------------------------------------------------------------------------

t "no arguments shows help"
run_lh
expect_rc 0
expect_out "lh install <app>"
expect_out "lh restore"

t "help"
run_lh help
expect_rc 0
expect_out "lh doctor"

t "--help on a command"
run_lh status --help
expect_rc 0
expect_out "your LinuxHint OS helper"

t "version"
run_lh version
expect_rc 0
expect_out "lh 0.1.0"
expect_out "LinuxHint OS Desktop 45, version 45.20261129.7"

t "lab"
run_lh lab
expect_rc 0
expect_out "Linux Admin lab coming soon"
expect_out "https://linuxhint.com"

t "unknown command suggests the closest one"
run_lh stauts
expect_rc 2
expect_out "Did you mean: lh status?"

t "unknown command prefix"
run_lh inst
expect_rc 2
expect_out "Did you mean: lh install?"

t "unknown command with nothing close"
run_lh xyzzyplugh
expect_rc 2
expect_out "Run lh help"
expect_no_out "Did you mean"

t "unknown option"
run_lh status --frobnicate
expect_rc 2
expect_out "is not an option"

# ---------------------------------------------------------------------------
# status
# ---------------------------------------------------------------------------

t "status: only the current version"
run_lh status
expect_rc 0
expect_out "LinuxHint OS Desktop 45"
expect_out "Version:   45.20261129.7"
expect_out "ghcr.io/linuxhint/linuxhint-os:stable"
expect_out "Nothing waiting"
expect_out "None kept yet"

t "status: update waiting"
rule_file 'bootc status*' 0 "${FIX}/staged.json"
run_lh status
expect_rc 0
expect_out "Version 45.20261130.2 (30 Nov 2026) is downloaded"
expect_out "Restart your computer"
expect_out "45.20261128.3 (28 Nov 2026) is kept"

t "status: previous version available"
rule_file 'bootc status*' 0 "${FIX}/rollback.json"
run_lh status
expect_rc 0
expect_out "lh restore"
expect_out "Nothing waiting"

t "status: going back at next restart"
rule_file 'bootc status*' 0 "${FIX}/rollback-queued.json"
run_lh status
expect_rc 0
expect_out "will go back to the previous version at the next restart"

t "status: bootc fails without root"
rule_file 'bootc status*' 1 "${FIX}/bootc-error.txt"
run_lh status
expect_rc 0
expect_out "Version:   45.20261129.7"
expect_out "sudo lh status"
expect_no_out "requires root"

t "status: bootc fails as root"
rule_file 'bootc status*' 1 "${FIX}/bootc-error.txt"
EXTRA_ENV=(LH_EUID=0)
run_lh status
expect_rc 0
expect_out "Could not read the update details"

t "status: bootc returns nulls"
rule_file 'bootc status*' 0 "${FIX}/nulls.json"
run_lh status
expect_rc 0
expect_out "sudo lh status"

t "status: bootc returns garbage"
rule 'bootc status*' 0 'this is not json'
run_lh status
expect_rc 0
expect_out "sudo lh status"

t "status: bootc missing"
hide bootc
run_lh status
expect_rc 0
expect_out "Version:   45.20261129.7"

t "status --json with update waiting"
rule_file 'bootc status*' 0 "${FIX}/staged.json"
run_lh status --json
expect_rc 0
if python3 -c '
import json, sys
d = json.loads(sys.argv[1])
assert d["version"] == "45.20261129.7", d
assert d["update_downloaded"] is True, d
assert d["update_version"] == "45.20261130.2", d
assert d["previous_available"] is True, d
assert d["details_complete"] is True, d
' "${OUT}"; then pass; else fail "JSON output not as expected"; fi

t "status --json when details are missing"
rule_file 'bootc status*' 1 "${FIX}/bootc-error.txt"
run_lh status --json
expect_rc 0
if python3 -c '
import json, sys
d = json.loads(sys.argv[1])
assert d["details_complete"] is False, d
assert d["update_downloaded"] is None, d
assert d["name"] == "LinuxHint OS Desktop 45", d
' "${OUT}"; then pass; else fail "JSON output not as expected"; fi

# ---------------------------------------------------------------------------
# update
# ---------------------------------------------------------------------------

t "update: asks for admin rights with pkexec when there is no terminal"
rule_file 'bootc status*' 0 "${FIX}/staged.json"
run_lh update
expect_rc 0
expect_called_like "^pkexec .*/lh update$"
expect_called "bootc upgrade"
expect_out "Version 45.20261130.2 (30 Nov 2026) is ready"
expect_out "lh update --restart"
expect_not_called_like "^systemctl reboot"

t "update: uses sudo in a terminal"
EXTRA_ENV=(LH_ASSUME_TTY=1)
run_lh update
expect_rc 0
expect_called_like "^sudo -- .*/lh update$"
expect_not_called_like "^pkexec"

t "update: already root does not ask again"
EXTRA_ENV=(LH_EUID=0)
run_lh update
expect_rc 0
expect_not_called_like "^(sudo|pkexec)"
expect_called "bootc upgrade"

t "update: nothing new"
run_lh update
expect_rc 0
expect_out "You already have the newest version"

t "update --restart"
rule_file 'bootc status*' 0 "${FIX}/staged.json"
run_lh update --restart
expect_rc 0
expect_out "Restarting now"
expect_called "systemctl reboot"

t "update --restart with nothing new does not restart"
run_lh update --restart
expect_rc 0
expect_not_called_like "^systemctl reboot"

t "update: download fails"
rule 'bootc upgrade*' 1 'error: network unreachable'
run_lh update
expect_rc 1
expect_out "could not be downloaded"
expect_out "Check your internet connection"

t "update: no bootc"
hide bootc
run_lh update
expect_rc 1
expect_out "bootc is missing"

t "update: no way to get admin rights"
hide sudo
hide pkexec
run_lh update
expect_rc 1
expect_out "sudo lh update"

# ---------------------------------------------------------------------------
# rollback / restore
# ---------------------------------------------------------------------------

t "restore: confirmed"
rule_file 'bootc status*' 0 "${FIX}/rollback.json"
INPUT="y"
run_lh restore
expect_rc 0
expect_out "previous version, 45.20261128.3 (28 Nov 2026), the next time it restarts"
expect_called "bootc rollback"
expect_called "systemctl stop bootc-fetch-apply-updates.timer"
expect_out "Restart your computer"

t "restore: declined"
rule_file 'bootc status*' 0 "${FIX}/rollback.json"
INPUT="n"
run_lh rollback
expect_rc 0
expect_out "Nothing was changed"
expect_not_called_like "^bootc rollback"

t "restore: no answer means no"
rule_file 'bootc status*' 0 "${FIX}/rollback.json"
run_lh rollback
expect_rc 0
expect_not_called_like "^bootc rollback"

t "rollback --yes"
rule_file 'bootc status*' 0 "${FIX}/staged.json"
run_lh rollback --yes
expect_rc 0
expect_out "update that is waiting for a restart will not be used"
expect_called "bootc rollback"

t "rollback: nothing to go back to"
run_lh rollback --yes
expect_rc 0
expect_out "no previous version"
expect_not_called_like "^bootc rollback"

t "rollback: already queued"
rule_file 'bootc status*' 0 "${FIX}/rollback-queued.json"
run_lh rollback --yes
expect_rc 0
expect_out "already set to go back"
expect_not_called_like "^bootc rollback"

t "rollback: bootc fails"
rule_file 'bootc status*' 0 "${FIX}/rollback.json"
rule 'bootc rollback*' 1
run_lh rollback --yes
expect_rc 1
expect_out "Nothing was changed"

t "rollback: cannot read status"
rule_file 'bootc status*' 1 "${FIX}/bootc-error.txt"
run_lh rollback --yes
expect_rc 1
expect_out "Could not read which versions"

# ---------------------------------------------------------------------------
# search, install, remove
# ---------------------------------------------------------------------------

FIREFOX_RESULTS="$(printf '%s\t%s\t%s\t%s\n' \
    'Firefox' 'Fast, Private and Safe Web Browser' 'org.mozilla.firefox' 'flathub' \
    'Firefox Profile Manager' 'Manage Firefox profiles' 'io.github.example.ProfileManager' 'flathub' \
    'Other Firefox' 'From another remote' 'org.example.OtherFirefox' 'fedora')"
BROWSER_RESULTS="$(printf '%s\t%s\t%s\t%s\n' \
    'Firefox' 'Web Browser' 'org.mozilla.firefox' 'flathub' \
    'Chromium' 'Web Browser' 'org.chromium.Chromium' 'flathub,fedora')"

t "search: Flathub results"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"
run_lh search firefox
expect_rc 0
expect_out "1) Firefox  org.mozilla.firefox"
expect_out "Firefox Profile Manager"
expect_no_out "org.example.OtherFirefox"
expect_called "flatpak search --columns=name,description,application,remotes firefox"

t "search: Homebrew results too"
rule 'brew search*' 0 "$(printf 'htop\nhtop-osx')"
run_lh search htop
expect_rc 0
expect_out "Command-line tools from Homebrew"
expect_out "1) htop"

t "search: nothing found"
run_lh search nosuchthing
expect_rc 1
expect_out "Nothing called \"nosuchthing\" was found"

t "search: nothing given"
run_lh search
expect_rc 2
expect_out "For example: lh search firefox"

t "install --yes with one strong match"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"
run_lh install firefox --yes
expect_rc 0
expect_called "flatpak install -y flathub org.mozilla.firefox"
expect_out "Firefox is installed"

t "install: pick from the list"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"
INPUT="2"
run_lh install firefox
expect_rc 0
expect_called "flatpak install -y flathub io.github.example.ProfileManager"

t "install: cancel at the list"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"
run_lh install firefox
expect_rc 0
expect_out "Nothing was installed"
expect_not_called_like "^flatpak install"

t "install: wrong number cancels"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"
INPUT="9"
run_lh install firefox
expect_rc 0
expect_out "Nothing was installed"
expect_not_called_like "^flatpak install"

t "install --yes with no strong match does not guess"
rule 'flatpak search*' 0 "${BROWSER_RESULTS}"
run_lh install browser --yes
expect_rc 1
expect_out "could not tell which one you meant"
expect_not_called_like "^flatpak install"

t "install: app id given directly"
rule 'flatpak search*' 0 "${BROWSER_RESULTS}"
run_lh install org.chromium.Chromium --yes
expect_rc 0
expect_called "flatpak install -y flathub org.chromium.Chromium"

t "install: already installed"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"
rule 'flatpak info org.mozilla.firefox' 0
run_lh install firefox --yes
expect_rc 0
expect_out "already installed"
expect_not_called_like "^flatpak install"

t "install: flatpak install fails"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"
rule 'flatpak install*' 1
run_lh install firefox --yes
expect_rc 1
expect_out "could not be installed"
expect_out "Check your internet connection"

t "install: falls back to Homebrew"
rule 'brew search*' 0 "$(printf 'htop\nhtop-osx')"
run_lh install htop --yes
expect_rc 0
expect_called "brew install htop"

t "install: Homebrew pick from list"
rule 'brew search*' 0 "$(printf 'htop\nhtop-osx')"
INPUT="2"
run_lh install htop
expect_rc 0
expect_called "brew install htop-osx"

t "install: nothing on Flathub, no Homebrew"
hide brew
run_lh install htop
expect_rc 1
expect_out "No app called \"htop\" was found on Flathub"
expect_out "lh dev"

t "install: Homebrew found in its own folder when not on PATH"
hide brew
mkdir -p "${WORK}/linuxbrew/bin"
ln -s "${STUB}" "${WORK}/linuxbrew/bin/brew"
rule 'brew search*' 0 'htop'
run_lh install htop --yes
expect_rc 0
expect_called "brew install htop"

t "install: nothing anywhere"
run_lh install nosuchthing
expect_rc 1
expect_out "Nothing called \"nosuchthing\" was found on Flathub or in Homebrew"

t "install: bad name"
run_lh install 'rm;-rf'
expect_rc 2
expect_out "is not a name lh can look for"

t "remove --yes"
rule 'flatpak list*' 0 "$(printf 'Firefox\torg.mozilla.firefox\nKate\torg.kde.kate')"
run_lh remove firefox --yes
expect_rc 0
expect_called "flatpak uninstall -y org.mozilla.firefox"
expect_out "Firefox has been removed"

t "remove: confirm"
rule 'flatpak list*' 0 "$(printf 'Firefox\torg.mozilla.firefox')"
INPUT="y"
run_lh remove Firefox
expect_rc 0
expect_called "flatpak uninstall -y org.mozilla.firefox"

t "remove: several matches, pick one"
rule 'flatpak list*' 0 "$(printf 'KDE Connect\torg.kde.kdeconnect\nKDE Partition Manager\torg.kde.partitionmanager')"
INPUT="2"
run_lh remove kde --yes
expect_rc 1
expect_out "could not tell which one"
reset
rule 'flatpak list*' 0 "$(printf 'KDE Connect\torg.kde.kdeconnect\nKDE Partition Manager\torg.kde.partitionmanager')"
rule 'flatpak uninstall*' 0
INPUT=$'2\ny'
run_lh remove kde
expect_rc 0
expect_called "flatpak uninstall -y org.kde.partitionmanager"

t "remove: Homebrew tool"
rule 'brew list --formula --versions htop' 0 'htop 3.3.0'
run_lh remove htop --yes
expect_rc 0
expect_called "brew uninstall htop"

t "remove: not installed"
run_lh remove nosuchthing --yes
expect_rc 1
expect_out "No installed app called \"nosuchthing\""

# ---------------------------------------------------------------------------
# dev
# ---------------------------------------------------------------------------

t "dev --list on a fresh system"
hide brew
run_lh dev --list
expect_rc 0
expect_out "[ ] Set up Homebrew"
expect_out "[ ] Turn on the Podman socket"
expect_out "[ ] Install developer tools: kubectl helm kind k3d ansible terraform"
expect_not_called_like "^(curl|brew install|systemctl --user enable)"

t "dev: full setup, with a failing formula and the terraform tap"
hide brew
rule_file 'curl -fsSL *install.sh*' 0 "${FIX}/brew-installer.sh"
rule 'brew install terraform' 1 'Error: No available formula with the name "terraform"'
rule 'brew install kind' 1 'Error: download failed'
run_lh dev
expect_rc 1
expect_out "fake homebrew installer ran"
expect_out "[x] Homebrew is set up"
expect_called "systemctl --user enable --now podman.socket"
expect_out "export DOCKER_HOST=unix:///run/user/1000/podman/podman.sock"
expect_called "brew install kubectl"
expect_called "brew install hashicorp/tap/terraform"
expect_out "[x] terraform (from hashicorp/tap)"
expect_out "[!] kind could not be installed"
expect_out "Run lh dev again to retry"
# shellcheck disable=SC2016
if grep -qxF 'DOCKER_HOST=unix://${XDG_RUNTIME_DIR}/podman/podman.sock' \
    "${WORK}/home/.config/environment.d/50-linuxhint-docker.conf" 2>/dev/null; then
    pass
else
    fail "environment.d file not written"
fi

t "dev: everything already done"
mkdir -p "${WORK}/home/.config/environment.d"
# shellcheck disable=SC2016
printf '%s\n' 'DOCKER_HOST=unix://${XDG_RUNTIME_DIR}/podman/podman.sock' \
    >"${WORK}/home/.config/environment.d/50-linuxhint-docker.conf"
rule 'systemctl --user is-enabled podman.socket' 0 'enabled'
rule 'systemctl --user is-active*' 0
rule 'brew list*' 0 'x 1.0'
run_lh dev
expect_rc 0
expect_out "[x] Homebrew (command-line tools) is set up"
expect_out "[x] Podman socket is on"
expect_out "[x] Developer tools are installed"
expect_not_called_like "^(curl|brew install|systemctl --user enable)"

t "dev: refuses to run as root"
EXTRA_ENV=(LH_EUID=0)
run_lh dev
expect_rc 1
expect_out "without sudo"

t "dev: installer download fails"
hide brew
rule 'curl -fsSL*' 22
run_lh dev
expect_rc 1
expect_out "Could not download the Homebrew installer"
expect_out "Developer tools skipped"

# ---------------------------------------------------------------------------
# box
# ---------------------------------------------------------------------------

BOX_LIST="$(printf '%s\n%s\n' \
    'ID           | NAME                 | STATUS             | IMAGE' \
    'abc123def456 | ubuntu               | Up 2 minutes       | docker.io/library/ubuntu:26.04')"

t "box: no argument explains"
run_lh box
expect_rc 0
expect_out "A box is another Linux system"

t "box ubuntu: created then entered"
run_lh box ubuntu
expect_rc 0
expect_called "distrobox create --yes --name ubuntu --image docker.io/library/ubuntu:26.04"
expect_called "distrobox enter ubuntu"

t "box ubuntu: already exists"
rule 'distrobox list*' 0 "${BOX_LIST}"
run_lh box ubuntu
expect_rc 0
expect_not_called_like "^distrobox create"
expect_called "distrobox enter ubuntu"

t "box: other distros use the right images"
run_lh box debian
expect_called "distrobox create --yes --name debian --image docker.io/library/debian:stable"
run_lh box fedora
expect_called "distrobox create --yes --name fedora --image quay.io/fedora/fedora:latest"
run_lh box archlinux
expect_called "distrobox create --yes --name arch --image docker.io/library/archlinux:latest"

t "box arch on ARM computers"
EXTRA_ENV=(LH_ARCH=aarch64)
run_lh box arch
expect_rc 1
expect_out "only work on Intel and AMD"
expect_not_called_like "^distrobox create"

t "box: create fails"
rule 'distrobox create*' 1
run_lh box debian
expect_rc 1
expect_out "could not be created"
expect_not_called_like "^distrobox enter"

t "box: unknown system"
run_lh box windows
expect_rc 2
expect_out "Choose one of: ubuntu, debian, arch, fedora"

t "box: enter an existing box by its own name"
rule 'distrobox list*' 0 "$(printf '%s\n%s\n' 'ID | NAME | STATUS | IMAGE' 'x1 | mybox | Up | alpine')"
run_lh box mybox
expect_rc 0
expect_called "distrobox enter mybox"

t "box list"
run_lh box list
expect_rc 0
expect_called "distrobox list"

t "box remove"
rule 'distrobox list*' 0 "${BOX_LIST}"
run_lh box remove ubuntu --yes
expect_rc 0
expect_called "distrobox rm --force ubuntu"

t "box remove: declined"
rule 'distrobox list*' 0 "${BOX_LIST}"
INPUT="n"
run_lh box remove ubuntu
expect_rc 0
expect_not_called_like "^distrobox rm"

t "box remove: unknown box"
run_lh box remove nothere --yes
expect_rc 1
expect_out "There is no box called \"nothere\""

t "box: distrobox missing"
hide distrobox
run_lh box ubuntu
expect_rc 1
expect_out "Boxes need Distrobox"

# ---------------------------------------------------------------------------
# doctor
# ---------------------------------------------------------------------------

t "doctor: healthy system"
run_lh doctor
expect_rc 0
expect_out "PASS  Disk space: 60% free on the system drive"
expect_out "PASS  Internet: connected"
expect_out "PASS  Updates: last checked yesterday."
expect_out "PASS  Start-up check: passed"
expect_out "PASS  Background services: all running normally"
expect_out "PASS  App store: Flathub is set up"
expect_out "PASS  Update safety: only signed"
expect_out "PASS  Clock: set automatically"
expect_out "Everything looks good"
expect_no_out "WARN"
expect_no_out "FAIL"

t "doctor: low disk space warns"
rule 'df*' 0 "$(df_out 10)"
run_lh doctor
expect_rc 0
expect_out "WARN  Disk space: 10% free"
expect_out "Fix: Empty the Trash"

t "doctor: very low disk space fails"
rule 'df*' 0 "$(df_out 3)"
run_lh doctor
expect_rc 1
expect_out "FAIL  Disk space: only 3% free"

t "doctor: same drive is only reported once"
EXTRA_ENV=(LH_DISK_PATHS="/ /tmp")
run_lh doctor
expect_rc 0
if [[ "$(grep -c 'Disk space' <<<"${OUT}")" == 1 ]]; then pass; else fail "disk reported more than once"; fi

t "doctor: no internet"
rule 'curl -s -o /dev/null*' 28 '000'
run_lh doctor
expect_rc 0
expect_out "WARN  Internet: cannot reach"
expect_out "Fix: Check Wi-Fi"

t "doctor: update waiting and old update check"
rule_file 'bootc status*' 0 "${FIX}/staged.json"
rule 'systemctl show bootc-fetch-apply-updates.timer -p LastTriggerUSec*' 0 "${OLD_RUN}"
run_lh doctor
expect_rc 0
expect_out "WARN  Updates: last checked 30 days ago. An update is downloaded: restart to start using it."

t "doctor: update checks turned off"
rule 'systemctl show bootc-fetch-apply-updates.timer -p ActiveState*' 0 'inactive'
run_lh doctor
expect_out "WARN  Updates: automatic update checks are turned off"
expect_out "systemctl enable --now bootc-fetch-apply-updates.timer"

t "doctor: last update check failed"
rule 'systemctl show bootc-fetch-apply-updates.service -p Result*' 0 'exit-code'
run_lh doctor
expect_out "WARN  Updates: the last check (yesterday) did not succeed"

t "doctor: start-up check failed"
rule 'systemctl is-active greenboot-healthcheck.service' 3 'failed'
rule 'systemctl show greenboot-healthcheck.service -p Result*' 0 'exit-code'
run_lh doctor
expect_rc 1
expect_out "FAIL  Start-up check: failed"
expect_out "lh restore"

t "doctor: start-up check finished (inactive but successful)"
rule 'systemctl is-active greenboot-healthcheck.service' 3 'inactive'
run_lh doctor
expect_rc 0
expect_out "PASS  Start-up check: passed"

t "doctor: start-up check missing"
rule 'systemctl show greenboot-healthcheck.service -p LoadState*' 0 'not-found'
run_lh doctor
expect_out "WARN  Start-up check: not installed"

t "doctor: failed services"
rule 'systemctl --failed*' 0 'cups.service loaded failed failed CUPS Scheduler'
rule 'systemctl --user --failed*' 0 'app-foo.service loaded failed failed Foo'
run_lh doctor
expect_rc 0
expect_out "WARN  Background services: 2 stopped with an error (cups.service app-foo.service)"
expect_out "systemctl status cups.service"

t "doctor: Flathub missing"
rule 'flatpak remotes*' 0 'fedora'
run_lh doctor
expect_rc 1
expect_out "FAIL  App store: Flathub is not set up"
expect_out "flatpak remote-add --if-not-exists flathub"

t "doctor: signatures not enforced"
rule_file 'bootc status*' 0 "${FIX}/insecure.json"
run_lh doctor
expect_rc 1
expect_out "FAIL  Update safety: updates are not checked"
expect_out "linuxhint-enforce-signatures.service"

t "doctor: cannot read bootc status without root"
rule_file 'bootc status*' 1 "${FIX}/bootc-error.txt"
run_lh doctor
expect_rc 0
expect_out "WARN  Update safety: needs administrator rights"
expect_out "sudo lh doctor"

t "doctor: worn battery"
mkdir -p "${WORK}/power/BAT0"
echo 40000000 >"${WORK}/power/BAT0/energy_full"
echo 100000000 >"${WORK}/power/BAT0/energy_full_design"
run_lh doctor
expect_rc 0
expect_out "WARN  Battery BAT0: holds 40% of its original charge"

t "doctor: healthy battery (charge values)"
mkdir -p "${WORK}/power/BAT1"
echo 4500 >"${WORK}/power/BAT1/charge_full"
echo 5000 >"${WORK}/power/BAT1/charge_full_design"
run_lh doctor
expect_out "PASS  Battery BAT1: holds 90% of its original charge"

t "doctor: clock not synced"
rule 'timedatectl*' 0 'no'
run_lh doctor
expect_rc 0
expect_out "WARN  Clock: not set from the internet"
expect_out "timedatectl set-ntp true"

# ---------------------------------------------------------------------------
# tip
# ---------------------------------------------------------------------------

t "tip"
run_lh tip
expect_rc 0
expect_out "Tip: The only tip for tests."
expect_no_out "comment line"

t "tip --off and --on"
run_lh tip --off
expect_rc 0
expect_out "lh tip --on"
if [[ -e "${WORK}/home/.config/linuxhint/no-tips" ]]; then pass; else fail "marker file not created"; fi
run_lh tip --on
expect_rc 0
if [[ ! -e "${WORK}/home/.config/linuxhint/no-tips" ]]; then pass; else fail "marker file not removed"; fi

t "tip: missing tips file"
EXTRA_ENV=(LH_TIPS_FILE=/nonexistent)
run_lh tip
expect_rc 1
expect_out "lh update"

t "tips.txt: about 40 tips, short, plain"
count="$(grep -cv '^\(#\|$\)' "${LH_SRC}/tips.txt")"
if ((count >= 35 && count <= 50)); then pass; else fail "tips.txt has ${count} tips"; fi
if ! awk 'length > 160 && !/^#/' "${LH_SRC}/tips.txt" | grep -q .; then pass; else fail "a tip is longer than 160 characters"; fi
EXTRA_ENV=(LH_TIPS_FILE="${LH_SRC}/tips.txt")
run_lh tip
expect_out "Tip: "

# ---------------------------------------------------------------------------
# Writing style: no em dashes in anything a user reads
# ---------------------------------------------------------------------------

t "no em dashes"
EM_DASH=$'\xe2\x80\x94'
if ! grep -rlF "${EM_DASH}" "${LH_SRC}" >/dev/null; then pass; else
    fail "em dash found in: $(grep -rlF "${EM_DASH}" "${LH_SRC}")"
fi

# ---------------------------------------------------------------------------
# Shell snippet (profile.d) and completion
# ---------------------------------------------------------------------------

SNIPPET="${LH_SRC}/shell/linuxhint.sh"

# Run bash attached to a pseudo terminal, so it behaves like a new terminal
# window. Prints everything the terminal shows.
in_pty() {
    python3 - "$@" <<'EOF'
import os, pty, subprocess, sys
master, slave = pty.openpty()
p = subprocess.Popen(sys.argv[1:], stdin=slave, stdout=slave, stderr=slave, close_fds=True)
os.close(slave)
out = b""
while True:
    try:
        chunk = os.read(master, 4096)
    except OSError:
        break
    if not chunk:
        break
    out += chunk
p.wait()
sys.stdout.write(out.decode(errors="replace").replace("\r", ""))
sys.exit(p.returncode)
EOF
}

snippet_env() {
    SNIP=(env -i PATH="${BIN}:${SYS_PATH}" HOME="${WORK}/home" TERM=xterm NO_COLOR=1
        LH_TIPS_FILE="${FIX}/tips.txt" "$@")
}

t "snippet: tip in a new interactive terminal"
snippet_env; OUT="$(in_pty "${SNIP[@]}" bash --norc -i -c ". '${SNIPPET}'; true" 2>&1)"
expect_out "Tip: The only tip for tests."

t "snippet: only one tip per terminal"
snippet_env; OUT="$(in_pty "${SNIP[@]}" bash --norc -i -c ". '${SNIPPET}'; bash --norc -i -c \". '${SNIPPET}'\"" 2>&1)"
if [[ "$(grep -c 'Tip:' <<<"${OUT}")" == 1 ]]; then pass; else fail "tip shown more than once"; fi

t "snippet: no tip when turned off"
mkdir -p "${WORK}/home/.config/linuxhint"
: >"${WORK}/home/.config/linuxhint/no-tips"
snippet_env; OUT="$(in_pty "${SNIP[@]}" bash --norc -i -c ". '${SNIPPET}'; true" 2>&1)"
expect_no_out "Tip:"

t "snippet: silent in non-interactive shells"
snippet_env; OUT="$("${SNIP[@]}" bash --norc -c ". '${SNIPPET}'; echo done" 2>&1)"
if [[ "${OUT}" == "done" ]]; then pass; else fail "non-interactive shell printed something"; fi

t "snippet: silent when output is not a terminal"
snippet_env; OUT="$("${SNIP[@]}" bash --norc -i -c ". '${SNIPPET}'; echo done" 2>/dev/null </dev/null)"
if [[ "${OUT}" == "done" ]]; then pass; else fail "printed a tip with output going to a pipe"; fi

t "snippet: silent for an ssh command"
snippet_env SSH_ORIGINAL_COMMAND=ls; OUT="$(in_pty "${SNIP[@]}" bash --norc -i -c ". '${SNIPPET}'; true" 2>&1)"
expect_no_out "Tip:"

t "snippet: safe in plain sh"
if command -v sh >/dev/null; then
    OUT="$(env -i PATH="${SYS_PATH}" HOME="${WORK}/home" sh -c ". '${SNIPPET}'; echo ok" 2>&1)"
    if [[ "${OUT}" == "ok" ]]; then pass; else fail "sh printed: ${OUT}"; fi
else
    pass
fi

t "snippet: command not found suggests lh install"
ln -s "${LH}" "${BIN}/lh"
# A handler that was there before (as PackageKit would add) must lose.
snippet_env; OUT="$(in_pty "${SNIP[@]}" bash --norc -i -c "command_not_found_handle() { echo packagekit; return 127; }; . '${SNIPPET}'; frobtool; echo rc=\$?" 2>&1)"
expect_out 'The command "frobtool" was not found.'
expect_out "lh install frobtool"
expect_out "rc=127"
expect_no_out "packagekit"

t "snippet: command not found in a script keeps the usual message"
snippet_env; OUT="$("${SNIP[@]}" bash --norc -i -c ". '${SNIPPET}'; frobtool; echo rc=\$?" 2>&1 </dev/null)"
expect_out "frobtool: command not found"
expect_out "rc=127"

t "snippet: loads quickly"
snippet_env
start="$(date +%s%N)"
for _ in 1 2 3 4 5 6 7 8 9 10; do
    "${SNIP[@]}" bash --norc -i -c ". '${SNIPPET}'" >/dev/null 2>&1 </dev/null
done
base_start="$(date +%s%N)"
for _ in 1 2 3 4 5 6 7 8 9 10; do
    "${SNIP[@]}" bash --norc -i -c "true" >/dev/null 2>&1 </dev/null
done
end="$(date +%s%N)"
extra_ms=$(((base_start - start - (end - base_start)) / 10 / 1000000))
if ((extra_ms < 20)); then pass; else fail "snippet adds ${extra_ms} ms per terminal"; fi

t "completion"
# shellcheck disable=SC1091
source "${LH_SRC}/completions/lh.bash"
COMP_WORDS=(lh st)
COMP_CWORD=1
_lh
if [[ " ${COMPREPLY[*]} " == *" status "* ]]; then pass; else fail "completion for 'lh st': ${COMPREPLY[*]}"; fi
COMP_WORDS=(lh box "")
COMP_CWORD=2
_lh
if [[ " ${COMPREPLY[*]} " == *" ubuntu "* && " ${COMPREPLY[*]} " == *" remove "* ]]; then pass; else
    fail "completion for 'lh box': ${COMPREPLY[*]}"
fi
COMP_WORDS=(lh tip --o)
COMP_CWORD=2
_lh
if [[ " ${COMPREPLY[*]} " == *" --off "* ]]; then pass; else fail "completion for 'lh tip --o': ${COMPREPLY[*]}"; fi

# ---------------------------------------------------------------------------

echo
echo "${PASSED} checks passed, ${FAILED} failed."
if ((FAILED > 0)); then
    printf '  %s\n' "${FAILED_NAMES[@]}"
    exit 1
fi
