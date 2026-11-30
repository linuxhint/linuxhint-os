# Branding and desktop defaults

How LinuxHint OS gets its look, its layout, its app names and its default
apps, and how to change any of it. Everything described here is built by
`build_files/60-desktop.sh` and `build_files/90-initramfs.sh` from files
under `system_files/`.

The logo is the real LinuxHint logo: a winking face between curly braces
with a light bulb at the top right, and the wordmark `<linuxhint/>`. The
LinuxHint name and logo are trademarks of LinuxHint and are not covered by
the licence of this repository. Use them to refer to LinuxHint and
LinuxHint OS; do not use them for a modified system or another product
without permission.

## Palette

Taken from the logo files. The bulb gives the accent colour.

| Name | Hex | Used for |
|---|---|---|
| Orange (accent) | `#FA7100` | the bulb of the mark, start button, glow, accent colour of the desktop, warm corner of the wallpapers |
| Wordmark orange | `#FF6E00` | "linux" in the wordmark (only inside the logo files) |
| Orange light | `#FFA347` | the bulb at its brightest in the start-up animation, centre of the glow |
| Black | `#000000` | braces, face and "hint/>" on light backgrounds |
| White | `#FFFFFF` | the same on dark backgrounds |
| Night | `#0B0D10` | background of the boot splash and of the loading screen |
| Tile | `#14171C` | rounded tile behind the mark in the app icon |
| Dark wallpaper | sky `#080C26` to `#34124F`, dunes from `#7A1E6C` over `#D1403A` to `#10081E` | evening dunes: dark wallpaper, login and lock screen |
| Light wallpaper | sky `#E9EFFA` to `#FFE9D6`, dunes from `#FFD3B0` over `#F27A5E` to `#8E3C7E` | morning dunes: light wallpaper |
| Light surfaces | window `#F6F4F2`, content `#FFFFFF`, text `#1F1D24` | colour scheme LinuxHint Light |
| Dark surfaces | window `#1E1B26`, content `#17151E`, text `#EEEAF4` | colour scheme LinuxHint Dark, terminal |

The colours are set in three places: at the top of
`branding/make-assets.sh`, at the top of
`branding/wallpapers/render-wallpapers.sh`, and the accent colour as
`AccentColor=250,113,0` (see "Accent colour" below). The boot splash script
and `Splash.qml` repeat the Night background.

## Brand files

Sources live in `branding/`. The image build can only see `system_files/`
and `build_files/`, so it reads the copies in
`system_files/usr/share/linuxhint/branding/`, which `branding/sync.sh` keeps
identical to the sources (`branding/sync.sh --check` reports differences).

There is no vector original of the logo, only PNG files. The files in
`branding/logo/` are smaller copies of those originals; everything else is
derived from them.

| File (in `branding/`) | What it is | Size |
|---|---|---|
| `logo/linuxhint-mark.png` | The mark alone, black with the orange bulb, for light backgrounds | 1024 x 766 |
| `logo/linuxhint-mark-white.png` | The mark with white braces and face, orange bulb, for dark backgrounds | 1024 x 766 |
| `logo/linuxhint-logo-full.png` | Mark above the wordmark, for light backgrounds | 1600 x 746 |
| `logo/linuxhint-logo-full-white.png` | The same for dark backgrounds | 1600 x 747 |
| `logo/linuxhint-icon.png` | App icon: the white mark on a dark rounded tile, readable on any background | 512 x 512 |
| `logo/linuxhint-start.png` | Start button: the bulb with its rays | 256 x 256 |
| `logo/linuxhint-start-small.png` | Start button below 32 px: the bulb without rays | 256 x 256 |
| `wallpapers/render-wallpapers.sh` | The recipe that draws the wallpapers | script |
| `make-assets.sh` | Makes every derived picture from the logo | script |
| `sync.sh` | Copies `logo/` and `wallpapers/` into `system_files/` | script |

How the derived logo files are made:

- **White mark:** every pixel of the mark that is not orange is turned
  white. The original has pure colours with a soft transparent edge, so only
  the colour changes and the edge stays as it was. Checked on a dark
  background: no dark fringe.
- **Start button:** the full mark cannot be read at 22 px (the panel draws
  the button at 22 to 32 px). Test pictures at 22, 32 and 48 px on a light
  and on a dark panel showed that the bulb alone stays clear: one bold shape
  in one colour that works on both. With its rays it reads well from 32 px
  up; below that the rays turn into specks, so the small sizes use the bulb
  without rays.
- **App icon:** black braces would disappear on a dark About page and white
  ones on a light page, so the icon carries its own dark tile.

### When the logo changes

1. Put the new original files in a folder, under the names the designer's
   export uses today: `Asset 10@4x.png` (mark), `Asset 9@4x.png` (full logo
   for light backgrounds), `Asset 8@4x.png` (full logo for dark backgrounds).
2. Run the generator in the same kind of container the image is built from,
   so the result does not depend on the computer:

   ```
   podman run --rm -v "$PWD":/repo -v /path/to/originals:/originals:ro \
       quay.io/fedora/fedora:45 sh -c \
       'dnf5 -y -q install ImageMagick && /repo/branding/make-assets.sh --from /originals'
   ```

   Without `--from` it rebuilds everything from `branding/logo/` as it is.
   Add `--mock DIR` to also get preview pictures of the boot splash.
3. If the bulb moved inside the mark, change its position (82.56 % from
   the left, 23.41 % from the top of the mark today) in the four files that
   use it: `make-assets.sh`, `linuxhint.script`, `Splash.qml` and
   `render-wallpapers.sh`. The preview picture command in `60-desktop.sh`
   uses fixed pixel positions worked out from the same numbers.
4. Look at the pictures, then commit `branding/` and `system_files/`.

`make-assets.sh` writes the files in `branding/logo/`, the boot splash
pictures in `system_files/usr/share/plymouth/themes/linuxhint/`, the loading
screen pictures in
`system_files/usr/share/plasma/look-and-feel/org.linuxhint.desktop/contents/splash/images/`,
and runs `sync.sh`. The same input gives the same files.

### Wallpapers

The wallpapers are not stored as pictures. `render-wallpapers.sh` draws
them during the image build at 3840 x 2160 (a 1920 x 1080 copy is made as
well), which keeps megabytes of images out of the repository.

- **LinuxHint** (light) and **LinuxHint Dark**: soft dunes in front of a
  low sun. Morning for light: pale sky, peach and coral dunes. Evening for
  dark: indigo sky, violet and ember dunes. No logo, no text. The upper
  left is calm for desktop icons and the lowest dune is the darkest, so the
  bar sits well on it.
- **LinuxHint Login**: the dark wallpaper with a small mark in the bottom
  right corner, its bulb glowing. Used by the login and the lock screen. The
  corner was chosen because the clock, the user picture and the buttons of
  those screens are elsewhere.

To look at a change: `branding/wallpapers/render-wallpapers.sh /tmp/wp 1920 1080`.

To use a ready-made picture instead, put it in `branding/wallpapers/` as
`linuxhint-wallpaper-light`, `-dark` or `-login` with the ending `.png` or
`.jpg`, 3840 x 2160 pixels, and run `branding/sync.sh`. It then wins over
the drawn one.

### Where the files end up in the image

Made at build time by `60-desktop.sh`, with ImageMagick, which is part of
the base system (`librsvg2-tools` is no longer installed):

