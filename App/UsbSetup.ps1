#requires -version 5.1
# USB App Installer - setup: copies the app onto a USB drive that you pick.
# Keep this file plain ASCII.

$ErrorActionPreference = 'Stop'
$Title  = 'USB App Installer - Install to USB drive'
$AppDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root   = (Split-Path -Parent $AppDir).TrimEnd('\')
$ExeName = 'USB App Installer for Windows.exe'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function Format-Size([double]$bytes) {
    if ($bytes -ge 1GB) { return ('{0:N1} GB' -f ($bytes / 1GB)) }
    if ($bytes -ge 1MB) { return ('{0:N0} MB' -f ($bytes / 1MB)) }
    return ('{0:N0} KB' -f ($bytes / 1KB))
}

function Get-FolderSize([string]$path) {
    $sum = [double]0
    try {
        if (Test-Path -LiteralPath $path) {
            $m = Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
            if ($m -and $m.Sum) { $sum = [double]$m.Sum }
        }
    } catch { }
    return $sum
}

function Start-Hidden([string]$file, [string]$arguments) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $file
    $psi.Arguments = $arguments
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    return [System.Diagnostics.Process]::Start($psi)
}

function Wait-Proc($p) {
    while ($p -and -not $p.HasExited) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 80
    }
    if ($p) { return [int]$p.ExitCode }
    return 0
}

