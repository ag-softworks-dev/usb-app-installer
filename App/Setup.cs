// USB App Installer - setup program. Built by Make-Setup.cmd.
// The app's files travel inside this program as an embedded zip named payload.zip.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Windows.Forms;

static class Program
{
    [STAThread]
    static void Main()
    {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new SetupForm());
    }
}

class SetupForm : Form
{
    const string AppName = "USB App Installer for Windows";
    const string ExeName = "USB App Installer for Windows.exe";

    ComboBox cmb;
    Button btnRefresh, btnInstall, btnClose;
    CheckBox chkAll, chkRepo;
    Label status;
    ProgressBar bar;
    List<DriveInfo> drives = new List<DriveInfo>();
    bool busy;
    string repoSource;
    long repoBytes;

    public SetupForm()
    {
        Text = AppName + " Setup";
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        ClientSize = new System.Drawing.Size(500, 330);
        Font = new Font("Segoe UI", 9f);
        try { this.Icon = System.Drawing.Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

        Label head = new Label();
        head.Text = "Install " + AppName + " to a USB drive";
        head.Font = new Font("Segoe UI Semibold", 12f);
        head.SetBounds(18, 16, 464, 26);
        Controls.Add(head);

        Label lbl = new Label();
        lbl.Text = "Which drive should it be installed on?";
        lbl.SetBounds(18, 54, 464, 18);
        Controls.Add(lbl);

        cmb = new ComboBox();
        cmb.DropDownStyle = ComboBoxStyle.DropDownList;
        cmb.SetBounds(18, 76, 366, 24);
        Controls.Add(cmb);

        btnRefresh = new Button();
        btnRefresh.Text = "Refresh";
        btnRefresh.SetBounds(392, 75, 90, 26);
        btnRefresh.Click += delegate { LoadDrives(); };
        Controls.Add(btnRefresh);

        chkAll = new CheckBox();
        chkAll.Text = "Also show hard drives (not only USB sticks)";
        chkAll.SetBounds(18, 110, 464, 22);
        chkAll.CheckedChanged += delegate { LoadDrives(); };
        Controls.Add(chkAll);

        chkRepo = new CheckBox();
        chkRepo.SetBounds(18, 136, 464, 22);
        Controls.Add(chkRepo);
        FindRepo();

        Label note = new Label();
        note.Text = "WARNING: a USB stick is FORMATTED before installing. Everything on it is erased. " +
                    "Hard drives are never formatted; there the files are only copied. " +
                    "Unplug the drive and plug it back in afterwards to see its name and icon.";
        note.ForeColor = Color.FromArgb(200, 60, 40);
        note.SetBounds(18, 168, 464, 54);
        Controls.Add(note);

        status = new Label();
        status.SetBounds(18, 230, 464, 18);
        Controls.Add(status);

        bar = new ProgressBar();
        bar.SetBounds(18, 252, 464, 10);
        bar.Visible = false;
        Controls.Add(bar);

        btnInstall = new Button();
        btnInstall.Text = "Install";
        btnInstall.SetBounds(286, 286, 96, 30);
        btnInstall.Click += Install;
        Controls.Add(btnInstall);
        AcceptButton = btnInstall;

        btnClose = new Button();
        btnClose.Text = "Close";
        btnClose.SetBounds(388, 286, 94, 30);
        btnClose.Click += delegate { if (!busy) Close(); };
        Controls.Add(btnClose);
        CancelButton = btnClose;

        FormClosing += delegate(object s, FormClosingEventArgs e) { if (busy) e.Cancel = true; };
        LoadDrives();
    }

    static string SizeText(double b)
    {
        if (b >= 1073741824.0) return (b / 1073741824.0).ToString("N1") + " GB";
        if (b >= 1048576.0) return (b / 1048576.0).ToString("N0") + " MB";
        return (b / 1024.0).ToString("N0") + " KB";
    }

    static long FolderBytes(string path)
    {
        long sum = 0;
        try
        {
            foreach (string f in Directory.GetFiles(path, "*", SearchOption.AllDirectories))
            {
                try { sum += new FileInfo(f).Length; } catch { }
            }
        }
        catch { }
        return sum;
    }

    // A "Repo" folder next to this setup program holds already downloaded installers; offer to copy it too.
    void FindRepo()
    {
        repoSource = null;
        repoBytes = 0;
        try
        {
            string here = Path.GetDirectoryName(Application.ExecutablePath);
            string repo = Path.Combine(here, "Repo");
            if (Directory.Exists(repo))
            {
                repoBytes = FolderBytes(repo);
                if (repoBytes > 0) repoSource = repo;
            }
        }
        catch { }
        if (repoSource != null)
        {
            chkRepo.Text = "Copy the already downloaded installers too (" + SizeText(repoBytes) + ")";
            chkRepo.Checked = true;
            chkRepo.Enabled = true;
        }
        else
        {
            chkRepo.Text = "No downloaded installers next to this setup to copy";
            chkRepo.Checked = false;
            chkRepo.Enabled = false;
        }
    }

    void LoadDrives()
    {
        cmb.Items.Clear();
        drives.Clear();
        string sys = Path.GetPathRoot(Environment.SystemDirectory).TrimEnd('\\');
        foreach (DriveInfo d in DriveInfo.GetDrives())
        {
            try
            {
                if (!d.IsReady) continue;
                bool usb = d.DriveType == DriveType.Removable;
                bool disk = d.DriveType == DriveType.Fixed;
                if (!usb && !(disk && chkAll.Checked)) continue;
                if (string.Equals(d.Name.TrimEnd('\\'), sys, StringComparison.OrdinalIgnoreCase)) continue;
                string label = d.VolumeLabel;
                if (string.IsNullOrEmpty(label)) label = "no name";
                cmb.Items.Add(d.Name + "   " + label + "   " + SizeText(d.AvailableFreeSpace) + " free of " + SizeText(d.TotalSize));
                drives.Add(d);
            }
            catch { }
        }
        if (cmb.Items.Count > 0)
        {
            cmb.SelectedIndex = 0;
            status.Text = "";
            btnInstall.Enabled = true;
        }
        else
        {
            status.Text = "No USB drive found. Plug one in and press Refresh.";
            btnInstall.Enabled = false;
        }
    }

    void SetBusy(bool on)
    {
        busy = on;
        btnInstall.Enabled = !on;
        btnClose.Enabled = !on;
        btnRefresh.Enabled = !on;
        cmb.Enabled = !on;
        chkAll.Enabled = !on;
        chkRepo.Enabled = !on && repoSource != null;
        bar.Visible = on;
    }

    void CopyFolder(string from, string to)
    {
        Directory.CreateDirectory(to);
        foreach (string f in Directory.GetFiles(from))
        {
            File.Copy(f, Path.Combine(to, Path.GetFileName(f)), true);
            Application.DoEvents();
        }
        foreach (string d in Directory.GetDirectories(from))
        {
            CopyFolder(d, Path.Combine(to, Path.GetFileName(d)));
        }
    }

    void FormatDrive(string drive)
    {
        DriveInfo di = new DriveInfo(drive);
        if (di.DriveType != DriveType.Removable) throw new Exception("Only USB sticks are formatted.");
        string sys = Path.GetPathRoot(Environment.SystemDirectory);
        if (string.Equals(sys, drive, StringComparison.OrdinalIgnoreCase)) throw new Exception("The Windows drive is never formatted.");
        string letter = drive.Substring(0, 2);
        ProcessStartInfo si = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "cmd.exe"), "/c format.com " + letter + " /FS:exFAT /Q /V:USBAPPS /X /Y");
        si.UseShellExecute = true;
        si.Verb = "runas";
        si.WindowStyle = ProcessWindowStyle.Hidden;
        Process p;
        try { p = Process.Start(si); }
        catch (System.ComponentModel.Win32Exception wx)
        {
            if (wx.NativeErrorCode == 1223) throw new Exception("Formatting was cancelled: the administrator permission question was answered No. Nothing was changed.");
            throw new Exception("Formatting could not be started: " + wx.Message + " Nothing was changed.");
        }
        if (p == null) throw new Exception("Could not start formatting.");
        while (!p.WaitForExit(200)) Application.DoEvents();
        if (p.ExitCode != 0) throw new Exception("Formatting " + drive + " failed (code " + p.ExitCode + "). Close any windows or programs that use the drive and try again.");
        for (int i = 0; i < 50; i++)
        {
            try { if (new DriveInfo(drive).IsReady) return; } catch { }
            System.Threading.Thread.Sleep(200);
            Application.DoEvents();
        }
        throw new Exception("The drive did not come back after formatting. Unplug it, plug it back in and try again.");
    }

    void Install(object sender, EventArgs e)
    {
        if (busy) return;
        int ix = cmb.SelectedIndex;
        if (ix < 0 || ix >= drives.Count) return;
        string drive = drives[ix].Name;
        if (!drive.EndsWith("\\")) drive += "\\";
        bool withRepo = chkRepo.Checked && repoSource != null;
        bool willFormat = drives[ix].DriveType == DriveType.Removable;
        if (willFormat)
        {
            string exeRoot = Path.GetPathRoot(Application.ExecutablePath);
            if (string.Equals(exeRoot, drive, StringComparison.OrdinalIgnoreCase))
            {
                MessageBox.Show("This setup program is on " + drive + " itself, and that drive would be erased. Copy the setup program to the computer first and start it from there.", Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            if (withRepo && repoSource.StartsWith(drive, StringComparison.OrdinalIgnoreCase))
            {
                MessageBox.Show("The downloaded installers are on " + drive + " itself, and that drive would be erased. Untick the option to copy them, or move them to the computer first.", Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
        }

        Stream payload = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip");
        if (payload == null)
        {
            MessageBox.Show("This setup program is incomplete: its files are missing. Build it again with Make-Setup.cmd.", Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return;
        }

        try
        {
            using (ZipArchive zip = new ZipArchive(payload, ZipArchiveMode.Read))
            {
                long need = 0;
                foreach (ZipArchiveEntry en in zip.Entries) need += en.Length;
                if (withRepo) need += repoBytes;
                DriveInfo target = new DriveInfo(drive);
                long free = willFormat ? target.TotalSize : target.AvailableFreeSpace;
                if (need + 20L * 1048576L > free)
                {
                    MessageBox.Show("Not enough free space on " + drive + ". Needed: " + SizeText(need) + ", free: " + SizeText(free) + ".", Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
                if (willFormat)
                {
                    string lab = "";
                    try { lab = target.VolumeLabel; } catch { }
                    if (string.IsNullOrEmpty(lab)) lab = "no name";
                    string warn = "WARNING\r\n\r\nThe USB drive " + drive + " (" + lab + ", " + SizeText(target.TotalSize) + ") will be FORMATTED.\r\n\r\n" +
                                  "EVERYTHING on it will be erased and cannot be brought back.\r\n\r\n" +
                                  "Then " + AppName + " is installed on it. Windows will ask for administrator permission to format.\r\n\r\n" +
                                  "Format " + drive + " and install?";
                    if (MessageBox.Show(warn, Text, MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
                }
                else
                {
                    if (MessageBox.Show("Install " + AppName + " to " + drive + " (" + SizeText(need) + ")?\r\n\r\nThis is a hard drive, so it is NOT formatted. Files are only copied.", Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
                }

                SetBusy(true);
                if (willFormat)
                {
                    status.Text = "Formatting " + drive + " ...";
                    Application.DoEvents();
                    FormatDrive(drive);
                }
                bar.Style = ProgressBarStyle.Continuous;
                bar.Minimum = 0;
                bar.Maximum = Math.Max(1, zip.Entries.Count);
                bar.Value = 0;
                status.Text = "Copying files to " + drive + " ...";
                string rootFull = Path.GetFullPath(drive);

                foreach (ZipArchiveEntry en in zip.Entries)
                {
                    string rel = en.FullName.Replace('/', '\\');
                    string dest = Path.GetFullPath(Path.Combine(drive, rel));
                    if (!dest.StartsWith(rootFull, StringComparison.OrdinalIgnoreCase)) continue;
                    // Keep the app list and settings that are already on the drive.
                    if (rel.StartsWith("Data\\", StringComparison.OrdinalIgnoreCase) && File.Exists(dest))
                    {
                        if (bar.Value < bar.Maximum) bar.Value++;
                        continue;
                    }
                    if (rel.EndsWith("\\") || en.Name.Length == 0)
                    {
                        Directory.CreateDirectory(dest);
                    }
                    else
                    {
                        Directory.CreateDirectory(Path.GetDirectoryName(dest));
                        if (File.Exists(dest))
                        {
                            try { File.SetAttributes(dest, FileAttributes.Normal); } catch { }
                        }
                        using (Stream src = en.Open())
                        using (FileStream dst = new FileStream(dest, FileMode.Create, FileAccess.Write))
                        {
                            src.CopyTo(dst);
                        }
                    }
                    if (bar.Value < bar.Maximum) bar.Value++;
                    Application.DoEvents();
                }
            }

            Directory.CreateDirectory(Path.Combine(drive, "Repo"));
            Directory.CreateDirectory(Path.Combine(drive, "Extras"));
            if (withRepo)
            {
                status.Text = "Copying the downloaded installers ...";
                bar.Style = ProgressBarStyle.Marquee;
                Application.DoEvents();
                CopyFolder(repoSource, Path.Combine(drive, "Repo"));
            }

            // keep the drive tidy: only the program (and the Repo folder) stay visible
            foreach (string junk in new string[] { "Make-Exe.cmd", "Make-Setup.cmd", "Install-To-USB.cmd", "Start-Debug.cmd" })
            {
                try { string jp = Path.Combine(drive, junk); if (File.Exists(jp)) { File.SetAttributes(jp, FileAttributes.Normal); File.Delete(jp); } } catch { }
            }
            foreach (string hf in new string[] { "autorun.inf", "Start.cmd", "README.txt" })
            {
                try { string hp = Path.Combine(drive, hf); if (File.Exists(hp)) File.SetAttributes(hp, File.GetAttributes(hp) | FileAttributes.Hidden); } catch { }
            }
            foreach (string hd in new string[] { "App", "Data", "Extras" })
            {
                try { string dp = Path.Combine(drive, hd); if (Directory.Exists(dp)) File.SetAttributes(dp, File.GetAttributes(dp) | FileAttributes.Hidden); } catch { }
            }

            SetBusy(false);
            status.Text = "Installed on " + drive + ".";
            string msg = "Done. " + AppName + " is now on " + drive + "\r\n\r\n" +
                         "Unplug the drive and plug it back in to see its name and icon. " +
                         "Then open the drive and start \"" + ExeName + "\".\r\n\r\nOpen the drive now?";
            if (MessageBox.Show(msg, Text, MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
            {
                try { Process.Start("explorer.exe", "\"" + drive + "\""); } catch { }
            }
        }
        catch (Exception ex)
        {
            SetBusy(false);
            status.Text = "Installation failed.";
            MessageBox.Show("Installation failed: " + ex.Message + "\r\n\r\nCheck that the drive is not write-protected or full.", Text, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
