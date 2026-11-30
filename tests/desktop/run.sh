#!/usr/bin/env bash
# Checks for the Welcome pages, the Updates app and their helpers. Nothing
# here needs a screen, and nothing on the machine running it is changed.
#
#   tests/desktop/run.sh             run everything in a fresh Fedora container
#   tests/desktop/run.sh --online    also ask Flathub whether every app in the
#                                    profile lists exists for the stated computers
#   tests/desktop/run.sh --shots DIR also save a picture of every Welcome page
#
# Set LINUXHINT_TEST_CONTAINER to the name of a running Fedora container that
# has the repo mounted at /w to reuse it (much faster the second time).
#
# What runs: shellcheck, desktop-file-validate, the polkit DTD check,
# systemd-analyze verify, the profile list check, qmllint, the Welcome pages
# loaded for real with stand-ins for the parts that only exist inside
# Plasma's Welcome app, and unit tests of every helper script with fake
# flatpak, bootc, pkexec, notify-send, lh, kdialog and friends on PATH (the
# same approach as lh/tests/run.sh).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "${HERE}/../.." && pwd)"
IMAGE="quay.io/fedora/fedora:45"
PACKAGES=(ShellCheck desktop-file-utils polkit libxml2 python3 systemd util-linux-core curl
    qt6-qtdeclarative-devel kf6-kirigami kf6-qqc2-desktop-style google-noto-sans-fonts)

ONLINE=0
SHOTS=""
INSIDE=0
while (($# > 0)); do
    case "$1" in
        --online) ONLINE=1 ;;
        --shots)
            SHOTS="${2:-}"
            shift
            ;;
        --inside) INSIDE=1 ;;
        *)
            echo "Usage: ${0##*/} [--online] [--shots DIR]" >&2
            exit 2
            ;;
    esac
    shift
done

# ---------------------------------------------------------------------------
# Outside: start (or reuse) a container and run this script inside it.
# ---------------------------------------------------------------------------

if ((INSIDE == 0)); then
    command -v podman >/dev/null || {
        echo "podman is needed to run these tests." >&2
        exit 1
    }
    inner=(bash /w/tests/desktop/run.sh --inside)
    ((ONLINE == 1)) && inner+=(--online)
    mounts=(-v "${REPO}:/w:ro")
    if [[ -n "${SHOTS}" ]]; then
        mkdir -p "${SHOTS}"
        mounts+=(-v "$(cd "${SHOTS}" && pwd):/shots")
        inner+=(--shots /shots)
    fi
    install="dnf5 install -y -q --setopt=install_weak_deps=False ${PACKAGES[*]} >/tmp/dnf.log 2>&1 || { cat /tmp/dnf.log; exit 1; }"
    if [[ -n "${LINUXHINT_TEST_CONTAINER:-}" ]]; then
        if [[ -n "${SHOTS}" ]]; then
            echo "--shots needs a fresh container. Unset LINUXHINT_TEST_CONTAINER." >&2
            exit 2
        fi
        exec podman exec "${LINUXHINT_TEST_CONTAINER}" bash -c "${install}; ${inner[*]}"
    fi
    exec podman run --rm "${mounts[@]}" "${IMAGE}" bash -c "${install}; ${inner[*]}"
fi

# ---------------------------------------------------------------------------
# Inside
# ---------------------------------------------------------------------------

SYS="${REPO}/system_files"
LIBEXEC_SRC="${SYS}/usr/libexec/linuxhint"
PAGES="${SYS}/usr/share/plasma/plasma-welcome/extra-pages"
APPS_SRC="${SYS}/usr/share/linuxhint/apps"

export LC_ALL=C.UTF-8

if ((BASH_VERSINFO[0] < 5)); then
    echo "These tests need bash 5 or newer (this is ${BASH_VERSION})." >&2
    exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

PASS=0
FAIL=0
FAILED=()
CURRENT=""

section() { printf '\n== %s ==\n' "$1"; }
ok() {
    PASS=$((PASS + 1))
    printf '  ok    %s\n' "$1"
}
bad() {
    FAIL=$((FAIL + 1))
    FAILED+=("$1")
    printf '  FAIL  %s\n' "$1"
    if [[ -n "${2:-}" ]]; then
        printf '%s\n' "$2" | sed 's/^/          /' | head -n 30
    fi
}
# step NAME COMMAND...: passes when the command succeeds.
step() {
    local name="$1" out
    shift
    if out="$("$@" 2>&1)"; then
        ok "${name}"
    else
        bad "${name}" "${out}"
    fi
}

mapfile -t SCRIPTS < <(find "${LIBEXEC_SRC}" -maxdepth 1 -type f \( -name 'welcome-*' -o -name 'updates-*' -o -name 'apps-*' \) | sort)
mapfile -t QML < <(find "${PAGES}" -name '*.qml' | sort)
OURS=("${SCRIPTS[@]}" "${QML[@]}"
    "${REPO}/build_files/70-welcome.sh"
    "${REPO}/docs/WELCOME.md"
    "${SYS}/usr/share/plasma/plasma-welcome/intro-customization.desktop"
    "${SYS}"/usr/share/applications/org.linuxhint.*.desktop
    "${SYS}"/etc/xdg/autostart/org.linuxhint.*.desktop
    "${SYS}"/usr/lib/systemd/user/linuxhint-*
    "${SYS}"/usr/share/polkit-1/actions/org.linuxhint.*.policy
    "${SYS}"/usr/share/linuxhint/welcome/*
    "${APPS_SRC}"/*.list
    "${HERE}/run.sh" "${HERE}/PageHarness.qml")

# ---------------------------------------------------------------------------
section "Shell scripts"
# ---------------------------------------------------------------------------

step "shellcheck passes on every script" \
    shellcheck "${SCRIPTS[@]}" "${REPO}/build_files/70-welcome.sh" "${HERE}/run.sh"

not_executable=""
for script in "${SCRIPTS[@]}"; do
    [[ -x "${script}" ]] || not_executable+="${script##*/} "
done
if [[ -z "${not_executable}" ]]; then
    ok "every helper script is executable"
else
    bad "every helper script is executable" "${not_executable}"
fi

# ---------------------------------------------------------------------------
section "Desktop files"
# ---------------------------------------------------------------------------

validate_desktop() {
    local out
    out="$(desktop-file-validate "$1" 2>&1)" || {
        echo "${out}"
        return 1
    }
    [[ -z "${out}" ]] || {
        echo "${out}"
        return 1
    }
}
for file in "${SYS}"/usr/share/applications/org.linuxhint.*.desktop "${SYS}"/etc/xdg/autostart/org.linuxhint.*.desktop; do
    # Hints count too: they point at things that look wrong in the menu.
    step "desktop-file-validate ${file#"${SYS}"}" validate_desktop "${file}"
    program="$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "${file}")"
    if [[ -x "${SYS}${program}" ]]; then
        ok "${file##*/} starts a program that exists (${program})"
    else
        bad "${file##*/} starts a program that exists (${program})"
    fi
done

intro="${SYS}/usr/share/plasma/plasma-welcome/intro-customization.desktop"
if grep -q '^Type=Application$' "${intro}" && grep -q '^Name=.\{40,\}' "${intro}" &&
    grep -q '^Icon=linuxhint-logo$' "${intro}" && grep -q '^Comment=.' "${intro}" &&
    grep -q '^URL=https://linuxhint.com$' "${intro}"; then
    ok "intro-customization.desktop has Type, Name, Icon, Comment and URL"
