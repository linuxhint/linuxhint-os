# Branding and desktop defaults

How LinuxHint OS gets its look, its layout, its app names and its default
apps, and how to change any of it. Everything described here is built by
`build_files/60-desktop.sh` from files under `system_files/`.

The logo, icons and wallpapers in the repo today are **placeholders**. They
are original drawings made for this project so that nothing from Fedora shows
while the real artwork is being made. Replacing them is a matter of swapping
six files (see "Replacing the placeholders").

## Palette

One accent colour, teal, used for the logo tile, the start button and the
wallpapers. The desktop itself keeps the stock Breeze colours.

| Name | Hex | Used for |
|---|---|---|
| Teal (accent) | `#12A594` | start button, wallpaper waves |
| Teal light | `#1BB8A6` | top of the logo gradient, highlights |
| Teal dark | `#0B857E` | bottom of the logo gradient, darkest wave |
| Ink | `#0F1C2B` | logo text on light backgrounds, dark wallpaper base |
| Slate | `#3F5468` | the "OS" part of the horizontal logo |
| Paper | `#F6FAFA` | light wallpaper base |
| White | `#FFFFFF` | the letters inside the logo tile |

If the real brand colours differ, change them in the SVG files. Nothing else
in the system hard-codes them, except the four small theme preview pictures,
which take the start button colour from `make_preview` in `60-desktop.sh`.

## Brand files

Sources live in `branding/`. The image build reads the copies in
`system_files/usr/share/linuxhint/branding/`, which `branding/sync.sh` keeps
identical to the sources.

| File (in `branding/`) | What it is | Canvas |
|---|---|---|
| `logo/linuxhint-logo.svg` | Square logo mark: a rounded teal tile with a lower-case "lh" | 256 x 256 |
| `logo/linuxhint-start.svg` | Start button icon: the same mark, flat and bolder so it reads at 22 px | 64 x 64 |
| `logo/linuxhint-logo-horizontal.svg` | Mark plus "LinuxHint OS", dark text for light backgrounds | 760 x 200 |
| `logo/linuxhint-logo-horizontal-white.svg` | The same with white text, for dark backgrounds | 760 x 200 |
| `wallpapers/linuxhint-wallpaper-light.svg` | Default wallpaper, light | 3840 x 2160 |
| `wallpapers/linuxhint-wallpaper-dark.svg` | Default wallpaper, dark | 3840 x 2160 |

### Replacing the placeholders

1. Put the new files in `branding/logo/` and `branding/wallpapers/` under
   **exactly the same names**.
2. Run `branding/sync.sh`. It copies them into `system_files/`.
   (`branding/sync.sh --check` only reports files that differ.)
3. Commit both folders. The next image build uses the new artwork everywhere.

What to provide:

- **Logo mark:** SVG, square, any size (it is scaled). Keep some empty space
  inside the square or draw your own tile; the file is shown as is.
- **Start button icon:** SVG, square. It is drawn at 22 to 32 px in the panel,
  so use a simple shape with thick lines. If there is no separate design,
  copy the logo mark to this name.
- **Horizontal logos:** SVG, about 4:1. Convert the lettering to outlines, or
  use a font that is installed in the image (Noto Sans is). A font that is
  missing at build time is silently replaced by another one.
- **Wallpapers:** either SVG with a 3840 x 2160 canvas, or a ready-made
  picture as `linuxhint-wallpaper-light.png` / `.jpg` and
  `linuxhint-wallpaper-dark.png` / `.jpg`, **3840 x 2160 pixels**. A PNG or
  JPG wins over an SVG with the same name. No text in wallpapers. Keep the
  bottom 50 px calm (the taskbar sits there) and the top left free of strong
  detail (desktop icons go there). Plasma scales the one picture to other
  screen sizes, so 1920 x 1080 needs no separate file.
- SVG files must be self-contained: no linked images, no web fonts.

### Where the files end up in the image

Made at build time by `60-desktop.sh`:

| Path in the image | Made from | Used by |
|---|---|---|
| `/usr/share/icons/hicolor/scalable/apps/linuxhint-logo.svg` | logo mark | icon name `linuxhint-logo`: About page, `LOGO=` in os-release, Welcome |
| `/usr/share/icons/hicolor/scalable/apps/linuxhint-start.svg` | start icon | icon name `linuxhint-start`: start button |
| `/usr/share/icons/hicolor/scalable/apps/start-here.svg` | start icon | the generic "start here" icon name |
| `/usr/share/icons/hicolor/scalable/apps/fedora-logo-icon.svg` | logo mark | old icon name some programs still ask for |
| `/usr/share/pixmaps/linuxhint-logo.svg`, `linuxhint-logo.png` (256 px) | logo mark | programs that want a file path |
| `/usr/share/pixmaps/linuxhint-logo-horizontal.png` (96 px high) | horizontal logo | anything that wants a wide logo |
| `/usr/share/pixmaps/system-logo-white.png` | white horizontal logo | Fedora's standard "system logo" path |
| `/usr/share/pixmaps/fedora-logo.png`, `fedora-logo-small.png`, `fedora-logo-sprite.svg` | logo mark | old file names some programs still ask for |
| `/usr/share/wallpapers/LinuxHint/contents/images/3840x2160.png`, `1920x1080.png` | light wallpaper | desktop, lock screen, login screen |
| `/usr/share/wallpapers/LinuxHintDark/contents/images/...` | dark wallpaper | desktop in the dark themes |
| `/usr/share/plasma/look-and-feel/org.linuxhint.*/contents/previews/` | wallpapers | pictures in Settings > Global Theme |

The files with "fedora" in their name contain our logo. The names are kept
because other software looks for them.

## Global themes and layouts

Four global themes (Plasma "look and feel" packages) in
`system_files/usr/share/plasma/look-and-feel/`:

| Id | Name in Settings | Colours | Layout |
|---|---|---|---|
| `org.linuxhint.desktop` (default) | LinuxHint | light | Windows-style |
| `org.linuxhint.dark.desktop` | LinuxHint Dark | dark | Windows-style |
| `org.linuxhint.mac.desktop` | LinuxHint Dock | light | Mac-style |
| `org.linuxhint.macdark.desktop` | LinuxHint Dock Dark | dark | Mac-style |

**Windows-style layout:** one taskbar attached to the bottom edge. From the
left: start menu, pinned apps (Files, Firefox, App Store, Terminal, Settings)
which also show open windows, then the tray (volume, network, battery and
the rest), the clock and a "show desktop" strip at the far right.

**Mac-style layout:** a thin bar at the top (start menu button, the menu of
the active window, tray, clock) and a centred, floating dock at the bottom
with the same pinned apps. The dock is as wide as its icons and moves out of
the way of windows that touch it. Window buttons move to the left (close,
minimise, maximise).

Each theme is made of:

- `metadata.json`: id and name.
- `contents/defaults`: Breeze style, colours, icons, cursor, our wallpaper.
- `contents/layouts/org.kde.plasma.desktop-layout.js`: the panels.
- `contents/layouts/defaults`: which side the window buttons are on.
- `contents/plasmoidsetupscripts/*.js`: puts our icon on the start button.

### Switching

```
plasma-apply-lookandfeel --apply org.linuxhint.mac.desktop --resetLayout
plasma-apply-lookandfeel --apply org.linuxhint.desktop --resetLayout
```

`--resetLayout` is what replaces the panels and moves the window buttons. It
also **removes the user's own panel and widget changes**, so ask before
running it for someone. Without `--resetLayout` only colours and style
change, which is the right way to go light or dark while keeping the layout:

```
plasma-apply-lookandfeel --apply org.linuxhint.dark.desktop
```

The desktop wallpaper only follows the theme when the layout is reset. To get
the dark wallpaper together with the dark colours on a Mac-style layout, use
`org.linuxhint.macdark.desktop` with `--resetLayout`.

`plasma-apply-lookandfeel --list` shows the installed themes. The same
choices are in Settings > Colours & Themes > Global Theme.

### What makes ours the default

