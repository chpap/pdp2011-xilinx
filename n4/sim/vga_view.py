#!/usr/bin/env python3
"""Simulated VGA screen, fed through a pipe while an HDL simulation runs.

    python3 sim/vga_view.py SOURCE [--scale N] [--png FILE] [--headless]
    python3 sim/vga_view.py --check         # can this Python open the window?
    python3 sim/vga_view.py --find-python   # print a Python that can

SOURCE is a named pipe or file written by sim/vga_monitor.vhd, or - for stdin
(e.g. `sh sim/run-sim.sh 120ms | python3 sim/vga_view.py -`, also out of docker).
A SOURCE that does not exist is created as a named pipe, and the viewer waits
for the simulation to open it.

Stream format, one record per visible line (see sim/vga_monitor.vhd):
2 bytes line number, 2 bytes width, 2 bytes height (all big endian), then
width x 3 bytes R, G, B (0..255). The window takes its size from the stream.
Pixels the simulation had as U/X/Z arrive as magenta.

The picture is shown in a GTK 3 or GTK 4 window (PyGObject) as it is drawn,
line by line. VGA_VIEW_GTK=4 prefers GTK 4. --png saves every completed frame
(FILE may contain {n} for the frame number); with --headless no window is
opened (only GdkPixbuf is needed then). Closing the window closes the pipe,
which ends the simulation at its next line.

Adapted from sim/vga_view.py of chpap/ice40-oscilloscope.
"""
import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
import threading

HDR = 6
# Which package provides a missing GObject-introspection namespace.
DEB_PKG = {
    "cairo": "gir1.2-freedesktop", "freetype2": "gir1.2-freedesktop",
    "fontconfig": "gir1.2-freedesktop", "xlib": "gir1.2-freedesktop",
    "GLib": "gir1.2-glib-2.0", "GObject": "gir1.2-glib-2.0",
    "Gio": "gir1.2-glib-2.0", "GModule": "gir1.2-glib-2.0",
    "GdkPixbuf": "gir1.2-gdkpixbuf-2.0", "Pango": "gir1.2-pango-1.0",
    "PangoCairo": "gir1.2-pango-1.0", "HarfBuzz": "gir1.2-harfbuzz-0.0",
    "Atk": "gir1.2-atk-1.0", "Graphene": "gir1.2-graphene-1.0",
    "Gtk": "gir1.2-gtk-3.0", "Gdk": "gir1.2-gtk-3.0",
}
BREW_PKG = {
    "cairo": "gobject-introspection", "freetype2": "gobject-introspection",
    "fontconfig": "gobject-introspection", "xlib": "gobject-introspection",
    "GLib": "glib", "GObject": "glib", "Gio": "glib", "GModule": "glib",
    "GdkPixbuf": "gdk-pixbuf", "Pango": "pango", "PangoCairo": "pango",
    "HarfBuzz": "harfbuzz", "Graphene": "graphene", "Gtk": "gtk+3", "Gdk": "gtk+3",
}


def load_gi(window=True):
    """Import PyGObject: GdkPixbuf and GLib, and Gtk (3 preferred, else 4)
    when a window is needed. Raises ImportError or ValueError."""
    import gi
    gi.require_version("GdkPixbuf", "2.0")
    from gi.repository import GdkPixbuf, GLib
    if not window:
        return GdkPixbuf, GLib, None
    # VGA_VIEW_GTK=4 tries GTK 4 first (default: GTK 3, then GTK 4)
    order = ("4.0", "3.0") if os.environ.get("VGA_VIEW_GTK") == "4" else ("3.0", "4.0")
    for version in order:
        try:
            gi.require_version("Gtk", version)
            break
        except ValueError:
            pass
    else:
        raise ValueError("Namespace Gtk not available (neither GTK 3 nor GTK 4)")
    from gi.repository import Gtk
    return GdkPixbuf, GLib, Gtk


