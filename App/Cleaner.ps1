#requires -version 5.1
# AG App Data Cleaner - part of USB App Installer.
# Finds old and leftover app data on this PC and moves what the user ticks to the Recycle Bin.
# Loaded by Installer.ps1 (dot-sourced) and opened with the "Cleaner" button.
# This file must stay plain ASCII. Translations live in App\lang\*.json (keys cleaner, tip_cleaner, cl_*).

# ---------------------------------------------------------------- English texts (lang\*.json overrides them)
$clText = @{
    cleaner = 'Cleaner'
    tip_cleaner = 'Find old and leftover app data on this PC and move it to the Recycle Bin.'
    cleaner_missing = 'The cleaner could not be loaded (App\Cleaner.ps1).'
    cl_title = 'App Data Cleaner'
    cl_sub = 'Finds old app data and data left behind by uninstalled apps. Nothing is removed until you tick it.'
    cl_left = 'Leftovers of uninstalled apps'
    cl_cache = 'Caches and temp files'
    cl_old = 'Old files'
    cl_large = 'Large folders overview'
    cl_months = 'Old files: not changed for (months):'
    cl_alltypes = 'All file types (careful)'
    cl_unused = 'Suggest leftovers unused for (days):'
    cl_scan = 'Scan'
    cl_stop = 'Stop'
    cl_show = 'Show:'
    cl_f_all = 'Everything'
    cl_cat_left = 'Leftover'
    cl_cat_cache = 'Cache'
    cl_cat_old = 'Old files'
    cl_cat_large = 'Large'
    cl_col_type = 'Type'
    cl_col_loc = 'Location'
    cl_col_size = 'Size'
    cl_col_used = 'Last used'
    cl_col_note = 'Note'
    cl_tick_sugg = 'Tick suggested'
    cl_tick_all = 'Tick all'
    cl_permanent = 'Delete for good (faster, skips the Recycle Bin)'
    cl_delete = 'Delete ticked'
    cl_confirm_del = 'Delete {0} items ({1}) for good?'
    cl_confirm_del_tail = 'They do NOT go to the Recycle Bin and cannot be restored. Close the related apps first. Files in use are skipped.'
    cl_deleting = 'Deleting...'
    cl_deleted = 'Done: {0} items deleted (about {1}).'
    cl_untick = 'Untick all'
    cl_open = 'Open folder'
    cl_ticked = 'Ticked: {0} items, {1}'
    cl_recycle = 'Move ticked to Recycle Bin'
    cl_ready = 'Pick what to scan and press Scan.'
    cl_hint = 'Double-click a row to open it in Explorer.'
    cl_scanning = 'Scanning: {0}'
    cl_done = 'Scan finished. {0} items, {1} in total, {2} suggested.'
    cl_stopped = 'Stopped. {0} items found.'
    cl_none_ticked = 'Nothing is ticked yet.'
    cl_pick_one = 'Tick at least one thing to scan for.'
    cl_confirm = 'Move {0} items ({1}) to the Recycle Bin?'
    cl_confirm_risky = '{0} of them may still be in use or should be checked first.'
    cl_confirm_tail = 'Close the related apps first. Files in use are skipped.'
    cl_confirm_big = '{0} of them ({1}) are too big for the Recycle Bin (it holds about {2}). They will be deleted for good and cannot be restored.'
    cl_n_toobig = ' Too big for the Recycle Bin: it will be deleted for good.'
    cl_removing = '{0} of {1}: {2}'
    cl_history = 'Deleted list'
    cl_history_none = 'Nothing has been deleted yet.'
    cl_stopped_del = 'Stopped. {0} items removed, the rest were left as they are.'
    cl_recycling = 'Moving to the Recycle Bin...'
    cl_recycled = 'Done: {0} items moved to the Recycle Bin (about {1}).'
    cl_partial = '{0} items were partly skipped (in use or no permission).'
    cl_n_left_old = 'No installed app matches it. Unused for {0} days.'
    cl_n_left_recent = 'No installed app matches it, but it was used recently. It may still be needed.'
    cl_n_cache = 'Safe to clear. Apps rebuild it by themselves.'
    cl_n_cache_age = 'Safe to clear. Only items older than {0} day(s).'
    cl_n_admin = ' Needs administrator rights.'
    cl_n_old = '{0} old log, dump and temp files.'
    cl_n_old_all = '{0} old files of any type. May include settings, check first.'
    cl_n_large = 'Overview only. Open it and decide.'
    cl_n_skipped = '{0} of {1} entries were skipped: in use or locked. Close the app that uses them and try again.'
    cl_c_temp = 'Your temp folder'
    cl_c_wintemp = 'Windows temp folder'
    cl_c_dumps = 'Crash dumps'
    cl_c_wer = 'Error reports'
    cl_c_werarch = 'Error reports (archive)'
    cl_c_werq = 'Error reports (queue)'
    cl_c_d3d = 'DirectX shader cache'
    cl_c_nvdx = 'NVIDIA DirectX cache'
    cl_c_nvgl = 'NVIDIA OpenGL cache'
    cl_c_inet = 'Internet cache'
    cl_c_app = '{0} cache'
    cl_c_browser = '{0} {1} ({2})'
}
foreach ($k in $clText.Keys) { if (-not $script:L.ContainsKey($k)) { $script:L[$k] = $clText[$k] } }

# remembered choice: delete for good instead of the Recycle Bin (kept in Data\settings.json)
if (-not $script:S.ContainsKey('clPermanent')) {
    $script:S['clPermanent'] = $false
    try {
        $sf = Join-Path $DataDir 'settings.json'
        if (Test-Path -LiteralPath $sf) {
            $so = (Read-Text $sf) | ConvertFrom-Json
            if ($so.PSObject.Properties['clPermanent']) { $script:S['clPermanent'] = [bool]$so.clPermanent }
        }
    } catch { }
}