else
    bad "intro-customization.desktop has Type, Name, Icon, Comment and URL"
fi
sentences="$(sed -n 's/^Name=//p' "${intro}" | grep -o '[.!?]\( \|$\)' | wc -l)"
if ((sentences == 2)); then
    ok "the welcome text is two sentences"
else
    bad "the welcome text is two sentences" "found ${sentences}"
fi

settings="${SYS}/usr/share/linuxhint/welcome/settings-updates.desktop"
if grep -q '^X-KDE-ServiceTypes=SystemSettingsExternalApp$' "${settings}" &&
    grep -q '^X-KDE-System-Settings-Parent-Category=.' "${settings}" &&
    grep -q '^X-KDE-Keywords=.*update' "${settings}" &&
    [[ -x "${SYS}$(sed -n 's/^Exec=//p' "${settings}")" ]]; then
    ok "the Settings entry for Updates has its keys and starts a program that exists"
else
    bad "the Settings entry for Updates has its keys and starts a program that exists"
fi

# ---------------------------------------------------------------------------
section "polkit"
# ---------------------------------------------------------------------------

for policy in "${SYS}"/usr/share/polkit-1/actions/org.linuxhint.*.policy; do
    step "${policy##*/} is valid against polkit's DTD" \
        xmllint --noout --nonet --dtdvalid /usr/share/polkit-1/policyconfig-1.dtd "${policy}"
done

step "every polkit action is well formed and points at one of our helpers" python3 - "${SYS}" <<'PY'
import os, sys
import xml.etree.ElementTree as ET

root = sys.argv[1]
folder = os.path.join(root, "usr/share/polkit-1/actions")
problems, seen, paths = [], set(), {}
allowed = {"no", "yes", "auth_self", "auth_admin", "auth_self_keep", "auth_admin_keep"}
for name in sorted(os.listdir(folder)):
    if not name.startswith("org.linuxhint."):
        continue
    for action in ET.parse(os.path.join(folder, name)).getroot().findall("action"):
        ident = action.get("id")
        if not ident.startswith(name[: -len(".policy")] + "."):
            problems.append(f"{ident}: must start with the file name")
        if ident in seen:
            problems.append(f"{ident}: defined twice")
        seen.add(ident)
        for tag in ("description", "message"):
            text = (action.findtext(tag) or "").strip()
            if not text:
                problems.append(f"{ident}: no {tag}")
        defaults = action.find("defaults")
        values = {t: defaults.findtext(t) for t in ("allow_any", "allow_inactive", "allow_active")}
        for tag, value in values.items():
            if value not in allowed:
                problems.append(f"{ident}: {tag} is {value!r}")
        notes = {a.get("key"): (a.text or "").strip() for a in action.findall("annotate")}
        path = notes.get("org.freedesktop.policykit.exec.path", "")
        if not path.startswith("/usr/libexec/linuxhint/"):
            problems.append(f"{ident}: exec.path is {path!r}")
        elif not os.access(root + path, os.X_OK):
            problems.append(f"{ident}: {path} does not exist or is not executable")
        if path in paths:
            problems.append(f"{ident}: shares {path} with {paths[path]}")
        paths[path] = ident
        # Nothing may be allowed without a password for people who are not
        # sitting at the computer.
        if values["allow_any"] != "auth_admin" or values["allow_inactive"] != "auth_admin":
            problems.append(f"{ident}: remote and inactive sessions must need auth_admin")
        # Only the read-only status action may skip the password.
        if values["allow_active"] == "yes" and not ident.endswith(".status"):
            problems.append(f"{ident}: only the status action may be allowed without a password")
        if not values["allow_active"].startswith("auth_admin") and not ident.endswith(".status"):
            problems.append(f"{ident}: must need an administrator")
expected = {"org.linuxhint.updates.status", "org.linuxhint.updates.download",
            "org.linuxhint.updates.restore", "org.linuxhint.apps.install"}
if seen != expected:
    problems.append(f"actions are {sorted(seen)}, expected {sorted(expected)}")
if problems:
    print("\n".join(problems))
    sys.exit(1)
PY

# ---------------------------------------------------------------------------
section "systemd user units"
# ---------------------------------------------------------------------------

# systemd-analyze wants the program of a service to exist, so check copies
# of the units that point at the script in the repo. It prints a line for
# anything it does not like, even when it exits with 0.
UNITS="${WORK}/units"
mkdir -p "${UNITS}" "${WORK}/unit-run"
chmod 700 "${WORK}/unit-run"
cp "${SYS}"/usr/lib/systemd/user/linuxhint-update-notify.* "${UNITS}/"
sed -i "s|^ExecStart=/usr/libexec/linuxhint/|ExecStart=${LIBEXEC_SRC}/|" "${UNITS}/linuxhint-update-notify.service"
verify_units() {
    local out rc=0
    out="$(XDG_RUNTIME_DIR="${WORK}/unit-run" systemd-analyze verify --user \
        "${UNITS}/linuxhint-update-notify.timer" "${UNITS}/linuxhint-update-notify.service" 2>&1)" || rc=$?
    # Units that only exist on a full system are not our problem.
    out="$(grep -i 'linuxhint-update-notify' <<<"${out}" || true)"
    if [[ -n "${out}" ]]; then
        echo "${out}"
        return 1
    fi
    if ((rc != 0)); then
        echo "systemd-analyze verify failed with exit code ${rc}"
        return 1
    fi
}
step "systemd-analyze verify accepts the timer and the service" verify_units
if grep -q '^ExecStart=/usr/libexec/linuxhint/updates-notify$' "${SYS}/usr/lib/systemd/user/linuxhint-update-notify.service" &&
    [[ -x "${LIBEXEC_SRC}/updates-notify" ]]; then
    ok "the service starts updates-notify"
else
    bad "the service starts updates-notify"
fi
if grep -q '^WantedBy=graphical-session.target$' "${SYS}/usr/lib/systemd/user/linuxhint-update-notify.timer" &&
    grep -q '^OnUnitInactiveSec=30min$' "${SYS}/usr/lib/systemd/user/linuxhint-update-notify.timer" &&
    grep -q '^OnActiveSec=2min$' "${SYS}/usr/lib/systemd/user/linuxhint-update-notify.timer"; then
    ok "the timer runs 2 minutes after login and every 30 minutes"
else
    bad "the timer runs 2 minutes after login and every 30 minutes"
fi

# ---------------------------------------------------------------------------
section "Profile lists"
# ---------------------------------------------------------------------------

step "every list file is well formed" env LINUXHINT_APPS_DIR="${APPS_SRC}" "${LIBEXEC_SRC}/apps-install-profile" --check
for profile in everyday office developer gaming windows-apps; do
    if [[ -r "${APPS_SRC}/${profile}.list" ]]; then
        ok "${profile}.list exists"
    else
        bad "${profile}.list exists"
    fi
done

if ((ONLINE == 1)); then
    step "every app exists on Flathub for the stated computers" python3 - "${APPS_SRC}" <<'PY'
import json, os, sys, urllib.request