| Path in the image | Made from | Used by |
|---|---|---|
| `/usr/share/icons/hicolor/<size>/apps/linuxhint-logo.png` (16 to 512 px) | app icon | icon name `linuxhint-logo`: About page, `LOGO=` in os-release, Welcome |
| `/usr/share/icons/hicolor/<size>/apps/linuxhint-start.png` | bulb | icon name `linuxhint-start`: start button |
| `/usr/share/icons/hicolor/<size>/apps/start-here.png`, `.../places/start-here.png` | bulb | the generic "start here" icon name |
| `/usr/share/icons/hicolor/<size>/apps/fedora-logo-icon.png` | app icon | old icon name some programs still ask for |
| `/usr/share/pixmaps/linuxhint-logo.png` (256 px) | app icon | programs that want a file path |
| `/usr/share/pixmaps/linuxhint-mark.png`, `linuxhint-mark-white.png` (512 px wide) | mark | the same |
| `/usr/share/pixmaps/linuxhint-logo-full.png`, `linuxhint-logo-full-white.png` (192 px high) | full logo | anything that wants the logo with its wordmark |
| `/usr/share/pixmaps/system-logo-white.png` | white full logo | the standard "system logo" path |
| `/usr/share/pixmaps/fedora-logo.png`, `fedora-logo-small.png`, `fedora-logo-sprite.svg` | app icon | old file names some programs still ask for |
| `/usr/share/wallpapers/LinuxHint/contents/images/3840x2160.jpg`, `1920x1080.jpg` | drawn | desktop |
| `/usr/share/wallpapers/LinuxHintDark/contents/images/...` | drawn | desktop in the dark themes |
| `/usr/share/wallpapers/LinuxHintLogin/contents/images/...` | drawn | login screen, lock screen |
| `/usr/share/plasma/look-and-feel/org.linuxhint.*/contents/previews/` | wallpapers, splash pictures | pictures in Settings > Global Theme and Splash Screen |

The files with "fedora" in their name contain our logo. The names are kept
because other software looks for them. The drawings that `generic-logos`
ships under the names `start-here` and `fedora-logo-icon` are removed.

## Start-up: the glowing bulb

From power button to desktop the same picture is on screen three times: a
dark background with the mark in the middle. The bulb of the mark is the
light source. An orange halo behind it slowly grows and fades, about once
every five seconds, and the bulb itself gets a little lighter with it. No
text, no spinner. The idea and the drawing are our own.

All three places stack the same three pictures:

| Picture | What it is |
|---|---|
| `glow.png` | soft orange halo, a square twice as wide as the mark, centred on the bulb. Stored at 512 px and stretched: a blur has no detail to lose |
| `mark*.png` | the white mark with the orange bulb, steady |
| `lit*.png` | a lighter orange that covers only the bulb and its rays |

The halo moves between 42 % and 100 % opacity and the lit bulb between 0 and
60 %, on a smooth curve. Only opacity changes; nothing moves or spins.

### 1. Boot splash (Plymouth)

Theme `linuxhint` in `/usr/share/plymouth/themes/linuxhint/`, a Plymouth
"script" theme (`linuxhint.plymouth`, `linuxhint.script` and the pictures).

- The mark fades in, the bulb switches on, then the breathing starts.
- Three sizes of the mark (240, 320, 640 px wide) are stored and the script
  picks one by screen size, so fine lines are never rescaled.
- The halo is redrawn about 17 times a second, not 50, to stay light on old
  PCs.
- **Disk password:** the mark stays, the prompt text and a rounded box with
  one dot per typed character appear below it, and the glow holds still
  while typing. Questions and one-line messages (for example from a disk
  check) are shown the same way. These use Plymouth's standard callbacks
  (`display_normal`, `display_password`, `display_question`, `message`).
- A thin progress line appears only while a system update reports its
  progress. A normal start has no progress bar.
- Esc shows the text log as usual.

What makes it appear:

| What | Where |
|---|---|
| The plugin for script themes | package `plymouth-plugin-script` (140 kB), installed by `90-initramfs.sh` |
| Default theme | `plymouth-set-default-theme linuxhint`, which writes `Theme=linuxhint` to `/etc/plymouth/plymouthd.conf`. Both `plymouthd` and the dracut module read that file before `/usr/share/plymouth/plymouthd.defaults` |
| The theme inside the initramfs | `90-initramfs.sh` rebuilds the initramfs; dracut's plymouth module copies the default theme, its plugin and a font for the prompt text |
| Splash switched on | kernel arguments `rhgb quiet` in `/usr/lib/bootc/kargs.d/10-linuxhint-boot-splash.toml`. Fedora's desktop image does not set them itself |