# ---------------------------------------------------------------- scanning engine (C#, compiled on first use)
$script:ClnCode = @'
using System;
using System.IO;
using System.Text;
using System.Threading;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Uai {
public class ClnItem {
    public string Cat = "", Label = "", Path = "", Kind = "path", NoteKey = "";
    public long Size, Newest;
    public int NoteArg, MinAge, Total, Left = -1;
    public bool Suggested, Admin, TooBig;
    public string[] Files = new string[0];
}

public class ClnOptions {
    public bool Left, Cache, Old, Large, AllTypes;
    public int Months = 6, UnusedDays = 180;
    public string[] RootLabels = new string[0], RootPaths = new string[0], ProgramDirs = new string[0];
    public string Local = "", Roaming = "", Temp = "", ProgramData = "", WinDir = "";
    public string[] CacheLabels = new string[0], CachePaths = new string[0];
    public int[] CacheAges = new int[0];
}

public static class Cln {
    public static volatile bool Cancel, Scanning, Recycling;
    public static volatile string Current = "";
    public static volatile int DoneCount, TotalCount;
    public static string LogFile = "";
    public static IntPtr Owner = IntPtr.Zero;
    public static ConcurrentQueue<ClnItem> Items = new ConcurrentQueue<ClnItem>();
    static HashSet<string> known = new HashSet<string>();
    static readonly string[] Protected = {
        "microsoft", "windows", "packages", "temp", "programs", "publishers", "comms", "connecteddevicesplatform",
        "virtualstore", "history", "microsoftedge", "d3dscache", "crashdumps", "packagecache", "ssh", "usoshared",
        "usoprivate", "softwaredistribution", "nvidia", "nvidiacorporation", "intel", "amd", "ati", "realtek", "asus",
        "applicationdata", "desktop", "documents", "startmenu", "templates", "favorites", "identities", "peerdistrepub",
        "microsoftcorporation", "windowsapps", "iconcache", "fontcache", "devicesync", "placeholdertilelogofolder",
        "sun", "java", "oracle", "adobe", "apple", "appleinc", "google", "mozilla", "inputpersonalization", "gameinput",
        "dbg", "symbols", "squirreltemp", "elevateddiagnostics", "pip", "npmcache", "npm", "regid19910600commicrosoft",
        "nuget", "dotnet", "powershell", "windowspowershell", "lowregistry", "mediaplayer", "speech", "speechone"
    };
    static readonly HashSet<string> OldExts = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        ".log", ".old", ".bak", ".dmp", ".mdmp", ".hdmp", ".tmp", ".etl", ".chk", ".log1", ".log2", ".lo_", ".trace"
    };
    static readonly HashSet<string> GenericParts = new HashSet<string> {
        "programfiles", "programfilesx86", "c", "bin", "windows", "system32", "syswow64", "installer", "common files",
        "commonfiles", "x64", "x86", "app", "uninstall", "users", "appdata", "local", "roaming", "programdata"
    };

    // ------------------------------------------------ helpers
    public static string Norm(string s) {
        var sb = new StringBuilder();
        foreach (char c in (s ?? "").ToLowerInvariant()) if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')) sb.Append(c);
        return sb.ToString();
    }
    static string NoDigits(string n) { int i = n.Length; while (i > 0 && char.IsDigit(n[i - 1])) i--; return n.Substring(0, i); }
    static bool IsReparse(FileSystemInfo i) { return (i.Attributes & FileAttributes.ReparsePoint) != 0; }
    static bool IsDir(FileSystemInfo i) { return (i.Attributes & FileAttributes.Directory) != 0; }
    static bool Exists(string p) { return File.Exists(p) || Directory.Exists(p); }

    // total size and newest change time (UTC ticks) inside a folder; skips junctions
    public static long[] DirStats(string path) {
        long total = 0, newest = 0;
        var stack = new Stack<string>(); stack.Push(path);
        while (stack.Count > 0 && !Cancel) {
            string p = stack.Pop();
            try {
                foreach (var i in new DirectoryInfo(p).EnumerateFileSystemInfos()) {
                    try {
                        if (IsReparse(i)) continue;
                        long m = i.LastWriteTimeUtc.Ticks; if (m > newest) newest = m;
                        if (IsDir(i)) stack.Push(i.FullName); else total += ((FileInfo)i).Length;
                    } catch { }
                }
            } catch { }
        }
        return new long[] { total, newest };
    }

    public static long[] EntryStats(string path) {
        try {
            if (Directory.Exists(path)) {
                var s = DirStats(path);
                long own = Directory.GetLastWriteTimeUtc(path).Ticks;
                return new long[] { s[0], Math.Max(s[1], own) };
            }
            var f = new FileInfo(path);
            if (f.Exists) return new long[] { f.Length, f.LastWriteTimeUtc.Ticks };
        } catch { }
        return new long[] { 0, 0 };
    }

    // top-level entries of a folder whose newest content is older than N days
    public static string[] ChildrenOlderThan(string path, int days) {
        var outList = new List<string>();
        long limit = DateTime.UtcNow.AddDays(-days).Ticks;
        try {
            foreach (var i in new DirectoryInfo(path).EnumerateFileSystemInfos()) {
                try {
                    if (IsReparse(i)) continue;
                    if (days > 0) {
                        var s = EntryStats(i.FullName);
                        if (Math.Max(s[1], i.LastWriteTimeUtc.Ticks) > limit) continue;
                    }
                    outList.Add(i.FullName);
                } catch { }
            }
        } catch { }
        return outList.ToArray();
    }

    // ------------------------------------------------ installed programs
    static void AddName(string s) {
        string n = Norm(s);
        if (n.Length >= 3) { known.Add(n); string d = NoDigits(n); if (d.Length >= 3) known.Add(d); }
    }

    static void AddPath(string p) {
        if (string.IsNullOrEmpty(p)) return;
        p = p.Trim();
        if (p.StartsWith("\"")) { int e = p.IndexOf('"', 1); p = e > 0 ? p.Substring(1, e - 1) : p.Trim('"'); }
        else {
            int x = p.IndexOf(".exe", StringComparison.OrdinalIgnoreCase);
            if (x > 0) p = p.Substring(0, x + 4);
        }
        int comma = p.LastIndexOf(',');
        if (comma > 0 && comma > p.LastIndexOf('\\')) p = p.Substring(0, comma);
        try { if (System.IO.Path.HasExtension(p)) p = System.IO.Path.GetDirectoryName(p) ?? ""; } catch { return; }
        var parts = p.Split(new[] { '\\', '/' }, StringSplitOptions.RemoveEmptyEntries);
        for (int i = Math.Max(0, parts.Length - 3); i < parts.Length; i++) {
            string n = Norm(parts[i]);
            if (!GenericParts.Contains(n)) AddName(parts[i]);
        }
    }

    static void ReadUninstall(RegistryKey baseKey) {
        try {
            using (var k = baseKey.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall")) {
                if (k == null) return;
                foreach (string name in k.GetSubKeyNames()) {
                    AddName(name);
                    try {
                        using (var sk = k.OpenSubKey(name)) {
                            if (sk == null) continue;
                            foreach (var v in new[] { "DisplayName", "Publisher" }) AddName(sk.GetValue(v) as string);
                            foreach (var v in new[] { "InstallLocation", "DisplayIcon", "UninstallString" }) AddPath(sk.GetValue(v) as string);
                        }
                    } catch { }
                }
            }
        } catch { }
    }

    static void LoadKnown(ClnOptions o) {
        known.Clear();
        foreach (var view in new[] { RegistryView.Registry64, RegistryView.Registry32 }) {
            try { using (var b = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, view)) ReadUninstall(b); } catch { }
        }
        try { using (var b = RegistryKey.OpenBaseKey(RegistryHive.CurrentUser, RegistryView.Default)) ReadUninstall(b); } catch { }
        foreach (var d in o.ProgramDirs) {
            try {
                foreach (var e in new DirectoryInfo(d).EnumerateDirectories()) {
                    AddName(e.Name);
                    try { foreach (var e2 in e.EnumerateDirectories()) AddName(e2.Name); } catch { }
                }
            } catch { }
        }
        // apps running right now are clearly in use (covers portable apps)
        try { foreach (var pr in System.Diagnostics.Process.GetProcesses()) { try { AddName(pr.ProcessName); } catch { } } } catch { }
        known.Remove("");
    }

    public static bool LooksInstalled(string folder) {
        string n = Norm(folder), n2 = NoDigits(n);
        if (n2.Length < 3) return true;              // too short to judge safely
        foreach (var p in Protected) if (n == p || n2 == p) return true;
        foreach (var k in known) {
            if (n == k || n2 == k) return true;
            if (n2.Length >= 4 && k.Contains(n2)) return true;
            if (k.Length >= 4 && n.Contains(k)) return true;
        }
        return false;
    }


    // ------------------------------------------------ Recycle Bin size per drive
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool GetVolumePathName(string path, StringBuilder root, int len);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool GetVolumeNameForVolumeMountPoint(string mountPoint, StringBuilder name, int len);
    static readonly Dictionary<string, long> capCache = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);

    // bytes the Recycle Bin of this path's drive can hold; 0 = drive deletes straight away
    public static long BinCapacity(string path) {
        try {
            var root = new StringBuilder(300);
            if (!GetVolumePathName(path, root, 300)) return long.MaxValue;
            string r = root.ToString();
            lock (capCache) { long c; if (capCache.TryGetValue(r, out c)) return c; }
            long total = 0;
            try { total = new DriveInfo(r).TotalSize; } catch { }
            long cap = total > 0 ? total / 20 : long.MaxValue;           // Windows default: about 5% of the drive
            var vol = new StringBuilder(300);
            if (GetVolumeNameForVolumeMountPoint(r, vol, 300)) {
                string v = vol.ToString(); int a = v.IndexOf('{'), b = v.IndexOf('}');
                if (a >= 0 && b > a) {
                    using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\" + v.Substring(a, b - a + 1))) {
                        if (k != null) {
                            object nuke = k.GetValue("NukeOnDelete");
                            if (nuke is int && (int)nuke == 1) cap = 0;
                            else { object mc = k.GetValue("MaxCapacity"); if (mc is int && (int)mc > 0) cap = (long)(int)mc * 1024 * 1024; }
                        }
                    }
                }
            }
            lock (capCache) capCache[r] = cap;
            return cap;
        } catch { return long.MaxValue; }
    }

    static void Add(ClnItem it) {
        try {
            long big = it.Size;
            if (it.Kind == "files") { big = 0; foreach (var f in it.Files) { try { long l = new FileInfo(f).Length; if (l > big) big = l; } catch { } } }
            it.TooBig = big > 0 && big > BinCapacity(it.Path);
        } catch { }
        Items.Enqueue(it);
    }

    static void LogLine(string what, long size, string path) {
        if (string.IsNullOrEmpty(LogFile)) return;
        try {
            File.AppendAllText(LogFile, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + what.PadRight(9) + "  " +
                (size / 1048576.0).ToString("0.0").PadLeft(9) + " MB  " + path + "\r\n", Encoding.UTF8);
        } catch { }
    }

    // ------------------------------------------------ scanning
    public static void StartScan(ClnOptions o) {
        if (Scanning || Recycling) return;
        Cancel = false; Scanning = true; Current = "";
        ClnItem dummy; while (Items.TryDequeue(out dummy)) { }
        var t = new Thread(() => {
            try {
                if (o.Cache && !Cancel) ScanCaches(o);
                if (o.Left && !Cancel) ScanLeftovers(o);
                if (o.Old && !Cancel) ScanOld(o);
                if (o.Large && !Cancel) ScanLarge(o);
            } catch { }
            Scanning = false;
        });
        t.IsBackground = true;
        t.Start();
    }

    static bool NeedsAdmin(ClnOptions o, string p) {
        return (o.ProgramData.Length > 0 && p.StartsWith(o.ProgramData, StringComparison.OrdinalIgnoreCase)) ||
               (o.WinDir.Length > 0 && p.StartsWith(o.WinDir, StringComparison.OrdinalIgnoreCase));
    }

    static void ScanCaches(ClnOptions o) {
        for (int i = 0; i < o.CachePaths.Length && !Cancel; i++) {
            string p = o.CachePaths[i];
            if (string.IsNullOrEmpty(p) || !Directory.Exists(p)) continue;
            Current = o.CacheLabels[i];
            var kids = ChildrenOlderThan(p, o.CacheAges[i]);
            if (kids.Length == 0) continue;
            long size = 0, newest = 0;
            foreach (var k in kids) { var s = EntryStats(k); size += s[0]; if (s[1] > newest) newest = s[1]; }
            var it = new ClnItem { Cat = "cache", Label = o.CacheLabels[i], Path = p, Size = size, Newest = newest,
                Kind = "contents", MinAge = o.CacheAges[i], NoteKey = o.CacheAges[i] > 0 ? "cache_age" : "cache",
                Suggested = size > 0, Admin = NeedsAdmin(o, p) };
            Add(it);
        }
    }

    static void ScanLeftovers(ClnOptions o) {
        Current = "...";
        LoadKnown(o);
        long limit = DateTime.UtcNow.AddDays(-o.UnusedDays).Ticks;
        for (int r = 0; r < o.RootPaths.Length && !Cancel; r++) {
            string root = o.RootPaths[r];
            if (string.IsNullOrEmpty(root) || !Directory.Exists(root)) continue;
            DirectoryInfo[] dirs;
            try { dirs = new DirectoryInfo(root).GetDirectories(); } catch { continue; }
            foreach (var d in dirs) {
                if (Cancel) return;
                try {
                    if (IsReparse(d) || LooksInstalled(d.Name)) continue;
                    Current = o.RootLabels[r] + "\\" + d.Name;
                    var s = DirStats(d.FullName);
                    long newest = Math.Max(s[1], d.LastWriteTimeUtc.Ticks);
                    bool old = newest < limit;
                    var it = new ClnItem { Cat = "left", Label = o.RootLabels[r] + "\\" + d.Name, Path = d.FullName, Size = s[0],
                        Newest = newest, NoteKey = old ? "left_old" : "left_recent",
                        NoteArg = (int)((DateTime.UtcNow.Ticks - newest) / TimeSpan.TicksPerDay),
                        Suggested = old && s[0] > 0, Admin = NeedsAdmin(o, d.FullName) };
                    Add(it);
                } catch { }
            }
        }
    }

    class Group { public long Size, Newest; public List<string> Files = new List<string>(); }

    static void ScanOld(ClnOptions o) {
        long limit = DateTime.UtcNow.AddDays(-o.Months * 30.0).Ticks;
        var groups = new Dictionary<string, Group>(StringComparer.OrdinalIgnoreCase);
        int n = Math.Min(3, o.RootPaths.Length);             // user profile roots only, not ProgramData
        for (int r = 0; r < n && !Cancel; r++) {
            string root = o.RootPaths[r];
            if (string.IsNullOrEmpty(root) || !Directory.Exists(root)) continue;
            Current = o.RootLabels[r];
            var stack = new Stack<string>(); stack.Push(root);
            while (stack.Count > 0) {
                if (Cancel) return;
                string p = stack.Pop();
                try {
                    foreach (var i in new DirectoryInfo(p).EnumerateFileSystemInfos()) {
                        try {
                            if (IsReparse(i)) continue;
                            if (IsDir(i)) {
                                string low = i.Name.ToLowerInvariant();
                                bool atTop = string.Equals(p, o.Local, StringComparison.OrdinalIgnoreCase) || string.Equals(p, o.Roaming, StringComparison.OrdinalIgnoreCase);
                                if (low == "packages" && string.Equals(p, o.Local, StringComparison.OrdinalIgnoreCase)) continue;
                                if (o.AllTypes && low == "microsoft" && atTop) continue;
                                stack.Push(i.FullName);
                                continue;
                            }
                            if (i.LastWriteTimeUtc.Ticks > limit) continue;
                            if (!o.AllTypes && !OldExts.Contains(i.Extension)) continue;
                            Group g;
                            if (!groups.TryGetValue(p, out g)) { g = new Group(); groups[p] = g; }
                            g.Size += ((FileInfo)i).Length;
                            if (i.LastWriteTimeUtc.Ticks > g.Newest) g.Newest = i.LastWriteTimeUtc.Ticks;
                            g.Files.Add(i.FullName);
                        } catch { }
                    }
                } catch { }
            }
        }
        var list = new List<KeyValuePair<string, Group>>(groups);
        list.Sort((a, b) => b.Value.Size.CompareTo(a.Value.Size));
        foreach (var kv in list) {
            if (!o.AllTypes && kv.Value.Size < 64 * 1024) continue;
            string label = kv.Key;
            for (int r = 0; r < o.RootPaths.Length; r++) {
                string root = o.RootPaths[r];
                if (root.Length > 0 && kv.Key.StartsWith(root, StringComparison.OrdinalIgnoreCase)) { label = o.RootLabels[r] + kv.Key.Substring(root.Length); break; }
            }
            Add(new ClnItem { Cat = "old", Label = label, Path = kv.Key, Size = kv.Value.Size, Newest = kv.Value.Newest,
                Kind = "files", Files = kv.Value.Files.ToArray(), NoteKey = o.AllTypes ? "old_all" : "old",
                NoteArg = kv.Value.Files.Count, Suggested = !o.AllTypes });
        }
    }

    static void ScanLarge(ClnOptions o) {
        var found = new List<ClnItem>();
        var labels = new List<string>(o.RootLabels); var paths = new List<string>(o.RootPaths);
        labels.Add("Temp"); paths.Add(o.Temp);
        for (int r = 0; r < paths.Count && !Cancel; r++) {
            string root = paths[r];
            if (string.IsNullOrEmpty(root) || !Directory.Exists(root)) continue;
            DirectoryInfo[] dirs;
            try { dirs = new DirectoryInfo(root).GetDirectories(); } catch { continue; }
            foreach (var d in dirs) {
                if (Cancel) return;
                try {
                    if (IsReparse(d)) continue;
                    Current = labels[r] + "\\" + d.Name;
                    var s = DirStats(d.FullName);
                    found.Add(new ClnItem { Cat = "large", Label = labels[r] + "\\" + d.Name, Path = d.FullName, Size = s[0],
                        Newest = Math.Max(s[1], d.LastWriteTimeUtc.Ticks), NoteKey = "large", Admin = NeedsAdmin(o, d.FullName) });
                } catch { }
            }
        }
        found.Sort((a, b) => b.Size.CompareTo(a.Size));
        int c = 0;
        foreach (var it in found) {
            if (c >= 60 || it.Size < 10L * 1024 * 1024) break;
            Add(it); c++;
        }
    }

    // ------------------------------------------------ Recycle Bin
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct SHFILEOPSTRUCT {
        public IntPtr hwnd; public uint wFunc;
        [MarshalAs(UnmanagedType.LPWStr)] public string pFrom;
        [MarshalAs(UnmanagedType.LPWStr)] public string pTo;
        public ushort fFlags; public int fAnyOperationsAborted; public IntPtr hNameMappings;
        [MarshalAs(UnmanagedType.LPWStr)] public string lpszProgressTitle;
    }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    static extern int SHFileOperation(ref SHFILEOPSTRUCT op);

    static void Op(string from) {
        var op = new SHFILEOPSTRUCT();
        op.hwnd = Owner;                                 // dialogs, if any, belong to the cleaner window
        op.wFunc = 3;                                    // FO_DELETE
        op.pFrom = from + "\0\0";
        op.fFlags = 0x4 | 0x10 | 0x40 | 0x400 | 0x4000; // silent, no confirm, allow undo, no error UI, warn if not recyclable
        try { SHFileOperation(ref op); } catch { }
    }

    public static string[] Recycle(string[] paths) {
        var list = new List<string>();
        foreach (var p in paths) { try { if (Exists(p)) list.Add(System.IO.Path.GetFullPath(p)); } catch { } }
        for (int i = 0; i < list.Count; i += 100) {
            var chunk = list.GetRange(i, Math.Min(100, list.Count - i));
            Op(string.Join("\0", chunk.ToArray()));
            if (chunk.Count > 1) foreach (var p in chunk) if (Exists(p)) Op(p);   // something was in use: retry one by one
        }
        var left = new List<string>();
        foreach (var p in list) if (Exists(p)) left.Add(p);
        return left.ToArray();
    }

    // permanent delete: never follows junctions or symlinks (only the link itself is removed)
    static void DeleteTree(string path) {
        try {
            var di = new DirectoryInfo(path);
            if ((di.Attributes & FileAttributes.ReparsePoint) != 0) { try { di.Delete(false); } catch { } return; }
            foreach (var i in di.EnumerateFileSystemInfos()) {
                if (Cancel) return;
                try {
                    if (IsReparse(i)) {
                        if (IsDir(i)) ((DirectoryInfo)i).Delete(false); else { i.Attributes = FileAttributes.Normal; i.Delete(); }
                    } else if (IsDir(i)) DeleteTree(i.FullName);
                    else { if ((i.Attributes & FileAttributes.ReadOnly) != 0) i.Attributes = FileAttributes.Normal; i.Delete(); }
                } catch { }
            }
            try { di.Attributes = FileAttributes.Directory; di.Delete(false); } catch { }
        } catch { }
    }

    public static string[] DeleteForGood(string[] paths) {
        var left = new List<string>();
        foreach (var p in paths) {
            try {
                if (Directory.Exists(p)) DeleteTree(p);
                else if (File.Exists(p)) {
                    var f = new FileInfo(p);
                    if ((f.Attributes & FileAttributes.ReadOnly) != 0) f.Attributes = FileAttributes.Normal;
                    f.Delete();
                }
            } catch { }
            if (Exists(p)) left.Add(p);
        }
        return left.ToArray();
    }

    public static void StartRecycle(ClnItem[] items) { StartRemove(items, false); }

    public static void StartRemove(ClnItem[] items, bool forGood) {
        if (Scanning || Recycling) return;
        Cancel = false;
        Recycling = true;
        DoneCount = 0; TotalCount = items.Length;
        var t = new Thread(() => {
            try {
                foreach (var it in items) {
                    if (Cancel) break;
                    try {
                        string[] targets;
                        if (it.Kind == "contents") targets = ChildrenOlderThan(it.Path, it.MinAge);
                        else if (it.Kind == "files") targets = it.Files;
                        else targets = new[] { it.Path };
                        Current = it.Label;
                        it.Total = targets.Length;
                        var left = new List<string>();
                        if (forGood) left.AddRange(DeleteForGood(targets));
                        else {
                            // anything too big for the Recycle Bin is deleted for good (the user was told before)
                            var toBin = new List<string>(); var tooBig = new List<string>();
                            long cap = it.TooBig ? BinCapacity(it.Path) : long.MaxValue;
                            foreach (var p in targets) {
                                if (it.TooBig && EntryStats(p)[0] > cap) tooBig.Add(p); else toBin.Add(p);
                            }
                            if (tooBig.Count > 0) left.AddRange(DeleteForGood(tooBig.ToArray()));
                            if (toBin.Count > 0 && !Cancel) left.AddRange(Recycle(toBin.ToArray()));
                        }
                        it.Left = left.Count;
                        string how = forGood ? "Deleted" : (it.TooBig ? "Removed" : "Recycled");
                        if (left.Count == 0) LogLine(how, it.Size, it.Path);
                        else LogLine("Partly", it.Size, it.Path + "  (" + left.Count + " of " + it.Total + " skipped, e.g. " + left[0] + ")");
                    } catch { it.Left = Math.Max(1, it.Total); }
                    DoneCount++;
                }
            } catch { }
            finally { Recycling = false; }
        });
        t.SetApartmentState(ApartmentState.STA);         // shell file operations want STA
        t.IsBackground = true;
        t.Start();
    }
}
}
'@