| What | Where | Note |
|---|---|---|
| Global theme for new users | `/etc/xdg/kdeglobals`, `[KDE] LookAndFeelPackage` | `/etc/xdg` is read before Fedora's `/usr/share/kde-settings` profile, which names the Fedora theme |
| Themes used by automatic day/night switching | same file, `DefaultLightLookAndFeel`, `DefaultDarkLookAndFeel` | the switching itself stays off |
| Lock screen background | `/etc/xdg/kscreenlockerrc` | |
| Login screen background | `/usr/lib/plasmalogin/defaults.conf` (edited by the build) | the login manager is Plasma Login Manager, not SDDM |
| "Default" wallpaper link | `/usr/share/wallpapers/Default` now points to `LinuxHint` | Fedora pointed it at its own |
| About page logo | `/etc/xdg/kcm-about-distrorc`, `LogoPath=linuxhint-logo` | |
| Logo name in os-release | `LOGO=linuxhint-logo` | |
| Loading screen | `/etc/xdg/ksplashrc`, Breeze's | shows the Plasma logo, not Fedora's |
| Start menu favourites | `/etc/xdg/kicker-extra-favoritesrc` | Files, browser, Writer, Calc, Impress, App Store, Settings |

Packages: `fedora-logos` is swapped for `generic-logos`, and
`plasma-welcome-fedora` ("Welcome to Fedora!") is removed.
`plasma-lookandfeel-fedora` has to stay because `plasma-workspace` and
`plasma-setup` require it, so three themes named Fedora are still offered in
Settings > Global Theme. They are not used unless someone picks them.

## App names

English names only (`Name=` and `Name[en_GB]=`). Other languages keep their
translated names, and the description under the name (`GenericName`) is not
touched. Typing the old name in the start menu still finds the app, because
the search also looks at the program name.

| App | Shown as | File in `/usr/share/applications` |
|---|---|---|
| Discover | App Store | `org.kde.discover.desktop` |
| Dolphin | Files | `org.kde.dolphin.desktop` |
| System Settings | Settings | `systemsettings.desktop` |
| Konsole | Terminal | `org.kde.konsole.desktop` |
| KWrite | Text Editor | `org.kde.kwrite.desktop` |
| Okular | Document Viewer | `org.kde.okular.desktop`, `okularApplication_*.desktop` |
| Gwenview | Image Viewer | `org.kde.gwenview.desktop` |
| Spectacle | Screenshot | `org.kde.spectacle.desktop` |
| Ark | Archives | `org.kde.ark.desktop` |
| KCalc | Calculator | `org.kde.kcalc.desktop` |
| System Monitor | Task Manager | `org.kde.plasma-systemmonitor.desktop` |
| Welcome Center | Welcome | `org.kde.plasma-welcome.desktop` |
| Haruna | Video Player | `org.kde.haruna.desktop` |
| Elisa | Music | `org.kde.elisa.desktop` |
| Filelight | Disk Usage | `org.kde.filelight.desktop` |
| Skanpage | Scanner | `org.kde.skanpage.desktop` |
| Info Center | System Information | `org.kde.kinfocenter.desktop` |

"Task Manager" was chosen over "System Monitor" because that is the name a
Windows user types when a program hangs. It also answers to Ctrl+Shift+Esc
now (the stock Meta+Esc still works).

The build stops if one of these files is missing, so a package that was
renamed or dropped upstream is noticed at build time and not by a customer.
To rename another app, add a `rename_app` line in `60-desktop.sh`.

LibreOffice, Firefox and the rest keep their own names: people know them.

## Default apps

Installed in the image, so they work on a PC that has never been online:

| Need | App | Package |
|---|---|---|
| PDF and e-books | Document Viewer | `okular` |
| Pictures | Image Viewer | `gwenview` |
| Calculator | Calculator | `kcalc` |
| Documents, spreadsheets, slides | LibreOffice Writer, Calc, Impress | `libreoffice-writer`, `libreoffice-calc`, `libreoffice-impress`, plus `libreoffice-kf6` so the file dialogs and look match the desktop |
| Video | Video Player | `haruna` |
| Music | Music | `elisa-player` |

Already in the base image: Firefox, Files, Text Editor, Archives, Screenshot,
Scanner, Task Manager.

