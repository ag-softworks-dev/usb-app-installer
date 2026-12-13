#!/usr/bin/env python3
# USB App Installer for Linux - window version.
# Start it with:   bash "Start USB App Installer.sh"
# It shows the app list in a window and hands the ticked apps to
# "USB App Installer for Linux.sh", which does the installing.
import os
import re
import shutil
import subprocess
import sys
import threading

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "USB App Installer for Linux.sh")
PKG = os.path.join(HERE, "packages")


def load_apps(script_path):
    """Read the app table out of the shell script, in the same order it uses."""
    apps, version, inside = [], "", False
    with open(script_path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            m = re.match(r'^VERSION="([^"]+)"', line)
            if m:
                version = m.group(1)
            if line.startswith("APPS=("):
                inside = True
                continue
            if inside:
                if line.strip() == ")":
                    break
                m = re.match(r'^"(.*)"$', line.strip())
                if not m:
                    continue
                parts = (m.group(1).split("|") + [""] * 6)[:6]
                apps.append({
                    "index": len(apps), "name": parts[0], "cat": parts[1],
                    "file": parts[5],
                    "on_stick": bool(parts[5]) and os.path.isfile(os.path.join(PKG, parts[5])),
                })
    return apps, version


def build_command(picks):
    """The command that installs the ticked apps, asking for the password in a window."""
    pick_text = " ".join(str(p) for p in picks)
    if os.environ.get("DRY_RUN"):
        return ["/usr/bin/env", "DRY_RUN=1", "PICK=" + pick_text, "bash", SCRIPT], ""
    if os.geteuid() == 0:
        return ["/usr/bin/env", "PICK=" + pick_text, "bash", SCRIPT], ""
    if shutil.which("pkexec"):
        return ["pkexec", "/usr/bin/env", "PICK=" + pick_text, "bash", SCRIPT], ""
    return None, ("This system has no graphical password prompt (pkexec).\n"
                  'Use the terminal version instead:\n  bash "USB App Installer for Linux.sh"')


if __name__ == "__main__" and len(sys.argv) > 1 and sys.argv[1] == "--selftest":
    a, v = load_apps(SCRIPT)
    print("version", v, "apps", len(a), "on stick", sum(1 for x in a if x["on_stick"]))
    print(a[0], a[-1])
    os.environ["DRY_RUN"] = "1"
    print(build_command([0, 3]))
    sys.exit(0)

try:
    import gi
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gtk, Gdk, GLib, Pango
except Exception as exc:  # no window toolkit on this system
    print("The window version cannot start here (%s)." % exc)
    print('Use the terminal version:  bash "USB App Installer for Linux.sh"')
    sys.exit(3)

CSS = b"""
window, .background { background-color: #141820; color: #E2E8F0; }
headerbar { background: #181D27; border-bottom: 1px solid #262E3D; box-shadow: none; }
headerbar .title { color: #E2E8F0; font-weight: bold; }
.sidebar { background-color: #181D27; border-right: 1px solid #262E3D; }
list { background-color: transparent; }
.sidebar row { padding: 8px 12px; margin: 2px 8px; border-radius: 8px; border: 1px solid transparent; }
.sidebar row:selected { background-color: #1E2D45; border-color: #1B4466; color: #38BDF8; }
.applist row { padding: 7px 14px; border-bottom: 1px solid #1F2633; }
.applist row:hover { background-color: #1C222E; }
.heading { color: #94A3B8; font-size: 11px; font-weight: bold; }
.dim { color: #94A3B8; }
.appname { font-weight: bold; }
.count { background-color: #222938; border-radius: 5px; padding: 1px 7px; color: #CBD5E1; font-size: 11px; }
.pill { background-color: #12332B; border: 1px solid #2B6B57; border-radius: 5px; padding: 1px 8px; color: #6EE7B7; font-size: 11px; }
.bottombar { background-color: #141820; border-top: 1px solid #262E3D; }
entry { background-color: #1C222E; color: #E2E8F0; border: 1px solid #262E3D; border-radius: 7px; }
button { border-radius: 7px; }
button.suggested-action { background-image: linear-gradient(to right, #0EA5E9, #2563EB); color: #FFFFFF; border: none; font-weight: bold; }
button.suggested-action:disabled { background-image: none; background-color: #1E2D45; color: #64748B; }
textview, textview text { background-color: #0F131A; color: #CBD5E1; font-family: monospace; }
"""


class MainWindow(Gtk.Window):
    def __init__(self, apps, version):
        Gtk.Window.__init__(self, title="USB App Installer for Linux")
        self.apps = apps
        self.checks = {}
        self.current_cat = ""
        self.set_default_size(980, 640)
        try:
            icon = os.path.join(HERE, "icon.png")
            if os.path.isfile(icon):
                self.set_icon_from_file(icon)
        except Exception:
            pass

        header = Gtk.HeaderBar()
        header.set_show_close_button(True)
        header.set_title("USB App Installer for Linux")
        header.set_subtitle("Version " + version)
        self.set_titlebar(header)

        root = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        self.add(root)

        # ---- left: categories
        side = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        side.get_style_context().add_class("sidebar")
        side.set_size_request(230, -1)
        head = Gtk.Label(label="CATEGORIES", xalign=0)
        head.get_style_context().add_class("heading")
        head.set_margin_start(20); head.set_margin_top(14); head.set_margin_bottom(6)
        side.pack_start(head, False, False, 0)
        self.cat_list = Gtk.ListBox()
        self.cat_list.set_selection_mode(Gtk.SelectionMode.SINGLE)
        cats = []
        for a in apps:
            if a["cat"] not in cats:
                cats.append(a["cat"])
        self._add_cat_row("All apps", "", len(apps))
        for c in cats:
            self._add_cat_row(c, c, sum(1 for a in apps if a["cat"] == c))
        self.cat_list.connect("row-selected", self.on_cat_selected)
        side_scroll = Gtk.ScrolledWindow()
        side_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        side_scroll.add(self.cat_list)
        side.pack_start(side_scroll, True, True, 0)
        on_stick = sum(1 for a in apps if a["on_stick"])
        note = Gtk.Label(xalign=0)
        note.set_line_wrap(True)
        note.set_max_width_chars(26)
        note.get_style_context().add_class("dim")
        note.set_text("%d of %d apps are on the stick and install without internet." % (on_stick, len(apps)))
        note.set_margin_start(20); note.set_margin_end(12); note.set_margin_top(10); note.set_margin_bottom(14)
        side.pack_end(note, False, False, 0)
        root.pack_start(side, False, False, 0)

        # ---- right: search, list, bottom bar
        main = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        root.pack_start(main, True, True, 0)

        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        top.set_margin_start(14); top.set_margin_end(14); top.set_margin_top(12); top.set_margin_bottom(10)
        self.search = Gtk.SearchEntry()
        self.search.set_placeholder_text("Search apps...")
        self.search.set_size_request(280, -1)
        self.search.connect("search-changed", lambda *_: self.app_list.invalidate_filter())
        top.pack_end(self.search, False, False, 0)
        self.list_title = Gtk.Label(label="All apps", xalign=0)
        self.list_title.get_style_context().add_class("appname")
        top.pack_start(self.list_title, True, True, 0)
        main.pack_start(top, False, False, 0)

        self.app_list = Gtk.ListBox()
        self.app_list.get_style_context().add_class("applist")
        self.app_list.set_selection_mode(Gtk.SelectionMode.NONE)
        self.app_list.set_activate_on_single_click(True)
        self.app_list.set_filter_func(self.filter_row, None)
        self.app_list.connect("row-activated", self.on_row_activated)
        for a in apps:
            self.app_list.add(self._make_app_row(a))
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.add(self.app_list)
        main.pack_start(scroll, True, True, 0)

        bottom = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        bottom.get_style_context().add_class("bottombar")
        inner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        inner.set_margin_start(14); inner.set_margin_end(14); inner.set_margin_top(10); inner.set_margin_bottom(10)
        bottom.pack_start(inner, True, True, 0)
        self.sel_label = Gtk.Label(label="0 selected", xalign=0)
        self.sel_label.get_style_context().add_class("dim")
        inner.pack_start(self.sel_label, True, True, 0)
        self.install_btn = Gtk.Button(label="Install selected")
        self.install_btn.get_style_context().add_class("suggested-action")
        self.install_btn.set_sensitive(False)
        self.install_btn.connect("clicked", self.on_install)
        inner.pack_end(self.install_btn, False, False, 0)
        all_btn = Gtk.Button(label="Select all / none")
        all_btn.connect("clicked", self.on_select_all)
        inner.pack_end(all_btn, False, False, 0)
        main.pack_start(bottom, False, False, 0)

        self.cat_list.select_row(self.cat_list.get_row_at_index(0))
        self.connect("destroy", Gtk.main_quit)

    # -- building rows
    def _add_cat_row(self, text, cat, count):
        row = Gtk.ListBoxRow()
        row.cat_name = cat
        row.cat_text = text
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        box.pack_start(Gtk.Label(label=text, xalign=0), True, True, 0)
        cnt = Gtk.Label(label=str(count))
        cnt.get_style_context().add_class("count")
        box.pack_end(cnt, False, False, 0)
        row.add(box)
        self.cat_list.add(row)

    def _make_app_row(self, a):
        row = Gtk.ListBoxRow()
        row.app = a
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        check = Gtk.CheckButton()
        check.connect("toggled", self.on_toggled)
        self.checks[a["index"]] = check
        box.pack_start(check, False, False, 0)
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        name = Gtk.Label(label=a["name"], xalign=0)
        name.get_style_context().add_class("appname")
        name.set_ellipsize(Pango.EllipsizeMode.END)
        cat = Gtk.Label(label=a["cat"], xalign=0)
        cat.get_style_context().add_class("dim")
        text.pack_start(name, False, False, 0)
        text.pack_start(cat, False, False, 0)
        box.pack_start(text, True, True, 0)
        pill = Gtk.Label(label="On stick" if a["on_stick"] else "Needs internet")
        pill.get_style_context().add_class("pill" if a["on_stick"] else "count")
        pill.set_valign(Gtk.Align.CENTER)
        box.pack_end(pill, False, False, 0)
        row.add(box)
        return row

    # -- behaviour
    def filter_row(self, row, _data):
        a = row.app
        if self.current_cat and a["cat"] != self.current_cat:
            return False
        q = self.search.get_text().strip().lower()
        return (not q) or (q in a["name"].lower()) or (q in a["cat"].lower())

    def on_cat_selected(self, _listbox, row):
        if row is None:
            return
        self.current_cat = row.cat_name
        self.list_title.set_text(row.cat_text)
        self.app_list.invalidate_filter()

    def on_row_activated(self, _listbox, row):
        check = self.checks[row.app["index"]]
        check.set_active(not check.get_active())

    def picked(self):
        return [i for i, c in sorted(self.checks.items()) if c.get_active()]

    def on_toggled(self, _check):
        n = len(self.picked())
        self.sel_label.set_text("%d selected" % n)
        self.install_btn.set_sensitive(n > 0)

    def on_select_all(self, _btn):
        shown = [r.app["index"] for r in self.app_list.get_children() if self.filter_row(r, None)]
        turn_on = not all(self.checks[i].get_active() for i in shown) if shown else False
        for i in shown:
            self.checks[i].set_active(turn_on)

    def on_install(self, _btn):
        picks = self.picked()
        if not picks:
            return
        cmd, problem = build_command(picks)
        if cmd is None:
            dlg = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.WARNING,
                                    buttons=Gtk.ButtonsType.OK, text=problem)
            dlg.run(); dlg.destroy()
            return
        ProgressWindow(self, cmd, len(picks))


