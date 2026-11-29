# lh

`lh` is the LinuxHint OS helper: one command for updates, going back to the
previous version, apps, developer tools, boxes and a health check. It is a
single Bash script with no dependencies beyond what Fedora Kinoite ships
(bash 5, coreutils, python3, bootc, flatpak, systemd, curl, podman).

## Files and where they go in the image

| File | Installed as |
|---|---|
| `lh` | `/usr/bin/lh` |
| `tips.txt` | `/usr/share/linuxhint/tips.txt` |
| `shell/linuxhint.sh` | `/etc/profile.d/zz-linuxhint.sh` (the `zz-` makes it load after `PackageKit.sh`, so our "command not found" message wins) |
| `completions/lh.bash` | `/usr/share/bash-completion/completions/lh` |

## Running the tests

The tests need bash 5 and python3, so do not run them with the bash that
ships with macOS. From the repo root:

```
podman run --rm -v "$PWD/lh:/lh:ro" quay.io/fedora/fedora:45 \
    bash -c 'dnf5 install -y -q python3 >/dev/null 2>&1 && bash /lh/tests/run.sh'
shellcheck lh/lh lh/shell/linuxhint.sh lh/completions/lh.bash lh/tests/run.sh
```

`tests/run.sh` never touches the real system. Every outside program lh calls
(bootc, flatpak, brew, distrobox, systemctl, sudo, pkexec, curl, git,
timedatectl, df) is one fake program that logs its arguments and answers
from a list of rules. A test looks like this:

```
t "install --yes with one strong match"
rule 'flatpak search*' 0 "${FIREFOX_RESULTS}"   # pattern, exit code, output
run_lh install firefox --yes
expect_rc 0
expect_called "flatpak install -y flathub org.mozilla.firefox"
expect_out "Firefox is installed"
```

`t` resets everything (fake programs, rules, home folder). Rules added in a
test are checked before the defaults in `write_defaults`, which describe a
healthy system. `hide <program>` makes a program missing. `INPUT` is fed to
lh on stdin for questions, and `EXTRA_ENV` adds environment variables.

lh reads these overrides, mainly for the tests:

| Variable | Default |
|---|---|
| `LH_OS_RELEASE` | `/etc/os-release` |
| `LH_TIPS_FILE` | `/usr/share/linuxhint/tips.txt`, else `tips.txt` next to the script |
| `LH_CONFIG_DIR` | `~/.config/linuxhint` |
| `LH_ENV_DIR` | `~/.config/environment.d` |
| `LH_BREW_PREFIX` | `/home/linuxbrew/.linuxbrew` |
| `LH_POWER_SUPPLY_DIR` | `/sys/class/power_supply` |
| `LH_DISK_PATHS` | `/sysroot /var/home` on an image-based system, else `/ /var/home` |
| `LH_NET_URL` | `https://flathub.org` |
| `LH_ARCH` | `uname -m` |
| `LH_EUID` | `$EUID` |
| `LH_ASSUME_TTY` | unset (set it to act as if running in a terminal) |

## Adding a command

1. Write a `cmd_<name>` function in `lh`. Options are already parsed into
   `OPT_*` variables by `parse_args`; add a new flag there if you need one.
2. Add it to the `case` in `main` and to `LH_COMMANDS` (used for "did you
   mean" suggestions).
3. Add a line to `cmd_help`, and the name and options to
   `completions/lh.bash`.
4. If it needs administrator rights, call `become_root "${ORIG_ARGS[@]}"`
   first. It re-runs lh through sudo, or pkexec when there is no terminal.
5. Add tests to `tests/run.sh`.

## Writing messages

Our users are often new to Linux. Every message should make sense to someone
who has only used Windows:

- "Restart", not "reboot". "Go back to the previous version", not
  "rollback deployment". "Administrator rights", not "root".
- Every error says what to do next. Use `die "what went wrong" "what to do"`.
- No em dashes in anything a user reads (the tests check this).