File types are tied to apps in `/etc/xdg/mimeapps.list`: web links to
Firefox, folders to Files, PDF to Document Viewer, pictures to Image Viewer,
plain text to Text Editor, Word/Excel/PowerPoint and OpenDocument files (and
CSV) to LibreOffice, zip and similar to Archives, video to Video Player,
music to Music. Without this file a text file could open in Writer and a
folder in Image Viewer, because those apps also claim the types. A user's
own choice is stored in the home folder and wins.

## Video and audio formats

Some common formats are covered by patents, and Fedora does not ship software
for them. This was checked on the real Fedora 45 packages (`ffmpeg-free`
9.0.2, the decoder library behind Video Player and Music, which Firefox
also uses for H.264 and AAC):

| Plays out of the box | Does not play out of the box |
|---|---|
| MP3, AAC, FLAC, Opus, Vorbis, WMA 2, AC-3, DTS | H.264 video (most MP4 files, phone videos, many downloads) |
| VP8, VP9, AV1, Theora (WebM, YouTube) | H.265 / HEVC video (newer phones, 4K files) |
| MPEG-2, MPEG-4 part 2 (older AVI, DivX-type files) | VC-1 / WMV3 (older Windows Media video), E-AC-3 audio |

So music is fine, and so is most web video. A typical MP4 from a phone or
camera will not play in Video Player on a fresh install.

Fedora's graphics drivers also have hardware decoding of H.264, H.265 and
VC-1 switched off, by the same policy. We did not re-test that.

Ways to add the missing formats, and where each stands:

- **VLC from the App Store (Flathub).** The Flathub build of VLC carries its
  own decoders, H.264 and H.265 included. The user downloads it from Flathub;
  we ship nothing that is patent-encumbered. This is the recommended route,
  and the Welcome app should offer it in one click.
- **Cisco's OpenH264.** Cisco pays the H.264 licence fees for copies of this
  decoder that are downloaded from Cisco. Fedora has the repository enabled
  by default (`fedora-cisco-openh264`), and installing `openh264`,
  `mozilla-openh264` and `gstreamer1-plugin-openh264` resolves cleanly: the
  placeholder package `noopenh264` in our image is replaced. It would make
  H.264 play in Video Player and Firefox, but not H.265. **We do not put it
  in the image**, because then we would be the ones distributing it and
  Cisco's licence would not cover those copies. The build refuses to
  continue if these packages end up in the image. The clean version of this
  route is for each PC to fetch it from Cisco after installation, which
  needs some thought on an image-based system (see "Later"). This reading of
  the licence is ours and should be confirmed before relying on it.
- **RPM Fusion** is not used.

## Behaviour defaults

Checked against Plasma 6.8.3 sources and the real Fedora 45 packages.

Already the default, nothing changed:

| Expectation | Why it already works |
|---|---|
| Double-click opens files and folders | Plasma 6 default, and Fedora's settings also say `SingleClick=false` |
| The Windows key opens the start menu | Plasma binds the Meta key to "Activate Application Launcher" |
| Windows key + E opens Files | `X-KDE-Shortcuts=Meta+E` in the Files launcher |
| Print Screen takes a screenshot | `X-KDE-Shortcuts=Print` in the Screenshot launcher |
| Alt+Tab switches windows | KWin default ("Walk Through Windows") |
| Windows key + I opens Settings | `X-KDE-Shortcuts=Meta+I` in the Settings launcher |
| Minimise, maximise and close buttons at the top right | KWin default |
| Desktop, Documents, Downloads, Pictures and so on in the home folder | `xdg-user-dirs` is installed and runs at first login |
| No wallet questions at the first Wi-Fi password | the login screen's PAM setup includes `pam_kwallet`, which creates and opens the wallet with the login password, silently |
| File indexing service enabled | `Indexing-Enabled` defaults to on |

Changed:

| What | Where | Why |
|---|---|---|
| Taskbar attached to the screen edge, not floating | layout script | stock Plasma floats the panel; an attached bar is what people expect |
| Pinned apps: Files, Firefox, App Store, Terminal, Settings | layout script | |
| Ctrl+Shift+Esc opens Task Manager | `org.kde.plasma-systemmonitor.desktop` | Windows habit |
| File search covers the home folder, by file name | `/etc/xdg/baloofilerc` | Fedora leaves the whole home folder out of the index, so the start menu finds no documents. We index names only, not contents, to stay light on older PCs. For full-text search set `only basic indexing=false` |
| File type associations | `/etc/xdg/mimeapps.list` | see "Default apps" |

Left alone on purpose:

- **NumLock at login.** The key is `NumLock` in group `[Keyboard]` of
  `kcminputrc` (0 = on, 1 = off, 2 = leave as it is, the default). We keep
  the default, which follows the PC's firmware setting. Forcing it on makes
  some older laptops without a separate number pad type digits where letters
  should be, and old hardware is a requirement for us. To force it on for a
  site with desktop keyboards, put `[Keyboard]` and `NumLock=0` in
  `/etc/xdg/kcminputrc`.
- **The wallet.** It could be switched off entirely with `[Wallet]` and
  `Enabled=false` in `/etc/xdg/kwalletrc`. Then no wallet dialog can ever
  appear, but saved Wi-Fi and app passwords are no longer protected by the
  login password, and some apps ask for their password every time. We keep
  it on. The one case where a dialog still appears is an account that logs
  in automatically without typing a password: there is no password to open
  the wallet with.

## Computer name

A fresh system should call itself `linuxhint`. It used to say `fedora`,
because the early start-up image (the initramfs, which the base system
provides ready-made) still contains Fedora's os-release, sets the name
before our system starts, and systemd keeps a name that is already set.

The fix is a kernel argument installed by the build in
`/usr/lib/bootc/kargs.d/20-linuxhint-hostname.toml`:
`systemd.set_credential=system.hostname:linuxhint`. systemd uses it only when
there is no `/etc/hostname`, so a name chosen in the first-start wizard or in
Settings always wins. Existing installations get the argument with their next
update.

## Boot splash

The spinner shown while starting is the stock Plymouth theme. It draws a
logo at the bottom of the screen if a file called `watermark.png` exists in
the theme folder. That file belonged to `fedora-logos` and is gone from the
installed system, but the initramfs has its own copy.

Until the initramfs is rebuilt, the build adds the kernel argument
`rd.plymouth=0` (`/usr/lib/bootc/kargs.d/21-linuxhint-boot-splash.toml`).
The splash then starts from the installed system a few seconds into the
boot, without the Fedora logo. Before that the screen shows the PC maker's
logo or stays dark. The price: on a PC with an encrypted disk, the password
is asked in plain text mode. There is no installer yet, so no such PCs exist.

## Later

- **Rebuild the initramfs in the image build** (`dracut` for the installed
  kernel, in the Containerfile, after all packages are in). That puts our
  os-release and the logo-free splash into it, and both kernel arguments
  above can then be removed. It is also the place for a branded boot splash:
  add a `watermark.png` (white logo, about 130 px high, transparent
  background) to `/usr/share/plymouth/themes/spinner/` before running dracut.
  It was left out here because a broken initramfs means a system that does
  not start, and it deserves its own tested change.
- **H.264 for the RPM apps:** decide how each PC gets Cisco's OpenH264 from
  Cisco (a first-start step, or moving the browser and player to Flatpak),
  and get the licence reading confirmed.
- **The Fedora global themes** still listed in Settings. Removing the
  package is not possible; hiding them needs a check that nothing falls back
  to them.
- **Accent colour.** The desktop highlight colour is still Breeze blue.
  `AccentColor` in `/etc/xdg/kdeglobals` could set it to the brand colour
  once that is final. Needs a look on a real screen first.
- **Unique computer names**, for offices with several PCs: systemd accepts
  `linuxhint-????` and fills in the question marks per machine.
- **LibreOffice in other languages:** only English is installed. Add
  `libreoffice-langpack-*` packages for the languages we sell into.
- **Real artwork:** logo, start icon, wallpapers, and a screenshot-based
  picture for each global theme in place of the generated sketches.