folder = sys.argv[1]
problems = []
for name in sorted(os.listdir(folder)):
    if not name.endswith(".list"):
        continue
    for line in open(os.path.join(folder, name), encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        ident = parts[0]
        wanted = parts[2].split() if len(parts) > 2 and parts[2] else ["x86_64", "aarch64"]
        try:
            with urllib.request.urlopen(f"https://flathub.org/api/v2/summary/{ident}", timeout=30) as reply:
                arches = json.load(reply).get("arches") or []
        except Exception as error:
            problems.append(f"{name}: {ident}: {error}")
            continue
        missing = [a for a in wanted if a not in arches]
        print(f"{name}: {ident}: Flathub has {', '.join(arches)}")
        if missing:
            problems.append(f"{name}: {ident}: not on Flathub for {', '.join(missing)} (has {', '.join(arches) or 'nothing'})")
        if len(parts) < 3 or not parts[2]:
            continue
        # A restriction that is no longer needed hides an app for no reason.
        extra = [a for a in ("x86_64", "aarch64") if a in arches and a not in wanted]
        if extra and name != "office.list":
            print(f"note: {name}: {ident} is now also on Flathub for {', '.join(extra)}")
if problems:
    print("\n".join(problems))
    sys.exit(1)
PY
else
    printf '  skip  Flathub check (run with --online)\n'
fi

# ---------------------------------------------------------------------------
section "Wording rules"
# ---------------------------------------------------------------------------

for file in "${OURS[@]}"; do
    [[ -r "${file}" ]] || bad "expected file is missing: ${file}"
done
# Written as bytes so that this file does not contain the character itself.
em_dash="$(printf '\xe2\x80\x94')"
if out="$(grep -n -- "${em_dash}" "${OURS[@]}")"; then
    bad "no em dashes" "${out}"
else
    ok "no em dashes"
fi
# Words a first-time user should never have to read in a page or a message.
jargon='bootc|ostree|rollback|flatpak|Flathub|polkit|pkexec|sudo|kernel|repository|daemon|deployment|staged|Plasma|KDE|Discover|Dolphin|Kinoite|Fedora'
user_text="$(
    grep -h -o '"[^"]*"' "${QML[@]}" | grep -v -E '^"(/usr|org\.|[a-z0-9_.-]+")' || true
    sed -n 's/^\(Name\|Comment\|GenericName\)=//p' "${intro}" "${SYS}"/usr/share/applications/org.linuxhint.*.desktop
    sed -n 's/.*<\(description\|message\)>\(.*\)<\/\(description\|message\)>.*/\2/p' "${SYS}"/usr/share/polkit-1/actions/org.linuxhint.*.policy
)"
if out="$(grep -n -i -w -E "${jargon}" <<<"${user_text}")"; then
    bad "no jargon in the pages, menu entries and password prompts" "${out}"
else
    ok "no jargon in the pages, menu entries and password prompts"
fi

# ---------------------------------------------------------------------------
section "QML"
# ---------------------------------------------------------------------------

step "qmllint passes on the Welcome pages and the test files" \
    qmllint-qt6 -I "${HERE}/qml-stubs" "${QML[@]}" "${HERE}/PageHarness.qml" "${HERE}"/qml-stubs/org/kde/plasma/welcome/*.qml

# The build refuses files it does not know in the pages folder, so its
# list has to match what is really there.
listed="$(sed -n 's/^our_pages=(\(.*\))$/\1/p' "${REPO}/build_files/70-welcome.sh")"
actual="$(for page in "${QML[@]}"; do printf '%s ' "${page##*/}"; done)"
if [[ "${listed}" == "${actual% }" ]]; then
    ok "70-welcome.sh lists exactly the pages that exist"
else
    bad "70-welcome.sh lists exactly the pages that exist" "script: ${listed}"$'\n'"folder: ${actual}"
fi

page_count="${#QML[@]}"
if ((page_count >= 3 && page_count <= 4)); then
    ok "there are ${page_count} extra pages"
else
    bad "there are three or four extra pages" "found ${page_count}"
fi

harness_log="${WORK}/harness.log"
harness_args=("${PAGES}")
[[ -n "${SHOTS}" ]] && harness_args+=("${SHOTS}")
mkdir -p "${WORK}/qt-home" "${WORK}/qt-run"
chmod 700 "${WORK}/qt-run"
env HOME="${WORK}/qt-home" XDG_RUNTIME_DIR="${WORK}/qt-run" LANG=C.UTF-8 \
    QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QUICK_CONTROLS_STYLE=org.kde.desktop \
    QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES='qml.debug=true;js.debug=true' \
    timeout 180 qml-qt6 --apptype widget -I "${HERE}/qml-stubs" "${HERE}/PageHarness.qml" -- "${harness_args[@]}" \
    >"${harness_log}" 2>&1
harness_rc=$?
while IFS= read -r line; do
    case "${line}" in
        "qml:   ok    "*) ok "page: ${line#qml:   ok    }" ;;
        "qml:   FAIL  "*) bad "page: ${line#qml:   FAIL  }" ;;
    esac
done <"${harness_log}"
if ((harness_rc == 0)) && grep -q 'All page checks passed' "${harness_log}"; then
    ok "the Welcome pages load and behave (window of 36 x 32 grid units, as in Plasma's Welcome app)"
else
    bad "the Welcome pages load and behave" "$(tail -n 20 "${harness_log}")"
fi
# Warnings from our own pages are mistakes waiting to happen.
if out="$(grep -E 'extra-pages/.*\.qml' "${harness_log}")"; then
    bad "the pages load without QML warnings" "${out}"
else
    ok "the pages load without QML warnings"
fi

# ---------------------------------------------------------------------------
# Unit tests of the helper scripts
# ---------------------------------------------------------------------------

BIN="${WORK}/bin"
STUB="${WORK}/stub"
STUB_LOG="${WORK}/calls.log"
STUB_RULES="${WORK}/rules"
STUB_DEFAULTS="${WORK}/defaults"
LIBEXEC="${WORK}/libexec"
APPS="${WORK}/apps"
FIX="${WORK}/fixtures"
SYS_PATH="${PATH}"
mkdir -p "${FIX}" "${LIBEXEC}"
cp "${SCRIPTS[@]}" "${LIBEXEC}/"

# One fake program stands in for everything the helpers call. It logs the
# call and answers from the rules: the first rule whose pattern matches
# wins, and a rule marked "once" is used up.
cat >"${STUB}" <<'EOF'
#!/usr/bin/env bash
name="${0##*/}"
call="${name} $*"
printf '%s\n' "${call}" >>"${STUB_LOG}"
case "${name}" in
    pkexec)
        # Like the real thing: run the helper, here without becoming root.
        if [[ -z "${STUB_PKEXEC_RC:-}" ]]; then
            exec "$@"
        fi
        exit "${STUB_PKEXEC_RC}"
        ;;
esac
for rules in "${STUB_RULES}" "${STUB_DEFAULTS}"; do
    [[ -f "${rules}" ]] || continue
    number=0
    while IFS=$'\x1f' read -r pattern rc out once; do
        number=$((number + 1))
        # shellcheck disable=SC2053
        [[ "${call}" == ${pattern} ]] || continue
        if [[ "${once:-}" == "once" ]]; then
            sed -i "${number}d" "${rules}"
        fi
        [[ -n "${out:-}" ]] && cat "${out}"
        exit "${rc}"
    done <"${rules}"
done
exit 0
EOF
chmod +x "${STUB}"

STUB_NAMES=(flatpak bootc pkexec notify-send lh kdialog busctl systemd-run setsid curl systemctl
    plasma-apply-lookandfeel kreadconfig6 konsole nmcli plasma-welcome id sleep)

