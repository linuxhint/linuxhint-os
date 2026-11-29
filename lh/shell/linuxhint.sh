# shellcheck shell=bash
# LinuxHint OS shell setup for interactive bash.
#
# Install as /etc/profile.d/zz-linuxhint.sh. The zz- prefix makes it load
# after PackageKit.sh, so our command_not_found_handle replaces PackageKit's
# (which would suggest dnf, and dnf cannot install into the read-only system).
#
# Everything here must be quick: it runs every time a terminal opens. No
# external programs are started.

# Only bash, and only interactive shells. /etc/profile.d is also read by sh
# and by zsh in sh mode, so stop before any bash-only syntax.
[ -n "${BASH_VERSION:-}" ] || return 0
case $- in
    *i*) ;;
    *) return 0 ;;
esac

# Homebrew, once `lh dev` has set it up. Same result as `brew shellenv`,
# without starting brew.
if [[ -x /home/linuxbrew/.linuxbrew/bin/brew && ":${PATH}:" != *":/home/linuxbrew/.linuxbrew/bin:"* ]]; then
    export HOMEBREW_PREFIX=/home/linuxbrew/.linuxbrew
    export HOMEBREW_CELLAR=/home/linuxbrew/.linuxbrew/Cellar
    export HOMEBREW_REPOSITORY=/home/linuxbrew/.linuxbrew/Homebrew
    export PATH="/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin:${PATH}"
    export MANPATH="/home/linuxbrew/.linuxbrew/share/man${MANPATH+:${MANPATH}}:"
    export INFOPATH="/home/linuxbrew/.linuxbrew/share/info:${INFOPATH:-}"
fi

command_not_found_handle() {
    local name="$1"
    if [[ ! -t 2 || "${name}" == */* || "${name}" == "lh" ]] || ! type -P lh >/dev/null; then
        printf 'bash: %s: command not found\n' "${name}" >&2
        return 127
    fi
    printf 'The command "%s" was not found.\n' "${name}" >&2
    printf 'To look for it, run: lh install %s\n' "${name}" >&2
    return 127
}

# One tip in each new terminal window. LH_TIP_SHOWN is exported so a bash
# started inside that terminal does not show another one.
_lh_show_tip() {
    local tips_file="${LH_TIPS_FILE:-/usr/share/linuxhint/tips.txt}"
    local marker="${XDG_CONFIG_HOME:-${HOME}/.config}/linuxhint/no-tips"
    [[ -z "${LH_TIP_SHOWN:-}" ]] || return 0
    [[ -t 0 && -t 1 ]] || return 0
    [[ "${TERM:-dumb}" != "dumb" ]] || return 0
    [[ -z "${SSH_ORIGINAL_COMMAND:-}" ]] || return 0
    [[ ! -e "${marker}" && -r "${tips_file}" ]] || return 0
    export LH_TIP_SHOWN=1

    local -a tips=()
    local line
    while IFS= read -r line || [[ -n "${line}" ]]; do
        [[ -z "${line}" || "${line}" == \#* ]] && continue
        tips+=("${line}")
    done <"${tips_file}"
    ((${#tips[@]} > 0)) || return 0

    if [[ -z "${NO_COLOR:-}" ]]; then
        printf '\e[1;32mTip:\e[0m %s\n' "${tips[RANDOM % ${#tips[@]}]}"
    else
        printf 'Tip: %s\n' "${tips[RANDOM % ${#tips[@]}]}"
    fi
}
_lh_show_tip
unset -f _lh_show_tip
