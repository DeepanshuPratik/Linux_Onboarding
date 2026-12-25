# Linux Onboarding

A first-run onboarding tool for Linux distributions — the equivalent of the
"Get Started" experience Windows and macOS ship, built so any distro can put
its own name, look and content on it.

It opens with a welcome page, walks through a few slides the distro authors,
and then offers interactive workflows that teach keyboard shortcuts by
prompting for one at a time and waiting until the user actually presses it. The
real action happens when they do, so the shortcut is learned by using it rather
than by reading a table.

Originally written for [Regolith Linux](https://regolith-desktop.com), which
remains the reference branding shipped in this repository.

## Install from source

The app is a native Vala/GTK3 application built with Meson. It has no binary
release channel the project publishes — you build it from this repository, or
a distro builds and ships it (see [For distro maintainers](#for-distro-maintainers)).

### 1. Install the build dependencies

Everything below is needed at build time. The `-dev`/`-devel` packages pull in
the runtime libraries too, so installing the build list is also installing the
runtime.

**Debian / Ubuntu** (Ubuntu 24.04 or later):

```bash
sudo apt install meson ninja-build valac python3 \
  libglib2.0-dev libjson-glib-1.0-dev libgdk-pixbuf-2.0-dev \
  libgtk-3-dev libhandy-1-dev libgee-0.8-dev libgtk-layer-shell-dev \
  libx11-dev libwebkit2gtk-4.1-dev
```

`libwebkit2gtk-4.1-dev` comes from **universe** on Ubuntu — enable it with
`sudo add-apt-repository universe` if the package is not found. There is no
`4.0` package on Ubuntu 24.04 and later; it must be **`4.1`**.

On Debian, the same packages apply (`libjson-glib-1.0-dev` is `libjson-glib-dev`
on older releases).

**Fedora / RHEL-family:**

```bash
sudo dnf install meson ninja-build vala \
  glib2-devel json-glib-devel gdk-pixbuf2-devel gtk3-devel \
  libhandy-devel libgee-devel gtk-layer-shell-devel libX11-devel \
  webkit2gtk4.1-devel
```

**Arch Linux:**

```bash
sudo pacman -S --needed meson ninja vala base-devel \
  glib2 json-glib gdk-pixbuf2 gtk3 libhandy libgee gtk-layer-shell \
  libx11 webkit2gtk-4.1
```

### 2. Configure, build, test

```bash
meson setup build
meson compile -C build
meson test -C build     # optional, but does not take long
```

This builds brand-agnostic: branding is a separate package now, read from disk
at runtime rather than compiled in (see
[docs/DISTRO-GUIDE.md](docs/DISTRO-GUIDE.md)). The example brandings and their
workflows are not part of this build.

While developing, use a dev build instead. It loads the example that suits the
desktop you are on, straight from `example/branding/`:

```bash
meson setup build-dev -Ddev=true
meson compile -C build-dev
./build-dev/linux-onboarding
```

Do not install or package a dev build: it reads from this source tree. To see a
particular branding, in either build:

```bash
LINUX_ONBOARDING_BRANDING_DIR="$(pwd)/example/branding/regolith" ./build/linux-onboarding
```

### 3. Install

```bash
sudo meson install -C build
```

This installs the binary plus a launcher entry and icon named for the
application id `org.linux.Onboarding`. To remove again:

```bash
sudo ninja -C build uninstall
```

### 4. Run

```bash
linux-onboarding          # installed by meson install
# or, without installing:
./build/linux-onboarding
```

Validate a set of workflows without launching the UI:

```bash
./build/linux-onboarding --check-workflows
```

### Optional runtime tools

Practice dispatches shortcuts by triggering their real bindings. Which external
tool that needs depends on the desktop:

| Desktop | Tool | Debian/Ubuntu package |
|---|---|---|
| Any X11 session | `xdotool` | `xdotool` |
| Wayland (when the app synthesises instead of resolving) | `ydotool` + its daemon `ydotoold` | `ydotool` |
| sway | `swaymsg` | ships with the `sway` package |
| i3 | `i3-msg` | ships with the `i3` package |

The app checks for these at runtime and degrades honestly: a missing
dispatcher tool disables that desktop's practice (the workflows still show as a
reference card) rather than failing silently.

## For distro maintainers

Everything the user sees is replaceable, and it ships as **its own package**:
this repository builds a brand-agnostic core, and your branding is a separate
package that depends on it. Copy one of `example/branding/*/` to start, edit
`branding.conf`, `theme.css`, the logo and the HTML slides, then package the
result to install at:

```
/usr/share/linux-onboarding/branding/<your-name>/    branding.conf, theme.css, logo.png, welcome.html, slides/, workflows/
/etc/linux-onboarding/branding                       one line: <your-name>
```

That pointer file is what tells a shared `linux-onboarding` binary which
branding is active — your package writes it, and depends on `linux-onboarding`
the way any add-on package depends on what it extends.

**→ [docs/DISTRO-GUIDE.md](docs/DISTRO-GUIDE.md)** covers the directory layout,
`branding.conf`, the theming contract, the workflow JSON schema, how workflows
are matched to the desktop, and how to lay out a marketplace repository.

## Which desktops are supported

| Desktop | Interactive practice |
|---|---|
| sway | Yes — WM binding mode + IPC, no input grab |
| i3 | Yes — WM binding mode + IPC; keys synthesized (no resolver) |
| Any X11 session | Yes — keyboard-only seat grab |
| GNOME on Wayland | Yes* — keyboard-only seat grab → `zwp_keyboard_shortcuts_inhibit_v1` |
| KDE (KWin) on Wayland | Yes*† — same grab; bindings read from `kglobalshortcutsrc` |

\* GNOME now ships a workflow set — `example/branding/gnome/workflows/` —
every step resolving to a real GNOME action. KDE is **unauthored**: the
platform is implemented, but no example branding bundles a workflow set for
it, so practice has nothing to teach there until someone authors one.

† KDE has **never been run on a Plasma machine**. The observer and dispatcher are
the ones GNOME uses, and KWin has honoured the shortcuts inhibitor since Plasma
5.20; the resolver's parsing is covered by tests. Treat it as implemented and
unverified rather than as known-working.

Where practice is unavailable the app says so plainly and presents the same
workflows as a reference card. Branding, slides and the catalogue work
everywhere.

## How it fits together

```
src/
├── platforms/     per-desktop code; each implements a subset of five contracts
│   ├── seatgrab/  the keyboard-only grab and replay dispatch, shared by three
│   ├── sway/      binding mode + IPC observation, resolution, dispatch
│   ├── x11/       X11 window placement, composing seatgrab/
│   ├── gnome/     GSettings resolution, composing seatgrab/
│   ├── kde/       kglobalshortcutsrc resolution, composing seatgrab/
│   ├── wayland/   generic Wayland window placement
│   ├── platform.vala     the Platform interface
│   └── registry.vala     the compile-time ordered platform list
├── keys/          key parsing, safe keysym shapes, the binding-mode sanitiser
├── branding/      the active distro identity, read from disk at runtime
├── slides/        WebKit-rendered featured slides
├── workflows/     workflow model, tolerant parser, layered discovery
├── flow/          the catalogue and the step-by-step practice page
└── intro/         the welcome page
```

`platforms/` is the part worth knowing about. Detecting that a shortcut was
pressed differs enough between desktops that it cannot be one code path, so the
app is built around five **capability contracts** — `SessionProbe`,
`ShortcutObserver`, `BindingResolver`, `ActionDispatcher`, `WindowPlacer` — and
each desktop family implements the subset it can. The registry walks a
**compile-time ordered list** of platforms and, for each capability, takes the
first one that claims the session and offers a working implementation:

- **sway / i3** write a binding mode into the WM's `config.d` and subscribe to
  binding events over IPC. Keys are bound to `nop` inside the mode, so a press
  is observed without the WM acting on it, and the app then performs the real
  action itself by resolving what the key is normally bound to. No input grab,
  so the rest of the desktop stays usable.
- **X11** grabs the seat and reads GTK key events.
- **GNOME / KDE on Wayland** use the same keyboard-only seat grab, which GTK3
  turns into the `zwp_keyboard_shortcuts_inhibit_v1` request — the compositor
  then feeds the app the key presses.

Two decisions worth reading in `docs/adr/`: the keyboard-only grab and why the
grab can never re-assert itself (`0001`), and the compile-time registry over
runtime plugins (`0002`).

## Adding a desktop

Create one directory under `src/platforms/`, add one line to the registry's
list in `src/platforms/registry.vala`, and one `subdir()` to
`src/platforms/meson.build`. No shared code changes. The platform declares which
session it owns and returns whichever of the five contracts it implements; the
rest fall through to the next platform. Worked example and the full contract:
**→ [docs/DISTRO-GUIDE.md](docs/DISTRO-GUIDE.md)**.

## Screenshots

The welcome page the user sees when the deck first opens, for each of the
five drop-in brandings in `example/branding/`. The carousel window is cropped
from a 1280×800 Xephyr run at the deck's native 900×620.

| | |
|---|---|
| ![Regolith welcome — the shipped reference: dark deck, hexagonal R mark, blue Get Started pill](docs/screenshots/regolith-welcome.png) | ![GNOME welcome — light surface, Ubuntu-style circle, Adwaita-blue pill](docs/screenshots/gnome-welcome.png) |
| ![sway welcome — terminal hero showing ~/.config/sway/config as the brand mark](docs/screenshots/sway-welcome.png) | ![X11 welcome — the fallback deck, with a large white X glyph and an honest "this isn't a desktop" intro](docs/screenshots/x11-welcome.png) | |

The deck the project itself is built against is `regolith/`. The others
ship as sibling brandings — see [example/branding/README.md](example/branding/README.md).

## Licence

Apache 2.0. See [LICENSE](LICENSE).