try {
    $repoDir  = Join-Path $Root 'Repo'
    $tmpDir   = Join-Path $Root 'Data\tmp'
    $repoSize = Get-FolderSize $repoDir
    $allSize  = Get-FolderSize $Root
    $tmpSize  = Get-FolderSize $tmpDir
    $baseSize = $allSize - $repoSize - $tmpSize
    if ($baseSize -lt 0) { $baseSize = 0 }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Title
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.ClientSize = New-Object System.Drawing.Size(500, 330)
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $ico = Join-Path $AppDir 'icon.ico'
    if (Test-Path -LiteralPath $ico) { try { $form.Icon = New-Object System.Drawing.Icon($ico) } catch { } }

    $head = New-Object System.Windows.Forms.Label
    $head.Text = 'Install USB App Installer to a USB drive'
    $head.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 12)
    $head.Location = New-Object System.Drawing.Point(18, 16)
    $head.Size = New-Object System.Drawing.Size(464, 26)
    $form.Controls.Add($head)

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = 'Which drive should it be installed on?'
    $lbl.Location = New-Object System.Drawing.Point(18, 54)
    $lbl.Size = New-Object System.Drawing.Size(464, 18)
    $form.Controls.Add($lbl)

    $cmb = New-Object System.Windows.Forms.ComboBox
    $cmb.DropDownStyle = 'DropDownList'
    $cmb.Location = New-Object System.Drawing.Point(18, 76)
    $cmb.Size = New-Object System.Drawing.Size(366, 24)
    $form.Controls.Add($cmb)

    $btnRefresh = New-Object System.Windows.Forms.Button
    $btnRefresh.Text = 'Refresh'
    $btnRefresh.Location = New-Object System.Drawing.Point(392, 75)
    $btnRefresh.Size = New-Object System.Drawing.Size(90, 26)
    $form.Controls.Add($btnRefresh)

    $chkAll = New-Object System.Windows.Forms.CheckBox
    $chkAll.Text = 'Also show hard drives (not only USB sticks)'
    $chkAll.Location = New-Object System.Drawing.Point(18, 110)
    $chkAll.Size = New-Object System.Drawing.Size(464, 22)
    $form.Controls.Add($chkAll)

    $chkRepo = New-Object System.Windows.Forms.CheckBox
    $chkRepo.Text = ('Copy the already downloaded installers too ({0})' -f (Format-Size $repoSize))
    $chkRepo.Checked = $true
    $chkRepo.Location = New-Object System.Drawing.Point(18, 136)
    $chkRepo.Size = New-Object System.Drawing.Size(464, 22)
    if ($repoSize -le 0) { $chkRepo.Checked = $false; $chkRepo.Enabled = $false; $chkRepo.Text = 'No downloaded installers to copy yet' }
    $form.Controls.Add($chkRepo)

    $note = New-Object System.Windows.Forms.Label
    $note.Text = 'WARNING: a USB stick is FORMATTED before installing. Everything on it is erased. Hard drives are never formatted; there the files are only copied. Unplug the drive and plug it back in afterwards to see its name and icon.'
    $note.ForeColor = [System.Drawing.Color]::FromArgb(200, 60, 40)
    $note.Location = New-Object System.Drawing.Point(18, 168)
    $note.Size = New-Object System.Drawing.Size(464, 54)
    $form.Controls.Add($note)

    $status = New-Object System.Windows.Forms.Label
    $status.Text = ''
    $status.Location = New-Object System.Drawing.Point(18, 230)
    $status.Size = New-Object System.Drawing.Size(464, 18)
    $form.Controls.Add($status)

    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Style = 'Marquee'
    $bar.MarqueeAnimationSpeed = 30
    $bar.Visible = $false
    $bar.Location = New-Object System.Drawing.Point(18, 252)
    $bar.Size = New-Object System.Drawing.Size(464, 10)
    $form.Controls.Add($bar)

    $btnInstall = New-Object System.Windows.Forms.Button
    $btnInstall.Text = 'Install'
    $btnInstall.Location = New-Object System.Drawing.Point(286, 286)
    $btnInstall.Size = New-Object System.Drawing.Size(96, 30)
    $form.Controls.Add($btnInstall)
    $form.AcceptButton = $btnInstall

    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = 'Close'
    $btnClose.Location = New-Object System.Drawing.Point(388, 286)
    $btnClose.Size = New-Object System.Drawing.Size(94, 30)
    $form.Controls.Add($btnClose)
    $form.CancelButton = $btnClose

    $script:Drives = @()
    $script:Busy = $false

    $loadDrives = {
        $cmb.Items.Clear()
        $script:Drives = @()
        $sys = ([string]$env:SystemDrive).TrimEnd('\')
        foreach ($d in [IO.DriveInfo]::GetDrives()) {
            try {
                if (-not $d.IsReady) { continue }
                $isUsb = ($d.DriveType -eq 'Removable')
                $isDisk = ($d.DriveType -eq 'Fixed')
                if (-not $isUsb -and -not ($isDisk -and $chkAll.Checked)) { continue }
                $name = $d.Name.TrimEnd('\')
                if ($name -eq $sys) { continue }
                if ($name -eq $Root) { continue }
                $label = [string]$d.VolumeLabel
                if (-not $label) { $label = 'no name' }
                [void]$cmb.Items.Add(('{0}   {1}   {2} free of {3}' -f $d.Name, $label, (Format-Size ([double]$d.AvailableFreeSpace)), (Format-Size ([double]$d.TotalSize))))
                $script:Drives += $d
            } catch { }
        }
        if ($cmb.Items.Count -gt 0) {
            $cmb.SelectedIndex = 0
            $status.Text = ''
            $btnInstall.Enabled = $true
        } else {
            $status.Text = 'No USB drive found. Plug one in and press Refresh.'
            $btnInstall.Enabled = $false
        }
    }

    $btnRefresh.Add_Click($loadDrives)
    $chkAll.Add_CheckedChanged($loadDrives)
    $btnClose.Add_Click({ if (-not $script:Busy) { $form.Close() } })
    $form.Add_FormClosing({ param($s, $e) if ($script:Busy) { $e.Cancel = $true } })

    $btnInstall.Add_Click({
        if ($script:Busy) { return }
        $ix = $cmb.SelectedIndex
        if ($ix -lt 0 -or $ix -ge $script:Drives.Count) { return }
        $d = $script:Drives[$ix]
        $drive = $d.Name
        if (-not $drive.EndsWith('\')) { $drive += '\' }
        $need = $baseSize
        if ($chkRepo.Checked) { $need += $repoSize }
        $willFormat = ([string]$d.DriveType -eq 'Removable')
        if ($willFormat -and ([string][IO.Path]::GetPathRoot($Root)).TrimEnd('\') -ieq $drive.TrimEnd('\')) {
            [void][System.Windows.Forms.MessageBox]::Show(('The app folder you are installing from is on {0} itself, and that drive would be erased. Copy the folder to the computer first and start the installer from there.' -f $drive), $Title, 'OK', 'Warning')
            return
        }
        $free = [double]0
        try {
            $tdi = New-Object IO.DriveInfo($drive)
            if ($willFormat) { $free = [double]$tdi.TotalSize } else { $free = [double]$tdi.AvailableFreeSpace }
        } catch { }
        if ($need + 20MB -gt $free) {
            [void][System.Windows.Forms.MessageBox]::Show(('Not enough free space on {0}. Needed: {1}, free: {2}.' -f $drive, (Format-Size $need), (Format-Size $free)), $Title, 'OK', 'Warning')
            return
        }
        if ($willFormat) {
            $lab = ''
            try { $lab = [string]$d.VolumeLabel } catch { }
            if (-not $lab) { $lab = 'no name' }
            $q = "WARNING`r`n`r`nThe USB drive {0} ({1}, {2}) will be FORMATTED.`r`n`r`nEVERYTHING on it will be erased and cannot be brought back.`r`n`r`nThen USB App Installer is installed on it. Windows will ask for administrator permission to format.`r`n`r`nFormat {0} and install?" -f $drive, $lab, (Format-Size ([double]$d.TotalSize))
            if ([System.Windows.Forms.MessageBox]::Show($q, $Title, 'YesNo', 'Warning', 'Button2') -ne 'Yes') { return }
        } else {
            $q = "Install USB App Installer to {0} ({1})?`r`n`r`nThis is a hard drive, so it is NOT formatted. Files are only copied." -f $drive, (Format-Size $need)
            if ([System.Windows.Forms.MessageBox]::Show($q, $Title, 'YesNo', 'Question') -ne 'Yes') { return }
        }

        $script:Busy = $true
        foreach ($c in $btnInstall, $btnClose, $btnRefresh, $cmb, $chkAll, $chkRepo) { $c.Enabled = $false }
        $bar.Visible = $true
        try {
            if ($willFormat) {
                $status.Text = ('Formatting {0} ...' -f $drive)
                [System.Windows.Forms.Application]::DoEvents()
                $sysRoot = ([string][IO.Path]::GetPathRoot($env:WINDIR)).TrimEnd('\')
                if ($drive.TrimEnd('\') -ieq $sysRoot) { throw 'The Windows drive is never formatted.' }
                $fp = $null
                try {
                    $fp = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\cmd.exe') -ArgumentList ('/c format.com ' + $drive.Substring(0, 2) + ' /FS:exFAT /Q /V:USBAPPS /X /Y') -Verb RunAs -WindowStyle Hidden -PassThru -ErrorAction Stop
                } catch { throw ('Formatting could not be started: ' + $_.Exception.Message + ' Nothing was changed.') }
                while (-not $fp.WaitForExit(200)) { [System.Windows.Forms.Application]::DoEvents() }
                if ($fp.ExitCode -ne 0) { throw ('Formatting {0} failed (code {1}). Close any windows or programs that use the drive and try again.' -f $drive, $fp.ExitCode) }
                $ready = $false
                for ($i = 0; $i -lt 50 -and -not $ready; $i++) {
                    try { $ready = (New-Object IO.DriveInfo($drive)).IsReady } catch { $ready = $false }
                    if (-not $ready) { Start-Sleep -Milliseconds 200 }
                }
                if (-not $ready) { throw 'The drive did not come back after formatting. Unplug it, plug it back in and try again.' }
            }
            $status.Text = ('Copying files to {0} ...' -f $drive)
            $a = '"{0}" "{1}." /E /R:1 /W:1 /NP /NFL /NDL /XF "{2}" "Install-To-USB.cmd" /XD "{3}"' -f $Root, $drive, $ExeName, $tmpDir
            if (-not $chkRepo.Checked) { $a += ' "' + $repoDir + '"' }
            $code = Wait-Proc (Start-Hidden 'robocopy.exe' $a)
            if ($code -ge 8) { throw ('Copying failed (robocopy code {0}). Check that the drive is not write-protected or full.' -f $code) }

            $status.Text = 'Building the program file on the drive ...'
            $exeOk = $false
            $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
            if (-not (Test-Path -LiteralPath $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
            $cs = Join-Path $drive 'App\Launcher.cs'
            $exe = Join-Path $drive $ExeName
            if ((Test-Path -LiteralPath $csc) -and (Test-Path -LiteralPath $cs)) {
                $ca = '/nologo /target:winexe /optimize+ /r:System.Windows.Forms.dll'
                $dico = Join-Path $drive 'App\icon.ico'
                if (Test-Path -LiteralPath $dico) { $ca += ' /win32icon:"' + $dico + '"' }
                $ca += ' /out:"' + $exe + '" "' + $cs + '"'
                $cc = Wait-Proc (Start-Hidden $csc $ca)
                $exeOk = ($cc -eq 0) -and (Test-Path -LiteralPath $exe)
            }
            $bar.Visible = $false
            # keep the drive tidy: only the program (and the Repo folder) stay visible
            foreach ($junk in 'Make-Exe.cmd', 'Make-Setup.cmd', 'Install-To-USB.cmd', 'Start-Debug.cmd', 'USB App Installer Setup.exe') {
                try { $jp = Join-Path $drive $junk; if (Test-Path -LiteralPath $jp) { Remove-Item -LiteralPath $jp -Force } } catch { }
            }
            if ($exeOk) {
                foreach ($pat in 'Installer-*-backup.ps1', 'Setup.cs', 'BuildSetup.ps1', 'UsbSetup.ps1', 'Launcher.cs') {
                    try { Get-ChildItem -LiteralPath (Join-Path $drive 'App') -Filter $pat -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue } catch { }
                }
            }
            foreach ($hn in 'autorun.inf', 'Start.cmd', 'README.txt', 'App', 'Data', 'Extras') {
                try { $hp = Join-Path $drive $hn; if (Test-Path -LiteralPath $hp) { $hi = Get-Item -LiteralPath $hp -Force; $hi.Attributes = $hi.Attributes -bor [IO.FileAttributes]::Hidden } } catch { }
            }
            if ($exeOk) {
                $status.Text = ('Installed on {0}.' -f $drive)
                $msg = "Done. USB App Installer is now on $drive`r`n`r`nUnplug the drive and plug it back in to see its name and icon. Then open the drive and start `"$ExeName`".`r`n`r`nOpen the drive now?"
            } else {
                $status.Text = ('Files copied to {0}, but the program file could not be built.' -f $drive)
                $msg = "The files are on $drive, but `"$ExeName`" could not be built on this PC.`r`n`r`nStart the app on the drive with Start.cmd, or run Make-Exe.cmd there.`r`n`r`nOpen the drive now?"
            }
            if ([System.Windows.Forms.MessageBox]::Show($msg, $Title, 'YesNo', 'Information') -eq 'Yes') {
                try { [void][System.Diagnostics.Process]::Start('explorer.exe', '"' + $drive + '"') } catch { }
            }
        } catch {
            $bar.Visible = $false
            $status.Text = 'Installation failed.'
            [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, $Title, 'OK', 'Error')
        } finally {
            $script:Busy = $false
            foreach ($c in $btnInstall, $btnClose, $btnRefresh, $cmb, $chkAll) { $c.Enabled = $true }
            if ($repoSize -gt 0) { $chkRepo.Enabled = $true }
        }
    })

    & $loadDrives
    [void]$form.ShowDialog()
} catch {
    [void][System.Windows.Forms.MessageBox]::Show(($_.Exception.Message + "`r`n" + $_.ScriptStackTrace), $Title, 'OK', 'Error')
}