# The rest of the system's programs, minus the ones above, so that a test
# can make a program "missing" and a helper never reaches the real one.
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
rule_into() {
    local file="$1" pattern="$2" rc="$3" out="" once="${5:-}"
    if [[ -n "${4:-}" ]]; then
        RULE_N=$((RULE_N + 1))
        out="${WORK}/out.${RULE_N}"
        printf '%s\n' "$4" >"${out}"
    fi
    printf '%s\x1f%s\x1f%s\x1f%s\n' "${pattern}" "${rc}" "${out}" "${once}" >>"${file}"
}
# rule PATTERN RC [OUTPUT]      answer every matching call
# once PATTERN RC [OUTPUT]      answer the next matching call only
rule() { rule_into "${STUB_RULES}" "$1" "$2" "${3:-}"; }
once() { rule_into "${STUB_RULES}" "$1" "$2" "${3:-}" once; }
hide() { rm -f "${BIN}/$1"; }

BOOTED='{"image":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry"},"version":"45.20261129.7","timestamp":"2026-11-29T02:09:08Z","imageDigest":"sha256:18208c"},"cachedUpdate":null,"incompatible":false,"pinned":false,"store":"ostreeContainer","ostree":{"stateroot":"default","checksum":"6cd0","deploySerial":0}}'
STAGED='{"image":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry"},"version":"45.20261130.2","timestamp":"2026-11-30T02:10:00Z","imageDigest":"sha256:99aa"},"cachedUpdate":null,"incompatible":false,"pinned":false,"store":"ostreeContainer","ostree":{"stateroot":"default","checksum":"77ee","deploySerial":0}}'
STAGED2="${STAGED//sha256:99aa/sha256:bb11}"
ROLLBACK='{"image":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry"},"version":"45.20261128.3","timestamp":"2026-11-28T02:23:01Z","imageDigest":"sha256:6263"}}'

host_json() {
    # host_json STAGED ROLLBACK [BOOTORDER]
    printf '{"apiVersion":"org.containers.bootc/v1","kind":"BootcHost","metadata":{"name":"host"},"spec":{"image":{"image":"ghcr.io/linuxhint/linuxhint-os:stable","transport":"registry","signature":"containerPolicy"},"bootOrder":"%s"},"status":{"staged":%s,"booted":%s,"rollback":%s}}\n' \
        "${3:-default}" "$1" "${BOOTED}" "$2"
}
host_json null null >"${FIX}/plain.json"
host_json "${STAGED}" "${ROLLBACK}" >"${FIX}/staged.json"
host_json "${STAGED2}" "${ROLLBACK}" >"${FIX}/staged2.json"
host_json null "${ROLLBACK}" >"${FIX}/previous.json"
host_json null "${ROLLBACK}" rollback >"${FIX}/restore-queued.json"

cat >"${FIX}/os-release" <<'EOF'
NAME="LinuxHint OS"
ID=linuxhint
PRETTY_NAME="LinuxHint OS Desktop 45"
IMAGE_VERSION="45.20261129.7"
EOF

# bootc_says FIXTURE: what "bootc status" answers from now on.
bootc_says() { printf '%s\x1f0\x1f%s\x1f\n' 'bootc status --format=json' "${FIX}/$1.json" >>"${STUB_RULES}"; }

write_defaults() {
    : >"${STUB_DEFAULTS}"
    local d="${STUB_DEFAULTS}"
    printf '%s\x1f0\x1f%s\x1f\n' 'bootc status --format=json' "${FIX}/plain.json" >>"${d}"
    rule_into "${d}" 'id -nG' 0 'linuxhint wheel'
    rule_into "${d}" 'flatpak remotes*' 0 'flathub'
    rule_into "${d}" 'flatpak info*' 1
    rule_into "${d}" 'kdialog *--progressbar*' 0 'org.kde.kdialog-4242 /ProgressDialog'
    rule_into "${d}" 'kdialog *--yesnocancel*' 2
    rule_into "${d}" 'kdialog *--menu*' 1
    rule_into "${d}" 'systemctl show bootc-fetch-apply-updates.service -p ActiveState --value' 0 'inactive'
    rule_into "${d}" 'systemctl show bootc-fetch-apply-updates.service -p Result --value' 0 'success'
    rule_into "${d}" 'systemctl show bootc-fetch-apply-updates.timer -p LastTriggerUSec --value' 0 'Sun 2026-11-29 09:00:00 UTC'
    rule_into "${d}" 'plasma-apply-lookandfeel --list' 0 $'org.kde.breeze.desktop\norg.linuxhint.desktop\norg.linuxhint.dark.desktop\norg.linuxhint.mac.desktop\norg.linuxhint.macdark.desktop'
    rule_into "${d}" 'nmcli networking connectivity' 0 'full'
}

# t NAME: start a test with a clean slate.
t() {
    CURRENT="$1"
    rm -rf "${BIN:?}" "${WORK:?}/home" "${WORK:?}/run" "${APPS:?}"
    mkdir -p "${BIN}" "${WORK}/home" "${WORK}/run" "${APPS}"
    cp "${APPS_SRC}"/*.list "${APPS}/"
    local name
    for name in "${STUB_NAMES[@]}"; do
        ln -s "${STUB}" "${BIN}/${name}"
    done
    : >"${STUB_LOG}"
    : >"${STUB_RULES}"
    write_defaults
    EXTRA_ENV=()
    OUT=""
    ERR=""
    RC=0
}

# run HELPER ARGS...: run one of the helper scripts in the test world.
run() {
    local helper="$1"
    shift
    OUT="$(env -i PATH="${BIN}:${SYS_PATH}" HOME="${WORK}/home" XDG_RUNTIME_DIR="${WORK}/run" \
        STUB_LOG="${STUB_LOG}" STUB_RULES="${STUB_RULES}" STUB_DEFAULTS="${STUB_DEFAULTS}" \
        LINUXHINT_LIBEXEC="${LIBEXEC}" LINUXHINT_APPS_DIR="${APPS}" LINUXHINT_ARCH=x86_64 \
        LINUXHINT_OS_RELEASE="${FIX}/os-release" LINUXHINT_POLL_SECONDS=0 LINUXHINT_NOTIFY_WAIT=5 \
        LINUXHINT_DESKTOP_DIRS="${WORK}/home/applications" \
        LINUXHINT_WELCOME_PAGES_DIR="${PAGES}" \
        "${EXTRA_ENV[@]}" "${LIBEXEC}/${helper}" "$@" 2>"${WORK}/stderr")"
    RC=$?
    ERR="$(cat "${WORK}/stderr")"
}

expect_rc() {
    if [[ "${RC}" == "$1" ]]; then
        ok "${CURRENT}: exit code $1"
    else
        bad "${CURRENT}: exit code $1" "got ${RC}"$'\n'"${OUT}"$'\n'"${ERR}"
    fi
}
expect_out() {
    if [[ "${OUT}" == *"$1"* ]]; then
        ok "${CURRENT}: prints \"${1:0:60}\""
    else
        bad "${CURRENT}: prints \"$1\"" "${OUT}"$'\n'"${ERR}"
    fi
}
expect_no_out() {
    if [[ "${OUT}" != *"$1"* ]]; then
        ok "${CURRENT}: does not print \"${1:0:60}\""
    else
        bad "${CURRENT}: does not print \"$1\"" "${OUT}"
    fi
}
expect_called() {
    if grep -qF -- "$1" "${STUB_LOG}"; then
        ok "${CURRENT}: runs \"${1:0:70}\""
    else
        bad "${CURRENT}: runs \"$1\"" "$(cat "${STUB_LOG}")"
    fi
}
expect_not_called() {
    if ! grep -qF -- "$1" "${STUB_LOG}"; then
        ok "${CURRENT}: does not run \"${1:0:70}\""
    else
        bad "${CURRENT}: does not run \"$1\"" "$(grep -F -- "$1" "${STUB_LOG}")"
    fi
}
expect_count() {
    local count
    count="$(grep -cF -- "$2" "${STUB_LOG}" || true)"
    if [[ "${count}" == "$1" ]]; then
        ok "${CURRENT}: runs \"${2:0:60}\" $1 time(s)"
    else
        bad "${CURRENT}: runs \"$2\" $1 time(s)" "ran ${count} time(s)"$'\n'"$(cat "${STUB_LOG}")"
    fi
}
expect_file() {
    if [[ -r "$1" && "$(cat "$1")" == *"$2"* ]]; then
        ok "${CURRENT}: ${1##*/} contains \"$2\""
    else
        bad "${CURRENT}: ${1##*/} contains \"$2\"" "$(cat "$1" 2>&1)"
    fi
}

