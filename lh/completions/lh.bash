# shellcheck shell=bash
# Bash completion for lh. Install as /usr/share/bash-completion/completions/lh

_lh() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    local commands="help status update restore rollback install search remove dev box doctor lab tip version"
    COMPREPLY=()

    if ((COMP_CWORD == 1)); then
        mapfile -t COMPREPLY < <(compgen -W "${commands}" -- "${cur}")
        return 0
    fi

    local command="${COMP_WORDS[1]}"
    case "${command}" in
        status) mapfile -t COMPREPLY < <(compgen -W "--json" -- "${cur}") ;;
        update) mapfile -t COMPREPLY < <(compgen -W "--restart" -- "${cur}") ;;
        restore | rollback) mapfile -t COMPREPLY < <(compgen -W "--yes" -- "${cur}") ;;
        install | search) mapfile -t COMPREPLY < <(compgen -W "--yes" -- "${cur}") ;;
        remove)
            local apps=""
            if [[ "${cur}" != -* ]] && command -v flatpak >/dev/null 2>&1; then
                apps="$(flatpak list --app --columns=application 2>/dev/null)"
            fi
            mapfile -t COMPREPLY < <(compgen -W "--yes ${apps}" -- "${cur}")
            ;;
        dev) mapfile -t COMPREPLY < <(compgen -W "--list" -- "${cur}") ;;
        tip) mapfile -t COMPREPLY < <(compgen -W "--on --off" -- "${cur}") ;;
        box)
            if ((COMP_CWORD == 2)); then
                mapfile -t COMPREPLY < <(compgen -W "ubuntu debian arch fedora list remove" -- "${cur}")
            elif ((COMP_CWORD == 3)) && [[ "${COMP_WORDS[2]}" == "remove" ]] && command -v distrobox >/dev/null 2>&1; then
                local names
                names="$(distrobox list --no-color 2>/dev/null | awk -F'|' 'NR > 1 { gsub(/ /, "", $2); print $2 }')"
                mapfile -t COMPREPLY < <(compgen -W "--yes ${names}" -- "${cur}")
            fi
            ;;
    esac
    return 0
}

complete -F _lh lh
