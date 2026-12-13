// Small launcher so the app can be started as an .exe. Built by Make-Exe.cmd.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

static class Launcher
{
    [STAThread]
    static void Main()
    {
        string dir = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
        string ps1 = Path.Combine(Path.Combine(dir, "App"), "Run.ps1");
        if (!File.Exists(ps1)) ps1 = Path.Combine(Path.Combine(dir, "App"), "Installer.ps1");
        if (!File.Exists(ps1))
        {
            System.Windows.Forms.MessageBox.Show("App\\Installer.ps1 was not found next to this program.", "USB App Installer");
            return;
        }
        ProcessStartInfo psi = new ProcessStartInfo("powershell.exe",
            "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + ps1 + "\"");
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = dir;
        Process.Start(psi);
    }
}