# ---------------------------------------------------------------------------
section "apps-install-profile"
# ---------------------------------------------------------------------------

t "list everyday"
run apps-install-profile --list everyday
expect_rc 0
expect_out $'org.videolan.VLC\tVLC media player'
expect_out $'org.kde.kolourpaint\tKolourPaint'

t "list office on x86_64"
run apps-install-profile --list office
expect_out 'org.mozilla.Thunderbird'
expect_out 'us.zoom.Zoom'
expect_no_out 'org.gnome.Evolution'

t "list office on aarch64"
EXTRA_ENV=(LINUXHINT_ARCH=aarch64)
run apps-install-profile --list office
expect_out 'org.gnome.Evolution'
expect_out 'org.jitsi.jitsi-meet'
expect_no_out 'us.zoom.Zoom'

t "list gaming on aarch64 is empty"
EXTRA_ENV=(LINUXHINT_ARCH=aarch64)
run apps-install-profile --list gaming
expect_rc 0
if [[ -z "${OUT}" ]]; then ok "${CURRENT}: prints nothing"; else bad "${CURRENT}: prints nothing" "${OUT}"; fi

t "unknown profile"
run apps-install-profile --start nonsense
expect_rc 2
expect_not_called 'systemd-run'

t "profile names cannot escape the folder"
run apps-install-profile --list ../../etc/passwd
expect_rc 2

t "no profile given"
run apps-install-profile --start
expect_rc 2

t "check catches a broken list"
printf 'not an app id | Broken\n' >"${APPS}/broken.list"
run apps-install-profile --check
expect_rc 2

t "check catches an unknown computer type"
printf 'org.example.App | Example | arm\n' >"${APPS}/broken.list"
run apps-install-profile --check
expect_rc 2

t "check catches an app listed twice"
printf 'org.example.App | Example\norg.example.App | Example again\n' >"${APPS}/twice.list"
run apps-install-profile --check
expect_rc 2

t "start runs in the background"
run apps-install-profile --start everyday office
expect_rc 0
expect_called "systemd-run --user --collect --quiet -- ${LIBEXEC}/apps-install-profile everyday office"
expect_not_called 'flatpak install'

t "start falls back to setsid"
rule 'systemd-run *' 1
run apps-install-profile --start everyday
expect_rc 0
expect_called "setsid -f ${LIBEXEC}/apps-install-profile everyday"

t "start when an install is already running"
flock "${WORK}/run/linuxhint-apps-install.lock" sleep 3 &
holder=$!
/usr/bin/sleep 0.3
run apps-install-profile --start everyday
expect_rc 3
expect_not_called 'systemd-run'
kill "${holder}" 2>/dev/null
wait "${holder}" 2>/dev/null

t "administrator installs everyday"
run apps-install-profile everyday
expect_rc 0
expect_called 'flatpak install --system --noninteractive -y flathub org.videolan.VLC'
expect_called 'flatpak install --system --noninteractive -y flathub org.kde.kolourpaint'
expect_not_called 'pkexec'
expect_called 'kdialog --title Setting up your apps'
expect_called 'busctl --user call org.kde.kdialog-4242 /ProgressDialog org.kde.kdialog.ProgressDialog showCancelButton b false'
expect_called 'busctl --user call org.kde.kdialog-4242 /ProgressDialog org.kde.kdialog.ProgressDialog setLabelText s Installing VLC media player (1 of 2).'
expect_called 'busctl --user set-property org.kde.kdialog-4242 /ProgressDialog org.kde.kdialog.ProgressDialog value i 2'
expect_called 'busctl --user call org.kde.kdialog-4242 /ProgressDialog org.kde.kdialog.ProgressDialog close'
expect_called 'notify-send --app-name LinuxHint OS --icon system-software-install Your apps are ready Installed: VLC media player, KolourPaint.'

t "two profiles, one app already installed"
rule 'flatpak info --system org.videolan.VLC' 0
run apps-install-profile everyday gaming
expect_rc 0
expect_not_called 'flatpak install --system --noninteractive -y flathub org.videolan.VLC'
expect_called 'flatpak install --system --noninteractive -y flathub org.kde.kolourpaint'
expect_called 'flatpak install --system --noninteractive -y flathub com.valvesoftware.Steam'
expect_called '(1 of 4)'

t "everything already installed"
rule 'flatpak info*' 0
run apps-install-profile everyday
expect_rc 0
expect_not_called 'flatpak install'
expect_called 'Everything you chose is already installed.'

t "someone who is not an administrator is asked once"
rule 'id -nG' 0 'guest'
run apps-install-profile everyday office
expect_rc 0
expect_count 1 'pkexec '
expect_called "pkexec ${LIBEXEC}/apps-install-run org.videolan.VLC org.kde.kolourpaint org.mozilla.Thunderbird us.zoom.Zoom"
expect_called 'Your apps are ready'

t "password window closed"
rule 'id -nG' 0 'guest'
EXTRA_ENV=(STUB_PKEXEC_RC=126)
run apps-install-profile everyday
expect_rc 4
expect_not_called 'flatpak install'
expect_called 'No apps were installed Installing apps needs an administrator password.'
expect_called 'ProgressDialog close'

t "no internet, give up"
rule 'curl *' 6
rule 'kdialog *--warningcontinuecancel*' 1
run apps-install-profile everyday
expect_rc 1
expect_called 'This computer is not connected to the internet, so the apps cannot be downloaded yet.'
expect_called '--continue-label Try again'
expect_not_called 'flatpak install'
expect_called 'No apps were installed This computer is not connected to the internet.'

t "no internet, then try again works"
once 'curl *' 6
once 'kdialog *--warningcontinuecancel*' 0
run apps-install-profile everyday
expect_rc 0
expect_count 2 'curl '
expect_called 'flatpak install --system --noninteractive -y flathub org.videolan.VLC'

t "App Store not ready yet"
rule 'flatpak remotes*' 0 'fedora'
run apps-install-profile everyday
expect_rc 1
expect_not_called 'flatpak install'
expect_called 'The App Store is still getting ready.'