def install_hint(error):
    """Explain what is missing and how to install it, for this platform."""
    py = f"{sys.executable} (Python {sys.version.split()[0]})"
    lines = [
        "vga_view: the live VGA window needs PyGObject (the 'gi' module) with GTK 3 or 4",
        f"for the Python that runs it: {py}.",
        f"Problem: {error}",
    ]
    m = re.search(r"[Nn]amespace '?(\w+)'?", str(error))
    missing = m.group(1) if m else None
    mac = sys.platform == "darwin"
    if missing and missing != "gi":
        pkg = (BREW_PKG if mac else DEB_PKG).get(missing)
        if pkg:
            where = "Homebrew package" if mac else "Debian/Ubuntu package"
            lines.append(f"The missing '{missing}' typelib is in the {where} {pkg}.")
    brew = [
        "  macOS (Homebrew): brew install pygobject3 gtk+3      (or gtk4)",
        "                    $(brew --prefix)/bin/python3 sim/vga_view.py ...",
    ]
    linux = [
        "  Debian/Ubuntu:    sudo apt install python3-gi gir1.2-gtk-3.0 gir1.2-freedesktop",
        "  Fedora:           sudo dnf install python3-gobject gtk3",
        "  Arch:             sudo pacman -S python-gobject gtk3",
    ]
    lines.append("Install it with one of:")
    lines += brew + linux if mac else linux + brew
    lines += [
        "These packages are for the system (or Homebrew) Python. In a venv or another Python,",
        "pip install PyGObject also works once GTK and gobject-introspection are installed",
        "(macOS: brew install gtk+3 gobject-introspection cairo pkgconf).",
        "If the typelibs are somewhere unusual, point GI_TYPELIB_PATH at them, e.g.",
        "  GI_TYPELIB_PATH=$(brew --prefix)/lib/girepository-1.0",
    ]
    return "\n".join(lines)


def check():
    """None if this Python can open the window, else the error."""
    try:
        load_gi(window=True)
    except (ImportError, ValueError) as e:
        return e
    return None


def candidate_pythons():
    """Other Python 3 interpreters that may have PyGObject (Homebrew, system)."""
    dirs = os.environ.get("PATH", "").split(os.pathsep)
    dirs += ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]
    brew = shutil.which("brew")
    if brew:
        try:
            prefix = subprocess.run([brew, "--prefix"], capture_output=True, text=True,
                                    timeout=20).stdout.strip()
            if prefix:
                dirs.insert(0, os.path.join(prefix, "bin"))
        except (OSError, subprocess.SubprocessError):
            pass
    found = []
    for d in dirs:
        names = [os.path.join(d, "python3")]
        names += sorted(glob.glob(os.path.join(d, "python3.[0-9]*")), reverse=True)
        for p in names:
            if re.search(r"python3(\.\d+)?$", p) and os.access(p, os.X_OK):
                real = os.path.realpath(p)
                if real not in (os.path.realpath(f) for f in found) \
                        and real != os.path.realpath(sys.executable):
                    found.append(p)
    return found


def find_python():
    """Print a Python that can open the window (this one if possible)."""
    error = check()
    if error is None:
        print(sys.executable)
        return 0
    for p in candidate_pythons():
        try:
            ok = subprocess.run([p, os.path.abspath(__file__), "--check", "--quiet"],
                                capture_output=True, timeout=60).returncode == 0
        except (OSError, subprocess.SubprocessError):
            ok = False
        if ok:
            print(f"vga_view: {sys.executable} has no PyGObject/GTK, using {p}",
                  file=sys.stderr)
            print(p)
            return 0
    print(install_hint(error), file=sys.stderr)
    return 1