class ProgressWindow(Gtk.Window):
    def __init__(self, parent, cmd, count):
        Gtk.Window.__init__(self, title="Installing %d app(s)" % count)
        self.set_transient_for(parent)
        self.set_modal(True)
        self.set_default_size(680, 440)
        self.running = True
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        box.set_margin_start(16); box.set_margin_end(16); box.set_margin_top(14); box.set_margin_bottom(14)
        self.add(box)
        self.status = Gtk.Label(label="Installing... You may be asked for your password.", xalign=0)
        self.status.get_style_context().add_class("appname")
        box.pack_start(self.status, False, False, 0)
        self.bar = Gtk.ProgressBar()
        box.pack_start(self.bar, False, False, 0)
        self.view = Gtk.TextView()
        self.view.set_editable(False)
        self.view.set_cursor_visible(False)
        self.view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        scroll = Gtk.ScrolledWindow()
        scroll.add(self.view)
        box.pack_start(scroll, True, True, 0)
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        self.close_btn = Gtk.Button(label="Done")
        self.close_btn.get_style_context().add_class("suggested-action")
        self.close_btn.set_sensitive(False)
        self.close_btn.connect("clicked", lambda *_: self.destroy())
        row.pack_end(self.close_btn, False, False, 0)
        box.pack_start(row, False, False, 0)
        self.connect("delete-event", lambda *_: self.running)  # cannot be closed while installing
        self.show_all()
        GLib.timeout_add(150, self.pulse)
        threading.Thread(target=self.work, args=(cmd,), daemon=True).start()

    def pulse(self):
        if self.running:
            self.bar.pulse()
        return self.running

    def append(self, text):
        buf = self.view.get_buffer()
        buf.insert(buf.get_end_iter(), text)
        mark = buf.create_mark(None, buf.get_end_iter(), False)
        self.view.scroll_mark_onscreen(mark)
        return False

    def work(self, cmd):
        code = 1
        try:
            proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    stdin=subprocess.DEVNULL, universal_newlines=True, bufsize=1)
            for line in proc.stdout:
                GLib.idle_add(self.append, line)
            code = proc.wait()
        except Exception as exc:
            GLib.idle_add(self.append, "Could not start the installer: %s\n" % exc)
        GLib.idle_add(self.finish, code)

    def finish(self, code):
        self.running = False
        self.bar.set_fraction(1.0)
        if code == 0:
            self.status.set_text("Finished. See the list below for each app.")
        elif code in (126, 127):
            self.status.set_text("Cancelled: the password was not given. Nothing was installed.")
        else:
            self.status.set_text("Stopped with an error (code %d). See the text below." % code)
        self.close_btn.set_sensitive(True)
        return False


def main():
    try:
        apps, version = load_apps(SCRIPT)
    except Exception as exc:
        print('Could not read "%s": %s' % (SCRIPT, exc))
        return 2
    if not apps:
        print("The app list is empty.")
        return 2
    settings = Gtk.Settings.get_default()
    if settings is not None:
        settings.set_property("gtk-application-prefer-dark-theme", True)
    try:
        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), provider,
                                                 Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    except Exception as exc:  # the look is optional; the app still works without it
        print("Styling skipped:", exc)
    win = MainWindow(apps, version)
    win.show_all()
    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