# ---------------------------------------------------------------- helpers for the window
function Get-ClnCacheTargets {
    $L = $env:LOCALAPPDATA; $R = $env:APPDATA; $P = $env:ProgramData; $W = $env:WINDIR
    $t = New-Object System.Collections.ArrayList
    function Add-T([string]$label, [string]$path, [int]$age) { if ($path) { [void]$t.Add(@($label, $path, $age)) } }
    Add-T (T 'cl_c_temp') $env:TEMP 1
    Add-T (T 'cl_c_wintemp') (Join-Path $W 'Temp') 1
    Add-T (T 'cl_c_dumps') (Join-Path $L 'CrashDumps') 0
    Add-T (T 'cl_c_wer') (Join-Path $L 'Microsoft\Windows\WER') 0
    Add-T (T 'cl_c_werarch') (Join-Path $P 'Microsoft\Windows\WER\ReportArchive') 0
    Add-T (T 'cl_c_werq') (Join-Path $P 'Microsoft\Windows\WER\ReportQueue') 0
    Add-T (T 'cl_c_d3d') (Join-Path $L 'D3DSCache') 0
    Add-T (T 'cl_c_nvdx') (Join-Path $L 'NVIDIA\DXCache') 0
    Add-T (T 'cl_c_nvgl') (Join-Path $L 'NVIDIA\GLCache') 0
    Add-T (T 'cl_c_inet') (Join-Path $L 'Microsoft\Windows\INetCache') 0
    Add-T ((T 'cl_c_app') -f 'pip') (Join-Path $L 'pip\cache') 0
    Add-T ((T 'cl_c_app') -f 'npm') (Join-Path $L 'npm-cache') 0
    Add-T ((T 'cl_c_app') -f 'Discord') (Join-Path $R 'discord\Cache') 0
    Add-T ((T 'cl_c_app') -f 'Discord Code') (Join-Path $R 'discord\Code Cache') 0
    Add-T ((T 'cl_c_app') -f 'Slack') (Join-Path $R 'Slack\Cache') 0
    Add-T ((T 'cl_c_app') -f 'Teams') (Join-Path $R 'Microsoft\Teams\Cache') 0
    Add-T ((T 'cl_c_app') -f 'Spotify') (Join-Path $L 'Spotify\Data') 0
    $chromium = @(
        @('Chrome', (Join-Path $L 'Google\Chrome\User Data')),
        @('Edge', (Join-Path $L 'Microsoft\Edge\User Data')),
        @('Brave', (Join-Path $L 'BraveSoftware\Brave-Browser\User Data')),
        @('Opera', (Join-Path $R 'Opera Software\Opera Stable'))
    )
    foreach ($b in $chromium) {
        if (-not (Test-Path -LiteralPath $b[1])) { continue }
        $profiles = @($b[1])
        try {
            foreach ($d in [IO.Directory]::GetDirectories($b[1])) {
                $n = [IO.Path]::GetFileName($d)
                if ($n -eq 'Default' -or $n.StartsWith('Profile ')) { $profiles += $d }
            }
        } catch { }
        foreach ($pr in $profiles) {
            foreach ($sub in 'Cache', 'Code Cache', 'GPUCache') {
                $p = Join-Path $pr $sub
                if (Test-Path -LiteralPath $p) { Add-T ((T 'cl_c_browser') -f $b[0], $sub, [IO.Path]::GetFileName($pr)) $p 0 }
            }
        }
    }
    $ff = Join-Path $L 'Mozilla\Firefox\Profiles'
    if (Test-Path -LiteralPath $ff) {
        try {
            foreach ($d in [IO.Directory]::GetDirectories($ff)) {
                $p = Join-Path $d 'cache2'
                if (Test-Path -LiteralPath $p) { Add-T ((T 'cl_c_browser') -f 'Firefox', 'cache', [IO.Path]::GetFileName($d)) $p 0 }
            }
        } catch { }
    }
    return , $t
}