def read_exact(f, n):
    """n bytes, or fewer at end of stream."""
    buf = bytearray()
    while len(buf) < n:
        chunk = f.read(n - len(buf))
        if not chunk:
            break
        buf += chunk
    return bytes(buf)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("source", nargs="?", help="named pipe or file, - for stdin")
    ap.add_argument("--png", help="save every completed frame ({n} = frame number)")
    ap.add_argument("--headless", action="store_true", help="no window (use with --png)")
    ap.add_argument("--scale", type=int, default=1)
    ap.add_argument("--title", default="VGA", help="window title")
    ap.add_argument("--check", action="store_true", help="exit 0 if the window can be used")
    ap.add_argument("--quiet", action="store_true", help="with --check: no message")
    ap.add_argument("--find-python", action="store_true",
                    help="print a Python interpreter that can open the window")
    args = ap.parse_args()

    if args.find_python:
        return find_python()
    if args.check:
        error = check()
        if error is not None and not args.quiet:
            print(install_hint(error), file=sys.stderr)
        return 0 if error is None else 1
    if not args.source:
        ap.error("SOURCE is required (a named pipe, a file, or - for stdin)")

    try:
        GdkPixbuf, GLib, Gtk = load_gi(window=not args.headless)
    except (ImportError, ValueError) as e:
        print(install_hint(e), file=sys.stderr)
        return 1

    if args.source != "-" and not os.path.exists(args.source):
        os.mkfifo(args.source)
        print(f"vga_view: created named pipe {args.source}, waiting for the simulation",
              file=sys.stderr)

    lock = threading.Lock()
    st = {"w": 640, "h": 480, "frame": bytearray(640 * 480 * 3), "line": -1,
          "frames": 0, "open": False, "eof": False, "dirty": False, "error": None}

    def pixbuf():
        with lock:
            w, h, data = st["w"], st["h"], bytes(st["frame"])
        pb = GdkPixbuf.Pixbuf.new_from_bytes(GLib.Bytes.new(data),
                                             GdkPixbuf.Colorspace.RGB, False, 8, w, h, 3 * w)
        if args.scale > 1:
            pb = pb.scale_simple(w * args.scale, h * args.scale, GdkPixbuf.InterpType.NEAREST)
        return pb

    def save_png():
        name = args.png.replace("{n}", str(st["frames"]))
        pixbuf().savev(name, "png", [], [])

    def reader():
        try:
            if args.source == "-":
                f = sys.stdin.buffer
            else:
                f = open(args.source, "rb")         # waits for the simulation to open it
            st["open"] = True
            with f:
                while True:
                    hdr = read_exact(f, HDR)
                    if len(hdr) < HDR:
                        break
                    y = hdr[0] << 8 | hdr[1]
                    w = hdr[2] << 8 | hdr[3]
                    h = hdr[4] << 8 | hdr[5]
                    if not (0 < w <= 4096 and 0 < h <= 4096 and y < h):
                        st["error"] = f"bad record header {hdr.hex()}"
                        break
                    row = read_exact(f, 3 * w)
                    if len(row) < 3 * w:
                        break
                    with lock:
                        if (w, h) != (st["w"], st["h"]):
                            st["w"], st["h"] = w, h
                            st["frame"] = bytearray(w * h * 3)
                        st["frame"][y * 3 * w:(y + 1) * 3 * w] = row
                        st["line"] = y
                        st["dirty"] = True
                    if y == h - 1:
                        st["frames"] += 1
                        if args.png:
                            save_png()
        except OSError as e:
            st["error"] = str(e)
        st["eof"] = True

    if args.headless:
        reader()
        if st["error"]:
            print(f"vga_view: {st['error']}", file=sys.stderr)
        print(f"vga_view: {st['frames']} frame(s)", file=sys.stderr)
        return 0 if not st["error"] else 1

    gtk4 = Gtk.get_major_version() >= 4
    if not (Gtk.init_check() if gtk4 else Gtk.init_check(sys.argv)[0]):
        print("vga_view: cannot open a display for the window", file=sys.stderr)
        return 1

    win = Gtk.Window(title=args.title)
    if gtk4:
        from gi.repository import Gdk
        pic = Gtk.Picture()
        pic.set_can_shrink(False)
        win.set_child(pic)
        loop = GLib.MainLoop()
        win.connect("close-request", lambda w: loop.quit())

        def show():
            with lock:
                w, h, data = st["w"], st["h"], bytes(st["frame"])
            tex = Gdk.MemoryTexture.new(w, h, Gdk.MemoryFormat.R8G8B8, GLib.Bytes.new(data), 3 * w)
            pic.set_size_request(w * args.scale, h * args.scale)
            pic.set_paintable(tex)
        win.present()
        run = loop.run
    else:
        img = Gtk.Image()
        win.add(img)
        win.connect("destroy", Gtk.main_quit)

        def show():
            img.set_from_pixbuf(pixbuf())
        win.show_all()
        run = Gtk.main
    show()

    def refresh():
        if st["dirty"]:
            st["dirty"] = False
            show()
        if st["error"]:
            status = st["error"]
        elif st["eof"]:
            status = "simulation ended"
        elif not st["open"]:
            status = "waiting for the simulation"
        else:
            status = f"line {st['line']}"
        win.set_title(f"{args.title} {st['w']}x{st['h']} - frame {st['frames']}, {status}")
        return True

    threading.Thread(target=reader, daemon=True).start()
    GLib.timeout_add(100, refresh)
    run()
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
