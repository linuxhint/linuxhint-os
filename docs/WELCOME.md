# Welcome, Updates and the "update is ready" message

What a new user sees in the first five minutes, and the small Updates app
they come back to later. Everything here is plain shell, QML pages for
Plasma's Welcome app, and data files. Nothing is compiled.

Run the checks with one command from the repo root (needs podman):

```
tests/desktop/run.sh             # about 4 minutes the first time
tests/desktop/run.sh --online    # also asks Flathub about every app in the lists
tests/desktop/run.sh --shots out # also saves a picture of every Welcome page
```

## What is where

| In the repo (`system_files/` unless noted) | What it is |
|---|---|
| `usr/share/plasma/plasma-welcome/intro-customization.desktop` | Greeting, picture and caption on the first Welcome page |
| `usr/share/plasma/plasma-welcome/extra-pages/01-ChooseLayout.qml` | Page "Choose your layout" |
| `.../extra-pages/02-SetUpApps.qml` | Page "What will you use this computer for?" |
| `.../extra-pages/03-ComingFromWindows.qml` | Page "Coming from Windows?" |
| `.../extra-pages/04-UpdatesAndSafety.qml` | Page "Updates and safety" |
| `usr/share/linuxhint/apps/*.list` | The apps behind each choice on the apps page |
| `usr/libexec/linuxhint/welcome-*` | Helpers for the pages and the first-login launcher |
| `usr/libexec/linuxhint/apps-*` | App installation |
| `usr/libexec/linuxhint/updates-*` | The Updates app, its helpers and the message |
| `usr/share/applications/org.linuxhint.updates.desktop` | "Updates" in the start menu |
| `usr/share/applications/org.linuxhint.welcome.desktop` | "Welcome" in the start menu |
| `etc/xdg/autostart/org.linuxhint.welcome.desktop` | Shows Welcome at the first login |
| `usr/share/linuxhint/welcome/settings-updates.desktop` | "Updates" inside Settings (installed by the build script) |
| `usr/lib/systemd/user/linuxhint-update-notify.{timer,service}` | The "update is ready" message |
| `usr/share/polkit-1/actions/org.linuxhint.{updates,apps}.policy` | Who needs a password for what |
| `build_files/70-welcome.sh` (repo root) | Build step: sets the above up and checks it |
| `tests/desktop/` (repo root) | The checks |

## The Welcome app

LinuxHint OS uses Plasma's own Welcome app (plasma-welcome 6.8) and adds to
it in the two ways its README describes: the intro file and extra pages.

### Which pages are shown, and why

Left alone, Plasma opens Welcome at first login with eight pages in a fixed
order: Welcome, Access the Internet (only when offline), Simple by Default,
Powerful When Needed, Find Great Apps, Share Anonymous Usage Information,
then the distribution's pages, then Enjoy It (which asks for donations).
The source (`src/qml/Main.qml`) has no setting to drop or reorder the
built-in ones. For someone who has just left Windows that is five pages
about Plasma features, statistics and donations before the first page that
matters to them.

So first login shows a shorter set instead, using only documented switches:

1. `/etc/xdg/plasma-welcomerc` (written by `70-welcome.sh`) sets
   `LastSeenVersion=6.0.0` and `ShowUpdatePage=false`. Plasma's first-login
   launcher (the `plasma-welcome` background module, `src/kded/daemon.cpp`)
   only opens Welcome when `LastSeenVersion` is empty, and only shows its
   "what is new in Plasma" window after an upgrade when `ShowUpdatePage` is
   true. With both set it does nothing. It still records the real version
   in each user's own `~/.config/plasma-welcomerc`, which is harmless.