function Get-ClnNote($it) {
    $n = ''
    switch ([string]$it.NoteKey) {
        'left_old'    { $n = (T 'cl_n_left_old') -f $it.NoteArg }
        'left_recent' { $n = T 'cl_n_left_recent' }
        'cache'       { $n = T 'cl_n_cache' }
        'cache_age'   { $n = (T 'cl_n_cache_age') -f $it.MinAge }
        'old'         { $n = (T 'cl_n_old') -f $it.NoteArg }
        'old_all'     { $n = (T 'cl_n_old_all') -f $it.NoteArg }
        'large'       { $n = T 'cl_n_large' }
    }
    if ($it.Admin) { $n += (T 'cl_n_admin') }
    if ($it.TooBig) { $n += (T 'cl_n_toobig') }
    return $n
}

function Test-ClnRisky($it) {
    return ($it.Cat -eq 'large' -or $it.NoteKey -eq 'left_recent' -or $it.NoteKey -eq 'old_all')
}

function Format-ClnDate([long]$ticks) {
    if ($ticks -le 0) { return '' }
    try { return (New-Object DateTime($ticks, [DateTimeKind]::Utc)).ToLocalTime().ToString('yyyy-MM-dd') } catch { return '' }
}

function Add-ClnRow($it) {
    $ix = $script:clItems.Add($it)
    $r = $script:clTbl.NewRow()
    $r['Sel'] = $false
    $r['Ix'] = $ix
    $r['CatKey'] = [string]$it.Cat
    $r['Cat'] = (T ('cl_cat_' + $it.Cat))
    $r['Loc'] = [string]$it.Label
    $r['Size'] = [long]$it.Size
    if ($it.Size -gt 0) { $r['SizeText'] = (Format-Size ([double]$it.Size)) } else { $r['SizeText'] = '0 KB' }
    $r['Used'] = (Format-ClnDate $it.Newest)
    $r['Note'] = (Get-ClnNote $it)
    $r['Sugg'] = [bool]$it.Suggested
    if ($it.TooBig) { $r['Tone'] = 'warn' } elseif ($it.Suggested) { $r['Tone'] = 'ok' } elseif (Test-ClnRisky $it) { $r['Tone'] = 'warn' } else { $r['Tone'] = '' }
    $script:clTbl.Rows.Add($r)
}