t "one app fails"
rule 'flatpak install*org.kde.kolourpaint' 1
run apps-install-profile everyday
expect_rc 1
expect_called 'Some apps are ready Installed: VLC media player. Not installed: KolourPaint.'

t "every app fails"
rule 'flatpak install*' 1
run apps-install-profile everyday
expect_rc 1
expect_called 'The apps could not be installed Not installed: VLC media player, KolourPaint.'

t "progress window closed by hand"
rule 'busctl *setLabelText*' 1
run apps-install-profile everyday
expect_rc 0
expect_called 'flatpak install --system --noninteractive -y flathub org.kde.kolourpaint'
expect_count 2 'busctl '
expect_called 'Your apps are ready'

t "no kdialog at all"
hide kdialog
run apps-install-profile everyday
expect_rc 0
expect_not_called 'busctl'
expect_called 'Your apps are ready'

t "developer opens a window and installs no apps"
run apps-install-profile developer
expect_rc 0
expect_called "systemd-run --user --collect --quiet -- konsole --separate -e ${LIBEXEC}/apps-dev-setup"
expect_not_called 'flatpak install'
expect_not_called 'notify-send'

t "gaming on aarch64 has nothing to add"
EXTRA_ENV=(LINUXHINT_ARCH=aarch64)
run apps-install-profile gaming
expect_rc 0
expect_not_called 'flatpak install'
expect_called 'Nothing to add'

t "Bottles on x86_64"
run apps-install-profile windows-apps
expect_rc 0
expect_called 'flatpak install --system --noninteractive -y flathub com.usebottles.bottles'

# ---------------------------------------------------------------------------
section "apps-install-run"
# ---------------------------------------------------------------------------

t "installs listed apps one by one"
run apps-install-run org.videolan.VLC com.usebottles.bottles
expect_rc 0
expect_out 'BEGIN org.videolan.VLC'
expect_out 'DONE org.videolan.VLC'
expect_out 'DONE com.usebottles.bottles'

t "refuses apps that are not in the lists"
run apps-install-run org.example.Evil
expect_rc 2
expect_not_called 'flatpak install'

t "refuses options dressed up as apps"
run apps-install-run --user org.videolan.VLCx 'org.videolan.VLC --or-update'
expect_rc 2
expect_not_called 'flatpak install'

t "skips the unknown app and installs the rest"
run apps-install-run org.example.Evil org.videolan.VLC
expect_rc 0
expect_called 'flatpak install --system --noninteractive -y flathub org.videolan.VLC'
expect_not_called 'org.example.Evil'

t "reports a failed app"
rule 'flatpak install*' 1
run apps-install-run org.videolan.VLC
expect_rc 1
expect_out 'FAILED org.videolan.VLC'

t "no arguments"
run apps-install-run
expect_rc 2

# ---------------------------------------------------------------------------
section "welcome-layout"
# ---------------------------------------------------------------------------

t "current, nothing chosen yet"
run welcome-layout current
expect_rc 0
expect_out $'windows\tlight'

t "current follows the theme Plasma has"
rule 'kreadconfig6 *' 0 'org.linuxhint.macdark.desktop'
run welcome-layout current
expect_called 'kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage'
expect_out $'mac\tdark'

t "current with a theme from somewhere else"
rule 'kreadconfig6 *' 0 'org.kde.breeze.desktop'
run welcome-layout current
expect_out $'other\tother'

t "switch to Mac-style"
run welcome-layout layout mac
expect_rc 0
expect_called 'plasma-apply-lookandfeel --resetLayout --apply org.linuxhint.mac.desktop'
expect_count 1 '--apply'

t "switch to dark keeps the panels"
rule 'kreadconfig6 *' 0 'org.linuxhint.mac.desktop'
run welcome-layout colours dark
expect_rc 0
expect_called 'plasma-apply-lookandfeel --apply org.linuxhint.macdark.desktop'
expect_not_called '--resetLayout'

t "changing layout while dark stays dark"
rule 'kreadconfig6 *' 0 'org.linuxhint.macdark.desktop'
run welcome-layout layout windows
expect_called 'plasma-apply-lookandfeel --resetLayout --apply org.linuxhint.dark.desktop'
expect_count 1 '--apply'

t "back to light keeps the layout"
rule 'kreadconfig6 *' 0 'org.linuxhint.macdark.desktop'
run welcome-layout colours light
expect_called 'plasma-apply-lookandfeel --apply org.linuxhint.mac.desktop'
expect_not_called '--resetLayout'

t "layout from a theme from somewhere else"
rule 'kreadconfig6 *' 0 'org.kde.breeze.desktop'
run welcome-layout layout mac
expect_called 'plasma-apply-lookandfeel --resetLayout --apply org.linuxhint.mac.desktop'

t "colours from a theme from somewhere else"
rule 'kreadconfig6 *' 0 'org.kde.breeze.desktop'
run welcome-layout colours dark
expect_called 'plasma-apply-lookandfeel --resetLayout --apply org.linuxhint.dark.desktop'

t "theme not installed"
rule 'plasma-apply-lookandfeel --list' 0 'org.kde.breeze.desktop'
run welcome-layout layout mac
expect_rc 3
expect_not_called '--apply'

t "theme cannot be applied"
rule 'plasma-apply-lookandfeel *--apply*' 1
run welcome-layout layout mac
expect_rc 1

t "wrong usage"
run welcome-layout layout sideways
expect_rc 2
expect_not_called 'plasma-apply-lookandfeel'

# ---------------------------------------------------------------------------
section "welcome-info"
# ---------------------------------------------------------------------------

json_field() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(json.dumps(eval(sys.argv[2], {"d": d})))' "${OUT}" "$1" 2>&1; }
expect_json() {
    local got
    got="$(json_field "$1")"
    if [[ "${got}" == "$2" ]]; then
        ok "${CURRENT}: $1 is $2"
    else
        bad "${CURRENT}: $1 is $2" "got ${got}"$'\n'"${OUT}"
    fi
}

t "administrator on x86_64"
mkdir -p "${WORK}/home/applications"
printf '[Desktop Entry]\nName=Task Manager\nName[de]=Aufgaben\nX-KDE-Shortcuts=Meta+Esc,Ctrl+Shift+Esc\n' >"${WORK}/home/applications/org.kde.plasma-systemmonitor.desktop"
: >"${WORK}/home/applications/org.libreoffice.LibreOffice.writer.desktop"
run welcome-info
expect_rc 0
expect_json 'd["arch"]' '"x86_64"'
expect_json 'd["admin"]' 'true'
expect_json 'd["layout"]' '"windows"'
expect_json 'd["colours"]' '"light"'
expect_json 'd["monitor"]' '"Task Manager"'
expect_json 'd["monitor_shortcut"]' '"Ctrl+Shift+Esc"'
expect_json 'd["office_installed"]' 'true'
expect_json 'd["bottles_installed"]' 'false'
expect_json 'd["profiles"]["everyday"]' '["VLC media player", "KolourPaint"]'
expect_json 'd["profiles"]["gaming"]' '["Steam", "Lutris", "Heroic Games Launcher"]'
expect_json 'd["profiles"]["developer"]' '[]'
expect_json 'sorted(d["profiles"])' '["developer", "everyday", "gaming", "office", "windows-apps"]'

