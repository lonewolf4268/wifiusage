# WiFi Usage

A Flutter Linux desktop dashboard for the local [vnStat](https://humdi.net/vnstat/)
database. It shows today's / this month's WiFi usage, a live transfer rate,
hourly and daily charts, monthly history, an optional data-cap warning, and a
system-tray item (StatusNotifierItem) with the live rates in its tooltip.

## Features

- Today / This month / Live now cards
- Daily chart and last-24-hours chart, with Download / Upload / Total toggle
- Monthly history list
- Optional monthly data cap with progress bar and warnings
- One-click, rootless **Install dependencies** button when vnStat is missing
  (downloads the distro package into `~/.local`, writes the config/database,
  and enables the systemd user service)
- **Network card**: local IPv4, public IP, approximate location + ISP
- **Speed test** (download / upload / latency) with adaptive sample sizes
- System tray icon (tooltip = live down/up rate), minimize-to-tray and
  close-to-tray options

The Network card needs internet access: IP/location comes from
`ipinfo.io` and the speed test uses `speed.cloudflare.com`. No account or API
key is required.
- Theme control (System / Light / Dark), persisted between runs
- Auto-refresh every 30 s, live sampling every 2 s

## Requirements

- Linux with GTK 3 (already present on Fedora Workstation)
- `vnstat` installed and collecting data. This setup uses
  `/home/lonewolf/.local/bin/vnstat` and falls back to `vnstat` on `PATH`
  inside packaged builds.
- For the tray icon on **GNOME Shell**: the
  *AppIndicator and KStatusNotifierItem Support* extension must be enabled.
  KDE/Xfce provide a StatusNotifier host out of the box.

## Run during development

```bash
cd ~/StudioProjects/wifi_usage
flutter pub get
flutter run -d linux
```

## Release build

```bash
flutter build linux --release
./build/linux/x64/release/bundle/wifi_usage
```

A FUSE-free native install (used by the launcher on this machine) lives at
`~/.local/opt/wifi_usage`; the desktop entry points there. For compatibility
with launchers cached before that change, `~/Apps/wifi_usage.AppImage` is a
small shim that starts the same native binary. The untouched portable image
is `~/Apps/wifi_usage-portable.AppImage`.

## Run the AppImage

Type-2 AppImages need `libfuse.so.2`. Fedora 45 only ships libfuse3 by
default, so either install it:

```bash
sudo dnf install fuse-libs
```

or run without FUSE:

```bash
./wifi_usage-*.AppImage --appimage-extract-and-run
```

## Build the AppImage

Tools live in `~/tools/`:

- `~/tools/appimage/ld/` — extracted linuxdeploy
- `~/tools/appimage/ai/` — extracted appimagetool
- `~/tools/squashfs-tools/mksquashfs` — from Fedora's `squashfs-tools` RPM
- `~/tools/patchelf/patchelf` — from Fedora's `patchelf` RPM

Then:

```bash
./packaging/build_appimage.sh
# -> build/wifi_usage-<version>-x86_64.AppImage
```

Run it directly (`./wifi_usage-*.AppImage`) or without FUSE support:

```bash
./wifi_usage-*.AppImage --appimage-extract-and-run
```

## Settings

Persisted at `~/.config/wifi_usage/settings.json`:

```json
{
  "monthlyCapBytes": 107374182400,
  "warnPercent": 80,
  "startInTray": false,
  "closeToTray": true,
  "themeMode": "system"
}
```