The earlier workaround, the kernel argument `rd.plymouth=0`, is gone.

The firmware logo of the PC maker is no longer kept on screen during the
start (Fedora's stock theme does that); our dark screen replaces it as soon
as the graphics driver is up.

### 2. The initramfs

The boot splash is drawn from the initramfs, the small system the kernel
starts first. The one that comes with the base image was built by Fedora, so
it has Fedora's splash and Fedora's os-release. `build_files/90-initramfs.sh`
builds it again at the end of the image build:

```
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$KVER" --reproducible -v \
    --add ostree -f /usr/lib/modules/$KVER/initramfs.img
chmod 0600 /usr/lib/modules/$KVER/initramfs.img
```

This is the call Universal Blue uses for its Fedora images
([ublue-os/main, build_files/initramfs.sh](https://github.com/ublue-os/main/blob/main/build_files/initramfs.sh)),
and it has the same arguments Fedora used for the stock initramfs (they are
recorded inside it). The base image expects this: it ships
`/usr/lib/dracut/dracut.conf.d/20-atomic-bootc-ostree.conf`, which adds the
`ostree` and `bootc` modules "so the system is actually bootable when
derived container builds regenerate the initramfs". As in
[Aurora's script](https://github.com/ublue-os/aurora/blob/main/build_scripts/base/19-initramfs.sh),
the lines of os-release that change with every build are left out of the
copy inside the initramfs, so an unchanged kernel gives an unchanged
initramfs and updates do not download it again every time.

Because a broken initramfs means a PC that does not start, the script
checks its own result and stops the build if:

- a dracut module that the stock initramfs had is missing from the new one,
- `systemd`, `ostree-prepare-root`, `plymouthd`, the script plugin, the
  graphics renderer, the theme files or the kernel modules are missing,
- `bootc` or `tpm2-tss` are installed as dracut modules but not included,
- the initramfs does not name `linuxhint` as its theme or does not carry
  our os-release,
- the file is implausibly small.

### 3. Loading screen (between login and desktop)

`contents/splash/Splash.qml` in the global theme `org.linuxhint.desktop`,
with its pictures in `contents/splash/images/`. One implementation: the
other three global themes name it in their `defaults`
(`[ksplashrc][KSplash] Theme=org.linuxhint.desktop`), and
`/etc/xdg/ksplashrc` is set to it by the build for accounts that never
applied a theme. It appears once in Settings > Splash Screen, as
"LinuxHint".

The structure follows Breeze's `Splash.qml` of Plasma 6.8: a root rectangle
with the `stage` property that `ksplashqml` counts up, and the intro
starting at stage 2. It uses only `QtQuick`, and animates with
`OpacityAnimator`, which keeps running smoothly while the desktop loads.
Being plain pictures and opacity, it also works without a graphics card (in
a virtual machine).

### 4. Login and lock screen

Static: the **LinuxHint Login** wallpaper (dark, small glowing mark in the
corner). Set in `/usr/lib/plasmalogin/defaults.conf`, the documented place
for a distributor's default, and in `/etc/xdg/kscreenlockerrc`. Both are
written by `60-desktop.sh`.

## The look in one place

Everything a person sees is meant to read as one design: soft dunes at sunrise (light) or dusk (dark), neutral surfaces, and the orange of the logo for whatever is selected or switched on.

| Part | What it is | Where it is set |
|---|---|---|
| Wallpapers | Morning and evening dunes, drawn at build time | `branding/wallpapers/render-wallpapers.sh` |
| Colours | LinuxHint Light and LinuxHint Dark, our own schemes with no Breeze blue | `system_files/usr/share/color-schemes/` |
| Text | Inter everywhere, JetBrains Mono for code and the terminal | `/etc/xdg/kdeglobals`, `/etc/fonts/conf.d/48-linuxhint-fonts.conf` |
| Icons | Papirus, with folders and the Files icon switched to orange | `build_files/62-look.sh` |
| Bar | One floating, see-through bar at the bottom with the start menu and apps in the middle (Windows-style), or a top bar and a dock (Mac-style) | the layout scripts in each global theme |
| Windows | No hard outline, deep soft shadow, title in the middle, three buttons on the right | `/etc/xdg/breezerc`, `/etc/xdg/kwinrc` |
| Terminal | Profile "LinuxHint": evening colours, slightly see-through | `system_files/usr/share/konsole/` |
| First-start wizard | The same wallpapers as the desktop | `build_files/85-first-boot.sh` |
| Installer | Dark title bar, mark, orange buttons | `live/branding.css` |

The widget style is still Plasma's own (Breeze) because it is the one every KDE program is tested with. Dark colours always come with the evening wallpaper and light colours with the morning one; the Welcome app switches both together.

## Accent colour

The desktop accent colour is the orange of the bulb. The key is
`AccentColor` in group `[General]` of `kdeglobals` (it is the key the
Colours settings page stores; value `250,113,0`). It is set in two places:

- in `[kdeglobals][General]` of each global theme's `contents/defaults`,
- in `/etc/xdg/kdeglobals`, appended by `60-desktop.sh`.

How Plasma 6.8 treats it, read from its sources: the accent is not looked
up while programs run. It is mixed into the colour scheme at the moment a
colour scheme or global theme is **applied**
(`applyScheme` in `kcms/colors/colorsapplicator.cpp` reads `AccentColor`
from kdeglobals), and the result is saved in the user's settings. The code
that applies a global theme does not read `AccentColor` from the theme's
`defaults`, so today the entry in `/etc/xdg/kdeglobals` is the one that has
an effect, and the entries in `defaults` are there for the day Plasma does.

In practice: a new account shows the stock blue highlight until a theme or
colour scheme is applied for the first time, for example by choosing a
layout in Welcome or switching to dark. From then on highlights are orange.
See "Later" for making it orange from the first second.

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
- `contents/defaults`: Breeze style, colours, accent colour, icons, cursor,
  our wallpaper, our loading screen.
- `contents/layouts/org.kde.plasma.desktop-layout.js`: the panels.
- `contents/layouts/defaults`: which side the window buttons are on.
- `contents/plasmoidsetupscripts/*.js`: puts our icon on the start button.
- `contents/splash/` (only in `org.linuxhint.desktop`): the loading screen
  all four use. See "Start-up: the glowing bulb".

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
| Lock screen background | `/etc/xdg/kscreenlockerrc` (edited by the build) | the LinuxHint Login wallpaper |
| Login screen background | `/usr/lib/plasmalogin/defaults.conf` (edited by the build) | the same picture. The login manager is Plasma Login Manager, not SDDM |
| "Default" wallpaper link | `/usr/share/wallpapers/Default` now points to `LinuxHint` | Fedora pointed it at its own |
| About page logo | `/etc/xdg/kcm-about-distrorc`, `LogoPath=linuxhint-logo` | |
| Logo name in os-release | `LOGO=linuxhint-logo` | |
| Loading screen | `/etc/xdg/ksplashrc` (edited by the build) | ours, from `org.linuxhint.desktop` |
| Accent colour | `/etc/xdg/kdeglobals`, `[General] AccentColor` (added by the build) | see "Accent colour" |
| Boot splash | `/etc/plymouth/plymouthd.conf`, `Theme=linuxhint` (written by the build) | see "Start-up: the glowing bulb" |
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
because the initramfs that came with the base system contained Fedora's
os-release, set the name before our system started, and systemd keeps a
name that is already set.

The rebuilt initramfs carries our os-release with
`DEFAULT_HOSTNAME="linuxhint"`. Started on its own in an emulator, it
reported the name `linuxhint` (see "What was tested"). That is the proper
fix.

The earlier fix is still in place as a second line of defence: the kernel
argument `systemd.set_credential=system.hostname:linuxhint` in
`/usr/lib/bootc/kargs.d/20-linuxhint-hostname.toml`. systemd uses it only
when there is no `/etc/hostname`, so a name chosen in the first-start wizard
or in Settings always wins. Remove it (the block in `60-desktop.sh`) once a
start of the real image has shown the right name without it.

## What was tested, and what was not

Tested on a developer machine (Apple Silicon, so everything below is
aarch64), in a `quay.io/fedora/fedora:45` container:

- `90-initramfs.sh` as it is, against a container that mirrors the base
  image where it matters: same kernel (7.3.6-300.fc45), the four
  `dracut.conf.d` files of Fedora Kinoite 45, and the stock Kinoite
  initramfs in place (taken from the published image). The new initramfs
  has exactly the same 55 dracut modules as the stock one. `lsinitrd` shows
  the theme files, `script.so`, `label-freetype.so` with a font, `plymouthd`,
  `drm.so`, `ostree-prepare-root`, `bootc`'s `initramfs-setup`, systemd,
  `Theme=linuxhint` and our os-release inside it.
- That initramfs and its kernel were started in QEMU (emulated, no disk).
  The kernel and systemd came up, Plymouth started and drew the theme, and
  screenshots were taken of the breathing glow, a message, the password
  prompt (typed text came back correctly), a question and the update
  progress line. The host name inside was `linuxhint`.
- The logo and wallpaper part of `60-desktop.sh` with Fedora 45's
  ImageMagick; the pictures were looked at.
- `Splash.qml`: `qmllint` (Qt 6.11.2) reports nothing. The real
  `ksplashqml` of Plasma 6.8.3 was run in test mode (`ksplashqml --test
  --nofork`) on a virtual 1920 x 1080 screen, with only a `ksplashrc`
  naming `org.linuxhint.desktop` to tell it what to load, as on the
  installed system. It loaded the theme without errors and the frames show
  the mark and the glow.
- `shellcheck` on every script.

Not tested here, and left to the CI build and boot:

- The complete image build, on x86_64 and aarch64.
- A full start from disk of the real image with the new initramfs (finding
  the root file system, switching to it). The emulator test stops where the
  disk would be needed.
- x86_64 altogether.
- The boot splash on real hardware: timing, very old graphics cards,
  several screens, 4K.
- The loading screen, login screen and lock screen inside a real Plasma
  session, and the look of the orange accent colour on a real screen.
- A real encrypted disk. The prompt was driven with `plymouth
  ask-for-password`, which is the same path, but no installer creates such
  disks yet.

Note for the CI boot test: it adds `console=ttyS0` to the kernel command
line, and Plymouth then shows text on all consoles and no graphical splash.
To see the splash in a CI screenshot, add `plymouth.ignore-serial-consoles`
to that test command line. This does not affect real PCs.

## Later

- **Orange accent from the first second.** Ship two colour schemes
  (Breeze Light and Breeze Dark with the accent already mixed in) under
  `/usr/share/color-schemes/` and name them in the global themes'
  `defaults`. Needs a look on a real screen first.
- **Remove the host name kernel argument** once the real image has been
  seen to call itself `linuxhint` without it.
- **A vector version of the logo.** With an SVG the icons would be sharp at
  any size and the PNG steps could go.
- **H.264 for the RPM apps:** decide how each PC gets Cisco's OpenH264 from
  Cisco (a first-start step, or moving the browser and player to Flatpak),
  and get the licence reading confirmed.
- **The Fedora global themes** still listed in Settings. Removing the
  package is not possible; hiding them needs a check that nothing falls back
  to them.
- **Unique computer names**, for offices with several PCs: systemd accepts
  `linuxhint-????` and fills in the question marks per machine.
- **LibreOffice in other languages:** only English is installed. Add
  `libreoffice-langpack-*` packages for the languages we sell into.
- **A screenshot-based picture for each global theme** in place of the
  generated sketches.