t "another shortcut and another theme"
mkdir -p "${WORK}/home/applications"
printf '[Desktop Entry]\nName=System Monitor\nX-KDE-Shortcuts=Meta+Esc\n' >"${WORK}/home/applications/org.kde.plasma-systemmonitor.desktop"
: >"${WORK}/home/applications/com.usebottles.bottles.desktop"
rule 'kreadconfig6 *' 0 'org.kde.breeze.desktop'
run welcome-info
expect_json 'd["monitor_shortcut"]' '"Meta+Esc"'
expect_json 'd["layout"]' '"other"'
expect_json 'd["colours"]' '"other"'
expect_json 'd["bottles_installed"]' 'true'

t "ordinary user on aarch64"
rule 'id -nG' 0 'guest users'
EXTRA_ENV=(LINUXHINT_ARCH=aarch64)
run welcome-info
expect_rc 0
expect_json 'd["arch"]' '"aarch64"'
expect_json 'd["admin"]' 'false'
expect_json 'd["monitor"]' '"System Monitor"'
expect_json 'd["monitor_shortcut"]' '""'
expect_json 'd["office_installed"]' 'false'
expect_json 'd["profiles"]["gaming"]' '[]'
expect_json 'd["profiles"]["office"]' '["Evolution", "Jitsi Meet"]'

# ---------------------------------------------------------------------------
section "welcome-first-run"
# ---------------------------------------------------------------------------

t "first login"
run welcome-first-run
expect_rc 0
expect_called 'plasma-welcome --pages Welcome,01-ChooseLayout.qml,02-SetUpApps.qml,03-ComingFromWindows.qml,04-UpdatesAndSafety.qml'
expect_file "${WORK}/home/.local/state/linuxhint/welcome-shown" '20'

t "second login"
run welcome-first-run
: >"${STUB_LOG}"
run welcome-first-run
expect_rc 0
expect_not_called 'plasma-welcome'

t "first login without internet"
rule 'nmcli networking connectivity' 0 'none'
run welcome-first-run
expect_called 'plasma-welcome --pages Welcome,Network,01-ChooseLayout.qml'

t "opened from the start menu"
run welcome-first-run
: >"${STUB_LOG}"
run welcome-first-run --show
expect_called 'plasma-welcome --pages Welcome,01-ChooseLayout.qml'

t "Welcome app missing"
hide plasma-welcome
run welcome-first-run
expect_rc 0

# ---------------------------------------------------------------------------
section "updates-status, updates-download, updates-restore"
# ---------------------------------------------------------------------------

t "status prints what bootc says"
run updates-status
expect_rc 0
expect_called 'bootc status --format=json'
expect_out '"kind":"BootcHost"'

t "status ignores arguments"
run updates-status upgrade --apply
expect_count 1 'bootc '
expect_called 'bootc status --format=json'
expect_not_called 'upgrade'

t "status passes on a failure"
rule 'bootc status*' 1
run updates-status
expect_rc 1

t "download runs lh update"
run updates-download
expect_rc 0
expect_called 'lh update'

t "download reports a failure"
rule 'lh update' 1
run updates-download
expect_rc 1

t "download waits for the background download instead of starting a second one"
once 'systemctl show bootc-fetch-apply-updates.service -p ActiveState --value' 0 'activating'
once 'systemctl show bootc-fetch-apply-updates.service -p ActiveState --value' 0 'activating'
run updates-download
expect_rc 0
expect_not_called 'lh update'
expect_out 'already being downloaded'
expect_out 'has finished'

t "restore runs lh restore --yes"
run updates-restore
expect_rc 0
expect_called 'lh restore --yes'

# ---------------------------------------------------------------------------
section "updates-info"
# ---------------------------------------------------------------------------

t "nothing waiting"
run updates-info
expect_rc 0
expect_called "pkexec ${LIBEXEC}/updates-status"
expect_out $'ok\t1'
expect_out $'name\tLinuxHint OS Desktop 45'
expect_out $'version\t45.20261129.7'
expect_out $'date\t29 November 2026'
expect_out $'staged\t0'
expect_out $'previous\t0'
expect_out $'restore_queued\t0'
expect_out $'busy\t0'

t "update waiting"
bootc_says staged
run updates-info
expect_out $'staged\t1'
expect_out $'staged_version\t45.20261130.2'
expect_out $'staged_date\t30 November 2026'
expect_out $'staged_digest\tsha256:99aa'
expect_out $'previous\t1'
expect_out $'previous_version\t45.20261128.3'
expect_out $'previous_date\t28 November 2026'

t "going back at next restart"
bootc_says restore-queued
run updates-info
expect_out $'restore_queued\t1'

t "background download running"
rule 'systemctl show bootc-fetch-apply-updates.service -p ActiveState --value' 0 'activating'
run updates-info
expect_out $'busy\t1'

t "details cannot be read"
EXTRA_ENV=(STUB_PKEXEC_RC=127)
run updates-info
expect_rc 0
expect_out $'ok\t0'
expect_out $'version\t45.20261129.7'

t "bootc answers nonsense"
rule 'bootc status*' 0 'this is not json'
run updates-info
expect_rc 0
expect_out $'ok\t0'

t "details for support"
bootc_says staged
run updates-info --details
expect_rc 0
expect_out 'LinuxHint OS Desktop 45'
expect_out 'ghcr.io/linuxhint/linuxhint-os:stable'
expect_out 'sha256:18208c'
expect_out 'on (signed updates only)'
expect_out '45.20261130.2'
expect_out '45.20261128.3'
expect_out 'Last automatic check'

t "details when nothing can be read"
EXTRA_ENV=(STUB_PKEXEC_RC=127)
run updates-info --details
expect_rc 0
expect_out 'could not be read'

# ---------------------------------------------------------------------------
section "updates-action"
# ---------------------------------------------------------------------------

t "check"
run updates-action check
expect_rc 0
expect_called "pkexec ${LIBEXEC}/updates-download"
expect_called 'lh update'

t "check, password window closed"
EXTRA_ENV=(STUB_PKEXEC_RC=126)
run updates-action check
expect_rc 10
expect_not_called 'lh update'

t "check, not allowed"
EXTRA_ENV=(STUB_PKEXEC_RC=127)
run updates-action check
expect_rc 11

t "check, download fails"
rule 'lh update' 1
run updates-action check
expect_rc 1

t "restore"
run updates-action restore
expect_rc 0
expect_called "pkexec ${LIBEXEC}/updates-restore"
expect_called 'lh restore --yes'

t "restart asks the normal way"
run updates-action restart
expect_rc 0
expect_called 'busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptReboot'
expect_not_called 'systemctl reboot'
expect_not_called 'kdialog'

t "restart falls back to its own question"
rule 'busctl *' 1
rule 'kdialog *--warningcontinuecancel*' 0
run updates-action restart
expect_called 'Restart the computer now?'
expect_called 'systemctl reboot'

t "restart fallback, answer is no"
rule 'busctl *' 1
rule 'kdialog *--warningcontinuecancel*' 1
run updates-action restart
expect_rc 0
expect_not_called 'systemctl reboot'

t "open"
run updates-action open
expect_rc 0
expect_called "systemd-run --user --collect --quiet -- ${LIBEXEC}/updates-app"

t "wrong usage"
run updates-action explode
expect_rc 2

# ---------------------------------------------------------------------------
section "updates-notify"
# ---------------------------------------------------------------------------

NOTIFIED="${WORK}/home/.local/state/linuxhint/update-notified"

t "nothing waiting, nothing said"
run updates-notify
expect_rc 0
expect_not_called 'notify-send'