function Update-ClnTotal {
    $n = 0; [double]$sz = 0
    foreach ($r in $script:clTbl.Rows) { if ($r['Sel'] -eq $true) { $n++; $sz += [double]$r['Size'] } }
    $script:clTotal.Text = ((T 'cl_ticked') -f $n, (Format-Size $sz))
}

function Set-ClnBusy([bool]$busy) {
    foreach ($b in $script:clScan, $script:clRecycle, $script:clSugg, $script:clAllBtn, $script:clPerm, $script:clNone, $script:clLeft, $script:clCache, $script:clOld, $script:clLarge, $script:clAll, $script:clMonths, $script:clUnused) { $b.IsEnabled = -not $busy }
    $script:clStop.IsEnabled = $busy
    $script:clBar.IsIndeterminate = $busy -and $script:clMode -ne 'recycle'
    $script:clBar.Value = 0
    if ($busy) { $script:clBar.Visibility = 'Visible' } else { $script:clBar.Visibility = 'Hidden' }
}

function Start-ClnScan {
    $o = New-Object Uai.ClnOptions
    $o.Left = [bool]$script:clLeft.IsChecked
    $o.Cache = [bool]$script:clCache.IsChecked
    $o.Old = [bool]$script:clOld.IsChecked
    $o.Large = [bool]$script:clLarge.IsChecked
    if (-not ($o.Left -or $o.Cache -or $o.Old -or $o.Large)) { Msg (T 'cl_pick_one'); return }
    $o.AllTypes = [bool]$script:clAll.IsChecked
    $m = 6; if (-not [int]::TryParse($script:clMonths.Text, [ref]$m) -or $m -lt 1) { $m = 6; $script:clMonths.Text = '6' }
    $u = 180; if (-not [int]::TryParse($script:clUnused.Text, [ref]$u) -or $u -lt 1) { $u = 180; $script:clUnused.Text = '180' }
    $o.Months = $m; $o.UnusedDays = $u
    $local = [string]$env:LOCALAPPDATA
    $lowLocal = ''; if ($local) { $lowLocal = Join-Path (Split-Path -Parent $local) 'LocalLow' }
    $o.RootLabels = [string[]]@('Roaming', 'Local', 'LocalLow', 'ProgramData')
    $o.RootPaths = [string[]]@([string]$env:APPDATA, $local, $lowLocal, [string]$env:ProgramData)
    $o.Local = $local; $o.Roaming = [string]$env:APPDATA; $o.Temp = [string]$env:TEMP
    $o.ProgramData = [string]$env:ProgramData; $o.WinDir = [string]$env:WINDIR
    $pd = @([string]$env:ProgramFiles, [string]${env:ProgramFiles(x86)})
    if ($local) { $pd += (Join-Path $local 'Programs') }
    $o.ProgramDirs = [string[]]@($pd | Where-Object { $_ })
    $ct = Get-ClnCacheTargets
    $o.CacheLabels = [string[]]@($ct | ForEach-Object { [string]$_[0] })
    $o.CachePaths = [string[]]@($ct | ForEach-Object { [string]$_[1] })
    $o.CacheAges = [int[]]@($ct | ForEach-Object { [int]$_[2] })

    $script:clTbl.Rows.Clear()
    $script:clItems.Clear()
    Update-ClnTotal
    $script:clMode = 'scan'
    [Uai.Cln]::StartScan($o)
    Set-ClnBusy $true
    Write-Log 'Cleaner: scan started'
}