2. `/etc/xdg/autostart/org.linuxhint.welcome.desktop` runs
   `welcome-first-run`, which starts
   `plasma-welcome --pages Welcome,[Network,]01-ChooseLayout.qml,...` once
   per user. `--pages` is plasma-welcome's own option for showing chosen
   pages. `Network` (Plasma's "Access the Internet" page) is added only
   when NetworkManager reports no connection. The marker for "already
   shown" is `~/.local/state/linuxhint/welcome-shown`, written before the
   app starts so that a crash can never make it reappear at every login.

Kept: Welcome (with our greeting) and Access the Internet. Left out at first
login: Simple by Default, Powerful When Needed, Find Great Apps (our apps
page does that job), Share Anonymous Usage Information, Enjoy It.

The start menu has one "Welcome" entry, ours, which opens the same short
set again (`welcome-first-run --show`). `70-welcome.sh` adds
`NoDisplay=true` to Plasma's own entry so there are not two; that file
still gives the open window its name and icon.

To go back to Plasma's full tour: delete the `/etc/xdg/plasma-welcomerc`
step and the autostart file. Our four pages then appear after "Share
Anonymous Usage Information", as the README describes.

Two things cannot be changed without patching the app: the second
paragraph on the Welcome page ("This operating system is running Plasma
...") and the "Learn more about the KDE community" link are Plasma's.

### The greeting

`intro-customization.desktop`: `Name=` is the first paragraph (two
sentences), `Icon=linuxhint-logo`, `Comment=` the caption, `URL=` where a
click on the picture goes. Translations would be `Name[de]=` and so on; none
are provided yet, and the pages are English only for now.

### How the pages are built

The current plasma-welcome API differs from older examples, including
Fedora's page:

- The root type is `Page` (module `org.kde.plasma.welcome`). `GenericPage`
  still works but logs a deprecation warning.
- Commands run through `Utils.runCommand(command, callback)`.
  `Controller.runCommand` is the deprecated spelling. It starts the program
  and returns at once; the callback gets `(exit code, text)` when the
  program ends. The command string is split on single spaces, with no
  quoting, so arguments must not contain spaces. There is no timeout, so
  every page has its own timer and shows a plain message if no answer comes.
- A program started this way is stopped when Welcome closes. Anything that
  must outlive the window is handed to `systemd-run --user` by the helper.
- On failure the callback text is "The command ... failed: ...". The pages
  never show it; they show their own wording based on the exit code.
- The window is 36 x 32 grid units (about 650 x 575 pixels). All four
  pages fit that without scrolling, which the tests check.
- Left and Right arrow keys belong to the app (Back and Next). The pages
  are worked with Tab, Space and Enter.

### Page 1: Choose your layout

Two large buttons with a drawing of each layout (rectangles only): the
Windows-style one with the taskbar at the bottom, and the Mac-style one
with a bar on top and a dock. The one in use has a blue border and "In
use". Below are Light and Dark.

A click runs `welcome-layout layout windows|mac` or
`welcome-layout colours light|dark`, which picks one of the four global
themes and applies it:

| | Light | Dark |
|---|---|---|
| Windows-style | `org.linuxhint.desktop` | `org.linuxhint.dark.desktop` |
| Mac-style | `org.linuxhint.mac.desktop` | `org.linuxhint.macdark.desktop` |

Layout changes use `plasma-apply-lookandfeel --resetLayout --apply <id>`,
which rebuilds the panels; the page says so. Colour changes use
`--apply <id>` only, so panels the user has rearranged stay as they are.
What is in use is read from Plasma itself
(`kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage`),
so the page is right even after a change made in Settings. With a theme
from somewhere else nothing is marked.

### Page 2: What will you use this computer for?

Tick boxes as cards: Everyday, Office, Developer, Gaming. "Set up" runs
`apps-install-profile --start <choices>`, which returns at once. The text
on each card that says what is added comes from the list files, so
changing a list changes the page.

- Gaming is only shown on x86_64.
- "LibreOffice is already installed." is only shown when LibreOffice is
  really there.
- Developer installs no apps. It opens a Terminal window that runs
  `lh dev` (`apps-dev-setup`), because that needs the user's password once
  and prints its own progress.

### Page 3: Coming from Windows?

A small table of where things are, and an honest note about Windows
programs with an "Install Bottles" button (x86_64 only; other computers get
a sentence explaining why not). The Task Manager row reads the app's name
and shortcut from `org.kde.plasma-systemmonitor.desktop` at run time, so it
follows whatever `60-desktop.sh` sets ("Task Manager", Ctrl+Shift+Esc).

### Page 4: Updates and safety

Three short points and an "Open Updates" button.

## App lists

One file per choice in `system_files/usr/share/linuxhint/apps/`:

```
# Flathub app ID | Name shown to people | Computer types (optional)
org.videolan.VLC | VLC media player
us.zoom.Zoom | Zoom | x86_64
```

| File | x86_64 | aarch64 |
|---|---|---|
| `everyday.list` | VLC media player, KolourPaint | the same |
| `office.list` | Thunderbird, Zoom | Evolution, Jitsi Meet |
| `developer.list` | none (runs `lh dev`) | the same |
| `gaming.list` | Steam, Lutris, Heroic Games Launcher | none (choice hidden) |
| `windows-apps.list` | Bottles | none (button hidden) |

Thunderbird, Zoom, Steam, Lutris, Heroic and Bottles are published on
Flathub for x86_64 only (checked 2026-11-29 with
`https://flathub.org/api/v2/summary/<id>`, field `arches`). Zoom and Steam
are not open source.

VLC is in the Everyday list for a reason: the Video Player in the image
cannot play the H.264 and H.265 video that phones and cameras record (see
"Video and audio formats" in `docs/BRANDING.md`), and the Flathub build of
VLC can. Ticking Everyday is the one-click way to get it.

To change a list: edit the file, then run `tests/desktop/run.sh --online`.
It fails when an ID does not exist on Flathub or is not published for a
computer type the line claims. To add a whole new choice, add a file, then
a card in `02-SetUpApps.qml` (`profiles`). The file name is the name the
page passes to `apps-install-profile`.

### How installation works

`apps-install-profile --start` hands the work to
`systemd-run --user` (falling back to `setsid`) and returns, so Welcome
never waits and can be closed. The background run then:

1. Takes a lock (`$XDG_RUNTIME_DIR/linuxhint-apps-install.lock`). A second
   run answers "already being installed" (exit code 3) and the page says so.
2. Leaves out apps that are not published for this computer and apps that
   are already installed.
3. Checks the internet connection. Without one it asks "Try again" or
   "Not now" until there is one or the user gives up.
4. Checks that Flathub is set up (`linuxhint-flatpak-setup.service` does
   that at boot).
5. Opens a progress window and installs the apps one by one for all users
   (`flatpak install --system --noninteractive -y flathub <id>`), each with
   a one hour limit.
6. Ends with one desktop notification that names what was installed and
   what was not.

The progress window is a kdialog progress bar steered over D-Bus with
`busctl`. That was chosen over a Terminal window because a bar with one
line of text is what a non-technical user expects, and kdialog is already
in the image. It can be minimised. It has no Cancel button on purpose:
stopping half way is not offered. If the user closes it, installation
carries on and the notification still arrives. If kdialog is missing or
fails, the install runs without a window.

## The Updates app

"Updates" in the start menu (`org.linuxhint.updates.desktop`, icon
`system-software-update`) and in Settings. It shows:

```
LinuxHint OS Desktop 45
Version 45.20261129.7 from 29 November 2026

Your computer is up to date.

[ Check for updates ]  [ More options ]  [ Close ]
```

- State line: "Your computer is up to date." / "An update is ready.
  Restart to finish." / "An update is downloading. You can keep working."
  / "Your computer will go back to the previous version when you restart."
  / "Checking..." (a small window, only when reading the state takes more
  than a second and a half).
- The first button is "Restart now" when a restart is waiting, otherwise
  "Check for updates".
- "More options" lists "Check for updates" (when it is not the first
  button), "Restore the previous version" (only when there is one) and
  "Show details for support" (versions, image name, digests, signature
  checking, last automatic check, in a text window that can be copied).
- "Restore the previous version" first asks, naming the version and date
  and saying that personal files, apps and settings are not touched, and
  that a waiting update will not be used.
- "Restart now" calls Plasma's own restart prompt (D-Bus
  `org.kde.LogoutPrompt /LogoutPrompt promptReboot`), so unsaved work is
  handled the usual way. If that is unavailable it asks itself and then
  runs `systemctl reboot`.

### Why it is made of dialog windows

The first plan was a small QML program run by Qt's `qml` runtime. On Fedora
45 that runtime (`/usr/bin/qml-qt6`, `/usr/lib64/qt6/bin/qml`) is not in
`qt6-qtdeclarative`. It is in `qt6-qtdeclarative-devel`, which brings 52
packages and about 438 MiB with it (a C++ compiler's headers, CMake, Vulkan
headers, database drivers). That is a lot of developer tooling in a
consumer image for one small window, and it would tie the Updates app to a
package made for programmers.

kdialog is already in the image, has no moving parts, and every step can be
tested without a screen. So the app is a shell script (`updates-app`)
around kdialog. It never freezes: the long step (downloading) shows a busy
bar while it runs, with a one hour limit, and every outcome ends in a
sentence on the main window. The cost is looks: it is a plain message box
with three buttons, and "More options" is a list with OK and Cancel
(kdialog's list window ignores custom button labels).

If a richer window is wanted later, the pieces to reuse are `updates-info`
(state as `key<TAB>value` lines) and `updates-action` (check, restore,
restart, open).

### Settings search

Settings finds outside programs through small files in
`/usr/share/plasma/systemsettings/externalmodules/`. `70-welcome.sh`
installs `settings-updates.desktop` there with the keywords update,
upgrade, version, restart, restore, previous, rollback, undo.

## Who is asked for a password

`bootc status` only answers the administrator (root), so reading the state
needs a small privileged helper too.

| What | Helper run through `pkexec` | polkit action | Someone at the computer | Remote or inactive session |
|---|---|---|---|---|
| Read version and update state | `updates-status` (only runs `bootc status --format=json`, ignores arguments) | `org.linuxhint.updates.status` | no password | administrator password |
| Check for updates | `updates-download` (runs `lh update`) | `org.linuxhint.updates.download` | administrator password | administrator password |
| Restore the previous version | `updates-restore` (runs `lh restore --yes`) | `org.linuxhint.updates.restore` | administrator password, every time | administrator password |
| Install apps as a non-administrator | `apps-install-run` (only accepts IDs from the list files) | `org.linuxhint.apps.install` | administrator password, once per "Set up" | administrator password |
| Restart | none (Plasma's prompt) | none | no password | not applicable |

"Administrator" means a member of the `wheel` group (Fedora's polkit
default). The first user made by the installer is one.

Each action names its helper with `org.freedesktop.policykit.exec.path`,
and `pkexec` is always called with the helper's full path. pkexec starts
helpers with a clean environment. The messages in the password window are
plain sentences, for example "Enter an administrator password to check for
updates".

Apps, in detail. Flatpak's own rule on Fedora 45
(`/usr/share/polkit-1/rules.d/org.freedesktop.Flatpak.rules`, package
flatpak 1.18.4) lets members of `wheel` who are sitting at the computer
install and remove apps system-wide without a password. So:

- An administrator pressing "Set up" sees no password window at all.
  `apps-install-run` runs as them.
- Anyone else would be asked by Flatpak once per app (`auth_admin_keep`
  only lasts a few minutes, and a set of apps takes longer). For them the
  whole set goes through `pkexec apps-install-run` instead: one password
  window, then no more. If they cannot give an administrator password,
  nothing is installed and the notification says to ask whoever looks
  after the computer.

A user who is not an administrator can still see the update state, restart
and get the "update is ready" message. Updates themselves do not depend on
any user: the system downloads them in the background.

If "Check for updates" is pressed while the background download is already
running, `updates-download` waits for that one instead of starting a second.

## The "update is ready" message

`linuxhint-update-notify.timer` (systemd user unit, linked into
`graphical-session.target.wants` for every user by `70-welcome.sh`) runs
`updates-notify` two minutes after login and then 30 minutes after each
run ends. Both units only run on an installed system
(`ConditionPathExists=/run/ostree-booted`).

`updates-notify`:

1. Reads the state (`updates-info`). No update waiting, or state
   unreadable: exit without a word.
2. Compares the waiting update's digest with the one in
   `~/.local/state/linuxhint/update-notified`. Same: exit.
3. Writes the digest to that file first, then shows one notification:
   "An update is ready" / "Restart when it suits you to finish updating."
   with "Restart now" and "Later". Clicking the message itself opens the
   Updates app.

So each downloaded update is mentioned once per user, ever. "Later" means
later: nothing reminds again, and the update is used at the next restart
whenever that happens. A newer update replaces the digest and is mentioned
once in its turn. Nothing else is ever announced from here; a queued
restore is not.

The notification uses `notify-send --action ... ` (libnotify 0.8.9 in
Fedora 45 has `--action` and waits for the answer). It is sent with
`--expire-time 0` so it stays until answered, because it is only shown
once; the script stops waiting after 12 hours.

A path unit watching for the staged update was considered. It was not used
because no file that is both readable by ordinary users and guaranteed by
bootc could be confirmed without a booted system.

## What was checked, and how

Checked by `tests/desktop/run.sh` on every run (Fedora 45 container):

- shellcheck on every script; desktop-file-validate (hints count as
  failures); the two polkit files against polkit's own DTD, plus rules of
  ours (only the read-only action may skip the password, every helper
  exists, remote sessions always need a password); `systemd-analyze verify`
  on the two units; the list files.
- qmllint on the four pages. The real Page and Utils types are compiled
  into the plasma-welcome program and cannot be read by qmllint, so
  `tests/desktop/qml-stubs/` holds stand-ins copied from the 6.8.3 source.
- The four pages loaded for real by Qt 6.11 and Kirigami in a window of the
  Welcome app's size: no QML warnings, nothing cut off or outside the
  window, buttons run the expected commands, failures show plain wording,
  Gaming and Bottles disappear on aarch64.
- Every helper script with stand-ins for flatpak, bootc, pkexec,
  notify-send, lh, kdialog, busctl, systemd-run and others, a few
  hundred checks in all, including no internet, not an administrator, password window
  closed, a download already running, the progress window closed by hand,
  and aarch64.
- No em dashes, and no technical words in anything a user reads on the
  pages, in the menu entries or in the password prompts.

Checked by hand in the same container, once (2026-11-29):

- The real plasma-welcome 6.8.3 program, under a virtual screen, loads the
  Welcome page with our greeting and each of our four pages with no
  errors, and `welcome-info` really runs (the aarch64 container showed no
  Gaming card and the aarch64 Office apps).
- Real kdialog 26.08: every dialog the Updates app and the installer use
  opens with the intended text and button labels, and the progress bar
  accepts `setLabelText`, `value`, `showCancelButton` and `close` over
  `busctl --user` exactly as the scripts call them.
- `70-welcome.sh` runs twice in a row without error, fails when a needed
  program is missing, and fails when a file that is not ours is in the
  pages folder.
- From sources and packages: the plasma-welcome page API and launcher
  logic (tag v6.8.3), `plasma-apply-lookandfeel` options and the restart
  prompt's D-Bus name (plasma-workspace v6.8.3), Flatpak's polkit rule,
  where Settings looks for outside programs (systemsettings source),
  which package ships the `qml` runtime, and every app ID on Flathub.

Not checked, because it needs a booted LinuxHint OS (most likely to
matter first):

1. `pkexec` from the background (the message timer and the detached
   installer are not inside the login session's own process group).
   polkit is expected to tie them to the user's graphical session and so
   allow `updates-status` without a password; if it does not, the message
   never appears and the Updates app says the details could not be read.
2. The four global themes applying cleanly through
   `plasma-apply-lookandfeel` while the desktop is running, and
   `--resetLayout` producing the right panels.
3. The administrator path for apps: Flatpak accepting a system-wide
   install from a background process without a password window.
4. Notification buttons: Plasma showing "Restart now" and "Later" and
   handing the choice back to `notify-send`, and a click on the message
   body counting as "default".
5. `/etc/xdg/plasma-welcomerc` really keeping Plasma's launcher quiet, and
   our autostart entry opening Welcome once.
6. The Updates app's icon and name in the taskbar (`kdialog --desktopfile
   org.linuxhint.updates`), and whether its entry appears in Settings under
   the category `system-administration`.
7. `bootc status` output on a real system containing the fields the
   fixtures have (the fixtures were copied from `lh/tests`).
8. How the pages look with the real Breeze style, icons and the logo.

## Manual test on a booted system

Use a fresh user where it says so; `rm -rf ~/.local/state/linuxhint`
resets the first-login and message markers for the current user.

First login

1. Log in as a new user. Within a few seconds Welcome opens by itself.
   The first page starts with "Welcome to LinuxHint OS, and thank you for
   giving it a try!" and shows the logo.
2. Press Next. With a network connection the next page is "Choose your
   layout" (four of our pages in total, five dots at the bottom). Without
   one, "Access the Internet" comes first.
3. Log out and in again: Welcome does not open. No "what is new" window
   appears either.
4. Start menu, type "welcome": exactly one entry, and it opens the same
   pages.

Layout page

5. "Windows-style" shows "In use". Click "Mac-style": within about ten
   seconds the bar moves to the top, a dock appears, and the page says
   "The Mac-style layout is now in use."
6. Click "Dark": colours change, the dock stays. Open Settings, Global
   Theme: "LinuxHint Dock Dark" is selected.
7. Click "Windows-style", then "Light" to return.
8. Keyboard only: Tab reaches both layout buttons and both colour choices,
   Space or Enter activates them, Left and Right move between pages.

Apps page

9. As an administrator, tick Everyday and press "Set up". The page says
   "Your apps are on their way." No password window appears. A small
   progress window appears; close Welcome; the window keeps counting.
   At the end a notification says "Your apps are ready" and names VLC
   media player and KolourPaint, and both are in the start menu.
10. Press "Set up" again with Everyday ticked: a notification says
    everything is already installed.
11. Start one install, and while it runs press "Set up" on another choice:
    the page says apps are already being installed.
12. Turn Wi-Fi off, tick Office, "Set up": a window says the computer is
    not connected, with "Try again" and "Not now". Turn Wi-Fi on, "Try
    again": the install starts.
13. Close the progress window half way through an install: the
    notification still arrives at the end.
14. As a user who is not an administrator, tick Everyday, "Set up": one
    password window ("Enter an administrator password to install the apps
    you chose"). Cancel it: a notification says no apps were installed
    and why.
15. Tick Developer, "Set up": a Terminal window opens and runs the
    developer setup.
16. On an ARM computer: there is no Gaming card, and Office lists
    Evolution and Jitsi Meet.

Windows page

17. The Task Manager row shows "Task Manager" and "Press Ctrl+Shift+Esc to
    open it." Press that shortcut: Task Manager opens.
18. On x86_64, "Install Bottles" installs Bottles. On ARM there is no
    button and the text says Windows programs cannot run on this computer.

Updates app

19. Start menu, "Updates". No password window. The window shows the
    version and date and "Your computer is up to date."
    Compare with `sudo lh status`.
20. Open Settings and type "update" in its search box: "Updates" is found
    and opens the same window.
21. "Check for updates": a password window with "Enter an administrator
    password to check for updates", then a busy bar, then "You already
    have the newest version." or "A new version has been downloaded."
22. Close the password window instead: "Nothing was changed, because the
    password window was closed."
23. With an update waiting (`sudo bootc upgrade` after a new image is
    published): the state line is "An update is ready. Restart to
    finish." and the first button is "Restart now", which brings up the
    normal restart prompt.
24. After that restart: "More options" lists "Restore the previous
    version". Choose it, read the question, "Restore", give the password:
    "Done. Restart your computer to go back to the previous version."
    `sudo lh status` agrees.
25. "More options", "Show details for support": a text window with
    versions and digests.
26. Open Updates twice: only one window.

The message

27. With an update waiting, log in and wait two minutes (or run
    `systemctl --user start linuxhint-update-notify.service`): one
    notification, "An update is ready", with "Restart now" and "Later".
28. Press "Later". Run the service again, and log out and in: no second
    notification. `cat ~/.local/state/linuxhint/update-notified` shows the
    update's digest.
29. `systemctl --user list-timers linuxhint-update-notify.timer` shows the
    next run within 30 minutes.
30. Remove the marker file and run the service again: click the message
    body, and the Updates app opens. Repeat and press "Restart now": the
    restart prompt appears.

## For whoever puts the image together

- `70-welcome.sh` must run after `60-desktop.sh` (it expects the four
  global themes and Fedora's Welcome page gone) and may run before
  `80-lh.sh`. The helpers call `lh` at run time only.
- Packages: nothing new is needed on Fedora Kinoite 45. The build step
  installs `kdialog` and `libnotify` if a future base image lacks them and
  stops if any other program the helpers call is missing.
- The build step writes three things outside `system_files/`:
  `/etc/xdg/plasma-welcomerc`, `NoDisplay=true` in
  `org.kde.plasma-welcome.desktop`, and
  `/usr/share/plasma/systemsettings/externalmodules/org.linuxhint.updates.desktop`.
- User units: `linuxhint-update-notify.timer` is enabled for everyone by a
  link in `/usr/lib/systemd/user/graphical-session.target.wants/`.
- The pages call: `welcome-info`, `welcome-layout layout|colours <value>`,
  `apps-install-profile --start <profile>...`, and launch
  `org.linuxhint.updates`.