t "update waiting"
bootc_says staged
run updates-notify
expect_rc 0
expect_called 'notify-send --app-name Updates --icon system-software-update --hint string:desktop-entry:org.linuxhint.updates --expire-time 0 --action default=Open Updates --action restart=Restart now --action later=Later An update is ready Restart when it suits you to finish updating.'
expect_file "${NOTIFIED}" 'sha256:99aa'
expect_not_called 'promptReboot'

t "the same update is only mentioned once"
bootc_says staged
run updates-notify
run updates-notify
run updates-notify
expect_count 1 'notify-send'

t "a newer update is mentioned again"
bootc_says staged
run updates-notify
: >"${STUB_RULES}"
bootc_says staged2
run updates-notify
expect_count 2 'notify-send'
expect_file "${NOTIFIED}" 'sha256:bb11'

t "Restart now"
bootc_says staged
rule 'notify-send *' 0 'restart'
run updates-notify
expect_called 'busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptReboot'

t "Later"
bootc_says staged
rule 'notify-send *' 0 'later'
run updates-notify
expect_rc 0
expect_not_called 'busctl'
expect_not_called 'systemd-run'

t "clicking the message opens Updates"
bootc_says staged
rule 'notify-send *' 0 'default'
run updates-notify
expect_called "systemd-run --user --collect --quiet -- ${LIBEXEC}/updates-app"

t "details cannot be read, nothing said"
EXTRA_ENV=(STUB_PKEXEC_RC=127)
run updates-notify
expect_rc 0
expect_not_called 'notify-send'

t "going back is not announced"
bootc_says restore-queued
run updates-notify
expect_not_called 'notify-send'

t "no notify-send"
bootc_says staged
hide notify-send
run updates-notify
expect_rc 0
if [[ ! -e "${NOTIFIED}" ]]; then ok "${CURRENT}: nothing is remembered"; else bad "${CURRENT}: nothing is remembered"; fi

# ---------------------------------------------------------------------------
section "updates-app"
# ---------------------------------------------------------------------------

t "up to date, then Close"
run updates-app
expect_rc 0
expect_called 'kdialog --title Updates --icon system-software-update --desktopfile org.linuxhint.updates --yesnocancel LinuxHint OS Desktop 45'
expect_called 'Version 45.20261129.7 from 29 November 2026'
expect_called 'Your computer is up to date.'
expect_called '--yes-label Check for updates --no-label More options --cancel-label Close'
expect_not_called 'updates-download'

t "update waiting, Restart now"
bootc_says staged
once 'kdialog *--yesnocancel*' 0
run updates-app
expect_rc 0
expect_called 'An update is ready. Restart to finish.'
expect_called '--yes-label Restart now'
expect_called 'promptReboot'

t "Check for updates, nothing new"
once 'kdialog *--yesnocancel*' 0
run updates-app
expect_called 'kdialog --title Updates --icon system-software-update --desktopfile org.linuxhint.updates --progressbar Looking for a new version'
expect_called "pkexec ${LIBEXEC}/updates-download"
expect_called 'lh update'
expect_called 'You already have the newest version.'
expect_called 'ProgressDialog showCancelButton b false'
expect_called 'ProgressDialog close'
expect_count 2 '--yesnocancel'

t "Check for updates, new version found"
once 'kdialog *--yesnocancel*' 0
once 'bootc status --format=json' 0 "$(cat "${FIX}/plain.json")"
bootc_says staged
run updates-app
expect_called 'A new version has been downloaded.'
expect_called 'An update is ready. Restart to finish.'
expect_called '--yes-label Restart now'

t "Check for updates, password window closed"
once 'kdialog *--yesnocancel*' 0
# Only the download is refused here; reading the status still works.
hide pkexec
cat >"${BIN}/pkexec" <<EOF
#!/usr/bin/env bash
printf 'pkexec %s\n' "\$*" >>"${STUB_LOG}"
[[ "\$1" == */updates-download ]] && exit 126
exec "\$@"
EOF
chmod +x "${BIN}/pkexec"
run updates-app
expect_called 'Nothing was changed, because the password window was closed. Updates still download by themselves in the background.'
expect_not_called 'lh update'

t "Check for updates, download fails"
once 'kdialog *--yesnocancel*' 0
rule 'lh update' 1 'Problem: The update could not be downloaded.'
run updates-app
expect_called '--detailedsorry The update could not be downloaded. Your computer has not been changed.'
expect_called 'Problem: The update could not be downloaded.'

t "Restore, confirmed"
once 'bootc status --format=json' 0 "$(cat "${FIX}/previous.json")"
bootc_says restore-queued
once 'kdialog *--yesnocancel*' 1
once 'kdialog *--menu*' 0 'restore'
rule 'kdialog *--warningcontinuecancel*' 0
run updates-app
expect_called '--menu What would you like to do? restore Restore the previous version details Show details for support'
expect_called 'Restore the previous version?'
expect_called 'Your computer will go back to version 45.20261128.3 from 28 November 2026 the next time it restarts.'
expect_called 'Your personal files, apps and settings are not touched.'
expect_called '--continue-label Restore --cancel-label Cancel'
expect_called "pkexec ${LIBEXEC}/updates-restore"
expect_called 'lh restore --yes'
expect_called 'Done. Restart your computer to go back to the previous version.'
expect_called 'Your computer will go back to the previous version when you restart.'

t "Restore, changed my mind"
bootc_says previous
once 'kdialog *--yesnocancel*' 1
once 'kdialog *--menu*' 0 'restore'
rule 'kdialog *--warningcontinuecancel*' 1
run updates-app
expect_called 'Restore the previous version?'
expect_not_called 'updates-restore'
expect_not_called 'lh restore'

t "Restore warns when an update is waiting"
bootc_says staged
once 'kdialog *--yesnocancel*' 1
once 'kdialog *--menu*' 0 'restore'
rule 'kdialog *--warningcontinuecancel*' 1
run updates-app
expect_called '--menu What would you like to do? check Check for updates restore Restore the previous version details Show details for support'
expect_called 'The update that is waiting for a restart will not be used.'

t "no previous version, no Restore choice"
once 'kdialog *--yesnocancel*' 1
run updates-app
expect_called '--menu What would you like to do? details Show details for support'
expect_not_called 'restore Restore the previous version'

t "details for support"
once 'kdialog *--yesnocancel*' 1
once 'kdialog *--menu*' 0 'details'
run updates-app
expect_called '--textbox'

t "details cannot be read"
EXTRA_ENV=(STUB_PKEXEC_RC=127)
run updates-app
expect_rc 0
expect_called 'The update details could not be read right now.'
expect_called '--yes-label Check for updates'

t "background download running"
rule 'systemctl show bootc-fetch-apply-updates.service -p ActiveState --value' 0 'activating'
run updates-app
expect_called 'An update is downloading. You can keep working.'

t "second window does nothing"
flock "${WORK}/run/linuxhint-updates-app.lock" sleep 3 &
holder=$!
/usr/bin/sleep 0.3
run updates-app
expect_rc 0
expect_not_called 'kdialog'
kill "${holder}" 2>/dev/null
wait "${holder}" 2>/dev/null

# ---------------------------------------------------------------------------

printf '\n%d passed, %d failed\n' "${PASS}" "${FAIL}"
if ((FAIL > 0)); then
    printf 'Failed:\n'
    printf '  %s\n' "${FAILED[@]}"
    exit 1
fi