function Finish-ClnScan {
    $script:clMode = ''
    Set-ClnBusy $false
    [double]$all = 0; [double]$sug = 0
    foreach ($it in $script:clItems) { $all += $it.Size; if ($it.Suggested) { $sug += $it.Size } }
    if ([Uai.Cln]::Cancel) { $script:clStatus.Text = ((T 'cl_stopped') -f $script:clItems.Count) }
    else { $script:clStatus.Text = ((T 'cl_done') -f $script:clItems.Count, (Format-Size $all), (Format-Size $sug)) }
    Write-Log ('Cleaner: scan finished, ' + $script:clItems.Count + ' items')
}

function Start-ClnRecycle {
    $rows = @($script:clTbl.Rows | Where-Object { $_['Sel'] -eq $true })
    if ($rows.Count -eq 0) { Msg (T 'cl_none_ticked'); return }
    $items = New-Object System.Collections.ArrayList
    [double]$sz = 0; $risky = 0
    foreach ($r in $rows) {
        $it = $script:clItems[[int]$r['Ix']]
        [void]$items.Add($it); $sz += $it.Size
        if (Test-ClnRisky $it) { $risky++ }
    }
    $forGood = [bool]$script:clPerm.IsChecked
    if ($forGood) { $q = ((T 'cl_confirm_del') -f $items.Count, (Format-Size $sz)) + "`r`n`r`n" }
    else { $q = ((T 'cl_confirm') -f $items.Count, (Format-Size $sz)) + "`r`n`r`n" }
    if ($risky -gt 0) { $q += ((T 'cl_confirm_risky') -f $risky) + "`r`n`r`n" }
    if (-not $forGood) {
        $big = @($items | Where-Object { $_.TooBig })
        if ($big.Count -gt 0) {
            [double]$bs = 0; foreach ($x in $big) { $bs += $x.Size }
            $cap = [Uai.Cln]::BinCapacity([string]$big[0].Path)
            $q += ((T 'cl_confirm_big') -f $big.Count, (Format-Size $bs), (Format-Size ([double]$cap))) + "`r`n`r`n"
        }
    }
    if ($forGood) { $q += (T 'cl_confirm_del_tail') } else { $q += (T 'cl_confirm_tail') }
    $a = [System.Windows.MessageBox]::Show($q, (T 'cl_title'), 'YesNo', 'Warning')
    if ([string]$a -ne 'Yes') { return }
    $script:clPending = $items
    $script:clForGood = $forGood
    $script:clMode = 'recycle'
    try { [Uai.Cln]::Owner = (New-Object System.Windows.Interop.WindowInteropHelper($script:clWin)).Handle } catch { }
    [Uai.Cln]::LogFile = $script:clLogFile
    if ($forGood) { $script:clStatus.Text = (T 'cl_deleting') } else { $script:clStatus.Text = (T 'cl_recycling') }
    [Uai.Cln]::StartRemove([Uai.ClnItem[]]$items.ToArray(), $forGood)
    Set-ClnBusy $true
    if ($forGood) { Write-Log ('Cleaner: deleting ' + $items.Count + ' items for good') }
    else { Write-Log ('Cleaner: moving ' + $items.Count + ' items to the Recycle Bin') }
}

function Finish-ClnRecycle {
    $script:clMode = ''
    Set-ClnBusy $false
    $done = 0; $part = 0; [double]$freed = 0
    $byIx = @{}
    for ($i = 0; $i -lt $script:clItems.Count; $i++) { $byIx[$script:clItems[$i]] = $i }
    foreach ($it in $script:clPending) {
        $ix = $byIx[$it]
        $row = $null
        foreach ($r in $script:clTbl.Rows) { if ([int]$r['Ix'] -eq $ix) { $row = $r; break } }
        if ($it.Left -lt 0) {
            if ($row) { $row['Sel'] = $false }
        } elseif ($it.Left -eq 0) {
            $done++; $freed += $it.Size
            if ($row) { $script:clTbl.Rows.Remove($row) }
        } else {
            $part++
            if ($row) {
                $row['Sel'] = $false
                $row['Note'] = ((T 'cl_n_skipped') -f $it.Left, $it.Total)
                $row['Tone'] = 'warn'
            }
        }
    }
    $script:clPending = $null
    Update-ClnTotal
    if ($script:clForGood) { $txt = ((T 'cl_deleted') -f $done, (Format-Size $freed)) } else { $txt = ((T 'cl_recycled') -f $done, (Format-Size $freed)) }
    if ($part -gt 0) { $txt += ' ' + ((T 'cl_partial') -f $part) }
    if ([Uai.Cln]::Cancel) { $txt = ((T 'cl_stopped_del') -f $done) }
    $script:clStatus.Text = $txt
    Write-Log ('Cleaner: ' + $done + ' items removed, ' + $part + ' partly skipped')
}

function Invoke-ClnTick {
    $it = $null; $n = 0
    while ($n -lt 300 -and [Uai.Cln]::Items.TryDequeue([ref]$it)) { Add-ClnRow $it; $n++ }
    if ($script:clMode -eq 'scan') {
        if ([Uai.Cln]::Scanning -or [Uai.Cln]::Items.Count -gt 0) {
            $cur = [string][Uai.Cln]::Current
            if ($cur) { $script:clStatus.Text = ((T 'cl_scanning') -f $cur) }
        } else { Finish-ClnScan }
    } elseif ($script:clMode -eq 'recycle') {
        if (-not [Uai.Cln]::Recycling) { Finish-ClnRecycle }
        else {
            $tot = [Uai.Cln]::TotalCount; $dn = [Uai.Cln]::DoneCount
            if ($tot -gt 0) { $script:clBar.Maximum = $tot; $script:clBar.Value = $dn }
            $script:clStatus.Text = ((T 'cl_removing') -f ([Math]::Min($dn + 1, $tot)), $tot, [string][Uai.Cln]::Current)
        }
    }
}

function Open-ClnRow($row) {
    if (-not $row) { return }
    $it = $script:clItems[[int]$row['Ix']]
    $p = [string]$it.Path
    try {
        if (Test-Path -LiteralPath $p) { [void](Start-Proc 'explorer.exe' ('"' + $p + '"') $false $null) }
    } catch { Msg $_.Exception.Message 'Warning' }
}

# ---------------------------------------------------------------- the window
function Show-Cleaner($owner) {
    if (-not ('Uai.Cln' -as [type])) {
        Add-Type -TypeDefinition $script:ClnCode -Language CSharp
    }
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="[[cl_title]]" Width="1140" Height="740" MinWidth="900" MinHeight="500" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" UseLayoutRounding="True">
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel>
    <Border DockPanel.Dock="Top" Padding="20,16,20,12" Background="@Panel@" BorderBrush="@Border@" BorderThickness="0,0,0,1">
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Top">
          <Button x:Name="btnStop" Content="[[cl_stop]]" Margin="0,0,8,0" IsEnabled="False" MinWidth="80"/>
          <Button x:Name="btnScan" Style="{StaticResource Strong}" MinWidth="120">
            <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE721;" VerticalAlignment="Center" Margin="0,0,7,0"/><TextBlock Text="[[cl_scan]]"/></StackPanel>
          </Button>
        </StackPanel>
        <StackPanel Margin="0,0,16,0">
          <StackPanel Orientation="Horizontal">
            <Border Width="34" Height="34" CornerRadius="9" Background="@K1Bg@" BorderBrush="@K1Bd@" BorderThickness="1" Margin="0,0,12,0">
              <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE74D;" FontSize="16" Foreground="@K1Fg@" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <StackPanel VerticalAlignment="Center">
              <TextBlock Text="[[cl_title]]" FontSize="18" FontWeight="SemiBold"/>
              <TextBlock Text="[[cl_sub]]" Foreground="@Sub@" FontSize="12" TextWrapping="Wrap" Margin="0,2,0,0"/>
            </StackPanel>
          </StackPanel>
          <WrapPanel Margin="0,12,0,0">
            <CheckBox x:Name="chkLeft" Content="[[cl_left]]" IsChecked="True" Margin="0,4,22,4"/>
            <CheckBox x:Name="chkCache" Content="[[cl_cache]]" IsChecked="True" Margin="0,4,22,4"/>
            <CheckBox x:Name="chkOld" Content="[[cl_old]]" IsChecked="True" Margin="0,4,22,4"/>
            <CheckBox x:Name="chkLarge" Content="[[cl_large]]" Margin="0,4,22,4"/>
          </WrapPanel>
          <WrapPanel Margin="0,6,0,0">
            <TextBlock Text="[[cl_months]]" Foreground="@Sub@" VerticalAlignment="Center"/>
            <TextBox x:Name="txtMonths" Text="6" Width="54" MinHeight="28" Margin="8,0,18,0" HorizontalContentAlignment="Center"/>
            <CheckBox x:Name="chkAllTypes" Content="[[cl_alltypes]]" Margin="0,4,22,4"/>
            <TextBlock Text="[[cl_unused]]" Foreground="@Sub@" VerticalAlignment="Center"/>
            <TextBox x:Name="txtUnused" Text="180" Width="62" MinHeight="28" Margin="8,0,0,0" HorizontalContentAlignment="Center"/>
          </WrapPanel>
        </StackPanel>
      </DockPanel>
    </Border>
    <Border DockPanel.Dock="Bottom" Padding="16,10" Background="@Panel@" BorderBrush="@Border@" BorderThickness="0,1,0,0">
      <DockPanel>
        <Button x:Name="btnRecycle" DockPanel.Dock="Right" Style="{StaticResource Primary}" Margin="8,0,0,0">
          <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE74D;" VerticalAlignment="Center" Margin="0,0,7,0"/><TextBlock x:Name="txtRecycle" Text="[[cl_recycle]]"/></StackPanel>
        </Button>
        <CheckBox x:Name="chkPermanent" DockPanel.Dock="Right" Content="[[cl_permanent]]" VerticalAlignment="Center" Margin="12,0,6,0"/>
        <StackPanel Orientation="Horizontal">
          <Button x:Name="btnSugg" Content="[[cl_tick_sugg]]" Margin="0,0,6,0"/>
          <Button x:Name="btnAllTick" Content="[[cl_tick_all]]" Margin="0,0,6,0"/>
          <Button x:Name="btnNone" Content="[[cl_untick]]" Margin="0,0,6,0"/>
          <Button x:Name="btnOpen" Content="[[cl_open]]" Margin="0,0,6,0"/>
          <Button x:Name="btnHistory" Content="[[cl_history]]" Margin="0,0,16,0"/>
          <TextBlock x:Name="txtTotal" VerticalAlignment="Center" FontWeight="SemiBold"/>
        </StackPanel>
      </DockPanel>
    </Border>
    <DockPanel DockPanel.Dock="Bottom" Margin="20,6,20,6">
      <ProgressBar x:Name="bar" DockPanel.Dock="Right" Width="170" Height="4" Visibility="Hidden"/>
      <TextBlock x:Name="txtStatus" Text="[[cl_ready]]" Foreground="@Sub@" TextTrimming="CharacterEllipsis" Margin="0,0,12,0"/>
    </DockPanel>
    <DockPanel DockPanel.Dock="Top" Margin="20,12,20,8">
      <TextBlock Text="[[cl_show]]" VerticalAlignment="Center" Margin="0,0,8,0"/>
      <ComboBox x:Name="cmbShow" Width="170"/>
      <TextBlock Text="[[cl_hint]]" Foreground="@Sub@" FontSize="12" VerticalAlignment="Center" Margin="16,0,0,0"/>
    </DockPanel>
    <DataGrid x:Name="grid" Margin="20,0,20,4" AutoGenerateColumns="False" CanUserAddRows="False" CanUserDeleteRows="False"
              CanUserResizeRows="False" HeadersVisibility="Column" GridLinesVisibility="Horizontal" SelectionMode="Extended"
              RowHeight="32" BorderThickness="1">
      <DataGrid.CellStyle>
        <Style TargetType="DataGridCell" BasedOn="{StaticResource {x:Type DataGridCell}}">
          <Style.Triggers>
            <DataTrigger Binding="{Binding Tone}" Value="ok"><Setter Property="Foreground" Value="@OkFg@"/></DataTrigger>
            <DataTrigger Binding="{Binding Tone}" Value="warn"><Setter Property="Foreground" Value="@NewFg@"/></DataTrigger>
          </Style.Triggers>
        </Style>
      </DataGrid.CellStyle>
      <DataGrid.Columns>
        <DataGridTemplateColumn Width="44" SortMemberPath="Sel" CanUserResize="False">
          <DataGridTemplateColumn.CellTemplate>
            <DataTemplate>
              <CheckBox IsChecked="{Binding Sel, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}" Padding="0" Margin="0" HorizontalAlignment="Center" Focusable="False"/>
            </DataTemplate>
          </DataGridTemplateColumn.CellTemplate>
        </DataGridTemplateColumn>
        <DataGridTextColumn Header="[[cl_col_type]]" Binding="{Binding Cat}" Width="100" IsReadOnly="True"/>
        <DataGridTextColumn Header="[[cl_col_loc]]" Binding="{Binding Loc}" Width="*" MinWidth="220" IsReadOnly="True"/>
        <DataGridTextColumn Header="[[cl_col_size]]" Binding="{Binding SizeText}" SortMemberPath="Size" Width="90" IsReadOnly="True"/>
        <DataGridTextColumn Header="[[cl_col_used]]" Binding="{Binding Used}" Width="105" IsReadOnly="True"/>
        <DataGridTextColumn Header="[[cl_col_note]]" Binding="{Binding Note}" Width="1.5*" MinWidth="240" IsReadOnly="True"/>
      </DataGrid.Columns>
    </DataGrid>
  </DockPanel>
</Window>
'@
    $w = New-Win $xaml $owner
    $script:clWin = $w
    $script:clScan = $w.FindName('btnScan'); $script:clStop = $w.FindName('btnStop')
    $script:clLeft = $w.FindName('chkLeft'); $script:clCache = $w.FindName('chkCache')
    $script:clOld = $w.FindName('chkOld'); $script:clLarge = $w.FindName('chkLarge')
    $script:clAll = $w.FindName('chkAllTypes'); $script:clMonths = $w.FindName('txtMonths'); $script:clUnused = $w.FindName('txtUnused')
    $script:clRecycle = $w.FindName('btnRecycle'); $script:clSugg = $w.FindName('btnSugg'); $script:clNone = $w.FindName('btnNone')
    $script:clAllBtn = $w.FindName('btnAllTick'); $script:clPerm = $w.FindName('chkPermanent'); $script:clRecycleText = $w.FindName('txtRecycle')
    $script:clLogFile = Join-Path $DataDir 'cleaner-log.txt'
    $script:clHist = $w.FindName('btnHistory')
    $script:clOpen = $w.FindName('btnOpen'); $script:clTotal = $w.FindName('txtTotal'); $script:clStatus = $w.FindName('txtStatus')
    $script:clBar = $w.FindName('bar'); $script:clGrid = $w.FindName('grid'); $script:clShow = $w.FindName('cmbShow')
    $script:clMode = ''
    $script:clPending = $null
    $script:clItems = New-Object System.Collections.ArrayList

    $tbl = New-Object System.Data.DataTable
    [void]$tbl.Columns.Add('Sel', [bool])
    [void]$tbl.Columns.Add('Ix', [int])
    [void]$tbl.Columns.Add('CatKey', [string])
    [void]$tbl.Columns.Add('Cat', [string])
    [void]$tbl.Columns.Add('Loc', [string])
    [void]$tbl.Columns.Add('Size', [long])
    [void]$tbl.Columns.Add('SizeText', [string])
    [void]$tbl.Columns.Add('Used', [string])
    [void]$tbl.Columns.Add('Note', [string])
    [void]$tbl.Columns.Add('Sugg', [bool])
    [void]$tbl.Columns.Add('Tone', [string])
    $script:clTbl = $tbl
    $script:clGrid.ItemsSource = $tbl.DefaultView
    $tbl.add_ColumnChanged({ param($s, $e) if ($e.Column.ColumnName -eq 'Sel') { Update-ClnTotal } })

    Fill-Combo $script:clShow @(@('', (T 'cl_f_all')), @('left', (T 'cl_cat_left')), @('cache', (T 'cl_cat_cache')), @('old', (T 'cl_cat_old')), @('large', (T 'cl_cat_large'))) ''
    $script:clGrid.AddHandler([System.Windows.Controls.Primitives.ToggleButton]::ClickEvent, [System.Windows.RoutedEventHandler]{ param($src, $e)
        try {
            $rv = $e.OriginalSource.DataContext
            if ($rv -is [System.Data.DataRowView]) { $rv.EndEdit() }
            [void]$script:clGrid.CommitEdit('Row', $true)
        } catch { }
    })
    $script:clShow.add_SelectionChanged({
        try { [void]$script:clGrid.CommitEdit('Row', $true) } catch { }
        $v = Get-ComboValue $script:clShow
        if ($v) { $script:clTbl.DefaultView.RowFilter = "CatKey = '" + $v + "'" } else { $script:clTbl.DefaultView.RowFilter = '' }
    })
    Update-ClnTotal

    $script:clScan.add_Click({ try { Start-ClnScan } catch { Set-ClnBusy $false; $script:clMode = ''; Msg $_.Exception.Message 'Warning' } })
    $script:clStop.add_Click({ [Uai.Cln]::Cancel = $true; $script:clStop.IsEnabled = $false })
    $script:clHist.add_Click({
        if (Test-Path -LiteralPath $script:clLogFile) { [void](Start-Proc 'notepad.exe' ('"' + $script:clLogFile + '"') $false $null) }
        else { Msg (T 'cl_history_none') }
    })
    $script:clRecycle.add_Click({ try { Start-ClnRecycle } catch { Set-ClnBusy $false; $script:clMode = ''; Msg $_.Exception.Message 'Warning' } })
    $script:clSugg.add_Click({
        foreach ($rv in @($script:clTbl.DefaultView)) { if ($rv.Row['Sugg'] -eq $true) { $rv.Row['Sel'] = $true } }
    })
    $script:clAllBtn.add_Click({
        foreach ($rv in @($script:clTbl.DefaultView)) { if ($rv.Row['Sel'] -ne $true) { $rv.Row['Sel'] = $true } }
    })
    $script:clPerm.IsChecked = [bool]$script:S['clPermanent']
    $updPerm = {
        if ([bool]$script:clPerm.IsChecked) { $script:clRecycleText.Text = (T 'cl_delete') } else { $script:clRecycleText.Text = (T 'cl_recycle') }
        if ([bool]$script:S['clPermanent'] -ne [bool]$script:clPerm.IsChecked) {
            $script:S['clPermanent'] = [bool]$script:clPerm.IsChecked
            try { Save-Settings } catch { }
        }
    }
    $script:clPermUpd = $updPerm
    & $updPerm
    $script:clPerm.add_Checked({ & $script:clPermUpd })
    $script:clPerm.add_Unchecked({ & $script:clPermUpd })
    $script:clNone.add_Click({ foreach ($r in $script:clTbl.Rows) { if ($r['Sel'] -eq $true) { $r['Sel'] = $false } } })
    $script:clOpen.add_Click({
        $sel = @($script:clGrid.SelectedItems)
        foreach ($rv in ($sel | Select-Object -First 5)) { Open-ClnRow $rv.Row }
    })
    $script:clGrid.add_MouseDoubleClick({ param($s, $e)
        $src = $e.OriginalSource
        while ($src -and -not ($src -is [System.Windows.Controls.DataGridRow])) {
            if ($src -is [System.Windows.Controls.CheckBox]) { return }
            try { $src = [System.Windows.Media.VisualTreeHelper]::GetParent($src) } catch { $src = $null }
        }
        if ($src) { Open-ClnRow $src.Item.Row }
    })
    $script:clGrid.add_PreviewKeyDown({ param($s, $e)
        if ($e.Key -eq 'Space') {
            foreach ($rv in @($script:clGrid.SelectedItems)) { $rv.Row['Sel'] = -not [bool]$rv.Row['Sel'] }
            $e.Handled = $true
        }
    })

    $script:clTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:clTimer.Interval = [TimeSpan]::FromMilliseconds(200)
    $script:clTimer.add_Tick({ try { Invoke-ClnTick } catch { Write-Log ('Cleaner tick error: ' + $_.Exception.Message) } })
    $script:clTimer.Start()

    $w.add_Closing({ param($s, $e)
        if ([Uai.Cln]::Recycling) { [Uai.Cln]::Cancel = $true; $e.Cancel = $true; return }
        [Uai.Cln]::Cancel = $true
        try { $script:clTimer.Stop() } catch { }
    })
    [void]$w.ShowDialog()
}
