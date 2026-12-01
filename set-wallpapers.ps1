# set-wallpapers.ps1
# Puts a different wallpaper on each active screen.
#
# How it works:
#   1. Asks Windows which screens are switched on right now (the same list Display settings uses),
#      including screens on USB / DisplayLink docks, with their true sizes in pixels, even when
#      Windows scaling (125%, 150% ...) differs between screens.
#   2. Numbers the screens 1, 2, 3 ... in Windows' display order (\\.\DISPLAY1, DISPLAY2 ...) and gives
#      screen 1 monitor1.jpg, screen 2 monitor2.jpg, and so on, for any number of screens.
#      .jpg, .jpeg, .png and .bmp all work (monitor1.png is fine too).
#   3. Builds one big picture the shape of your whole desktop, with each screen's picture cropped to
#      fill exactly the area of that screen, and sets it with the fit "Span". This works the same on
#      every kind of screen, including DisplayLink docks, where Windows' per-screen setting can fail.
#   4. Reads the setting back and says if Windows didn't keep it.
# A screen with no matching picture is left black, and the window says which picture is missing.
#
# The combined picture is saved in %LOCALAPPDATA%\MultiMonitorWallpapers. Your own pictures are not changed.
# Keep this script and the pictures together in one folder. The folder can live anywhere.
# Double-click "Set Wallpapers.bat" to run it. Run it again after you plug in, unplug or move a screen.

$ErrorActionPreference = 'Stop'
# Pictures are read from the same folder as this script, wherever it is.
$WallpaperDir = $PSScriptRoot
$Extensions   = '.jpg', '.jpeg', '.png', '.bmp'
$OutDir       = Join-Path $env:LOCALAPPDATA 'MultiMonitorWallpapers'

Add-Type -AssemblyName System.Drawing

if (-not ('MultiMonitorWallpaper.Native3' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace MultiMonitorWallpaper
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left, Top, Right, Bottom; }

    [ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"),
     InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IDesktopWallpaper
    {
        void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID,
                          [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);
        [return: MarshalAs(UnmanagedType.LPWStr)]
        string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
        [return: MarshalAs(UnmanagedType.LPWStr)]
        string GetMonitorDevicePathAt(uint monitorIndex);
        uint GetMonitorDevicePathCount();
        RECT GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
        void SetBackgroundColor(uint color);
        uint GetBackgroundColor();
        void SetPosition(int position);
        int GetPosition();
        // Remaining interface methods (SetSlideshow, GetSlideshow, ...) are intentionally
        // not declared; they are never called.
    }

    [ComImport, Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")]
    public class DesktopWallpaperClass { }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct MONITORINFOEX
    {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string szDevice;
    }

    // PowerShell cannot call COM interface methods on the runtime object directly,
    // so all calls go through these static wrappers.
    public static class Native3
    {
        private delegate bool MonitorEnumProc(IntPtr hMonitor, IntPtr hdc, ref RECT lprcMonitor, IntPtr dwData);
        [DllImport("user32.dll")]
        private static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr lprcClip, MonitorEnumProc lpfnEnum, IntPtr dwData);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFOEX lpmi);

        [DllImport("user32.dll")]
        private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr dpiContext);
        [DllImport("user32.dll")]
        private static extern bool SetProcessDpiAwarenessContext(IntPtr dpiContext);
        [DllImport("shcore.dll")]
        private static extern int SetProcessDpiAwareness(int value);
        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();
        [DllImport("shcore.dll")]
        private static extern int GetDpiForMonitor(IntPtr hmonitor, int dpiType, out uint dpiX, out uint dpiY);

        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);

        private static readonly IntPtr PER_MONITOR_AWARE_V2 = new IntPtr(-4);
        private static readonly IntPtr PER_MONITOR_AWARE    = new IntPtr(-3);

        // Ask Windows for real pixel sizes on every screen, even when screens use different scaling.
        // Returns how far that worked: "per-monitor", "system" or "none".
        public static string DpiAware()
        {
            try { if (SetThreadDpiAwarenessContext(PER_MONITOR_AWARE_V2) != IntPtr.Zero) return "per-monitor"; } catch { }
            try { if (SetThreadDpiAwarenessContext(PER_MONITOR_AWARE) != IntPtr.Zero) return "per-monitor"; } catch { }
            try { if (SetProcessDpiAwarenessContext(PER_MONITOR_AWARE_V2)) return "per-monitor"; } catch { }
            try { if (SetProcessDpiAwareness(2) == 0) return "per-monitor"; } catch { }
            try { if (SetProcessDPIAware()) return "system"; } catch { }
            return "none";
        }

        // Screens that are switched on right now:
        // "\\.\DISPLAYn<TAB>left<TAB>top<TAB>right<TAB>bottom<TAB>scaling percent (0 if unknown)".
        public static string DpiMode = "";
        public static string[] ActiveMonitors()
        {
            // Done here so it applies to the same thread that reads the screen sizes.
            DpiMode = DpiAware();
            List<string> list = new List<string>();
            MonitorEnumProc cb = delegate(IntPtr h, IntPtr hdc, ref RECT r, IntPtr d)
            {
                MONITORINFOEX mi = new MONITORINFOEX();
                mi.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
                if (GetMonitorInfo(h, ref mi))
                {
                    uint pct = 0;
                    try
                    {
                        uint dx, dy;
                        if (GetDpiForMonitor(h, 0, out dx, out dy) == 0) pct = (uint)Math.Round(dx * 100.0 / 96.0);
                    }
                    catch { }
                    list.Add(mi.szDevice + "\t" + mi.rcMonitor.Left + "\t" + mi.rcMonitor.Top + "\t" +
                             mi.rcMonitor.Right + "\t" + mi.rcMonitor.Bottom + "\t" + pct);
                }
                return true;
            };
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, cb, IntPtr.Zero);
            GC.KeepAlive(cb);
            return list.ToArray();
        }

        private static IDesktopWallpaper _dw;
        private static IDesktopWallpaper DW
        {
            get { if (_dw == null) _dw = (IDesktopWallpaper)new DesktopWallpaperClass(); return _dw; }
        }
        public static int GetPosition() { return DW.GetPosition(); }
        public static void SetPosition(int position) { DW.SetPosition(position); }
        // A null monitor sets the same picture on every screen, which is what Span needs.
        public static void SetAll(string file) { DW.SetWallpaper(null, file); }
        public static string GetAll() { return DW.GetWallpaper(null); }

        // Older route, used only if the one above fails. The caller sets the Span style in the registry first.
        public static bool SetClassic(string file)
        {
            const uint SPI_SETDESKWALLPAPER = 20, SPIF_UPDATEINIFILE = 1, SPIF_SENDCHANGE = 2;
            return SystemParametersInfo(SPI_SETDESKWALLPAPER, 0, file, SPIF_UPDATEINIFILE | SPIF_SENDCHANGE);
        }
    }
}
'@
}

$nat = [MultiMonitorWallpaper.Native3]

function Get-ErrorText($err) {
    $ex = $err.Exception
    while ($ex.InnerException) { $ex = $ex.InnerException }
    return ('{0} (error 0x{1:X8})' -f $ex.Message.Trim(), $ex.HResult)
}

# 1. Screens that are on right now, with true pixel sizes.
$screens = @()
foreach ($line in $nat::ActiveMonitors()) {
    $dev, $l, $t, $r, $b, $pct = $line -split "`t"
    $num = $(if ($dev -match 'DISPLAY(\d+)$') { [int]$Matches[1] } else { [int]::MaxValue })
    $screens += [pscustomobject]@{
        Device = $dev; Number = $num
        Left = [int]$l; Top = [int]$t; Width = [int]$r - [int]$l; Height = [int]$b - [int]$t
        Scale = [int]$pct
    }
}
if ($screens.Count -eq 0) {
    Write-Warning "Windows didn't report any screens. Nothing changed."
    return
}
# Windows' display order, then left to right.
$screens = @($screens | Sort-Object Number, Left, Top)

$plural = $(if ($screens.Count -eq 1) { 'screen' } else { 'screens' })
Write-Host "You have $($screens.Count) $plural."
if ($nat::DpiMode -ne 'per-monitor') {
    Write-Warning "This version of Windows didn't give true screen sizes, so pictures may be slightly off if your screens use different scaling."
}
Write-Host ""

# 2. Pick a picture for each screen.
$missing = @()
for ($n = 0; $n -lt $screens.Count; $n++) {
    $num = $n + 1
    $sc  = $screens[$n]
    $file = $null
    foreach ($ext in $Extensions) {
        $candidate = Join-Path $WallpaperDir "monitor$num$ext"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $file = $candidate; break }
    }
    $sc | Add-Member -NotePropertyName Index -NotePropertyValue $num
    $sc | Add-Member -NotePropertyName File  -NotePropertyValue $file
    $scaleText = $(if ($sc.Scale -gt 0) { ", $($sc.Scale)%" } else { '' })
    $label = "Screen $num ($($sc.Device), $($sc.Width)x$($sc.Height)$scaleText)"
    if ($file) {
        Write-Host "$label -> $(Split-Path -Leaf $file)"
    } else {
        Write-Warning "$label`: no picture named monitor$num.jpg in $WallpaperDir - this screen will be black."
        $missing += "monitor$num.jpg"
    }
}
if (-not ($screens | Where-Object { $_.File })) {
    Write-Warning "No pictures found in $WallpaperDir. Nothing changed."
    return
}

# 3. Build one picture covering every screen, each picture cropped to fill its own screen.
$minX = [int]($screens | Measure-Object -Property Left -Minimum).Minimum
$minY = [int]($screens | Measure-Object -Property Top  -Minimum).Minimum
$maxX = [int]($screens | ForEach-Object { $_.Left + $_.Width }  | Measure-Object -Maximum).Maximum
$maxY = [int]($screens | ForEach-Object { $_.Top  + $_.Height } | Measure-Object -Maximum).Maximum
$totalW = $maxX - $minX
$totalH = $maxY - $minY

$canvas = New-Object System.Drawing.Bitmap -ArgumentList $totalW, $totalH, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($canvas)
try {
    $g.Clear([System.Drawing.Color]::Black)
    $g.InterpolationMode  = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode      = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode    = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $attrs = New-Object System.Drawing.Imaging.ImageAttributes
    $attrs.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)   # no thin lines at the edges

    foreach ($sc in $screens | Where-Object { $_.File }) {
        $img = [System.Drawing.Image]::FromFile($sc.File)
        try {
            # Turn phone photos the right way up.
            if ($img.PropertyIdList -contains 0x0112) {
                switch ([int]$img.GetPropertyItem(0x0112).Value[0]) {
                    3 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipNone) }
                    6 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipNone) }
                    8 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipNone) }
                }
            }
            [int]$x = $sc.Left - $minX
            [int]$y = $sc.Top - $minY
            [int]$sw = $sc.Width
            [int]$sh = $sc.Height
            $scale = [Math]::Max($sw / $img.Width, $sh / $img.Height)
            [int]$w = [Math]::Ceiling($img.Width * $scale)
            [int]$h = [Math]::Ceiling($img.Height * $scale)
            [int]$dx = [Math]::Floor($x + ($sw - $w) / 2)
            [int]$dy = [Math]::Floor($y + ($sh - $h) / 2)
            $dest = New-Object System.Drawing.Rectangle -ArgumentList $dx, $dy, $w, $h
            $g.SetClip((New-Object System.Drawing.Rectangle -ArgumentList $x, $y, $sw, $sh))
            $g.DrawImage($img, $dest, 0, 0, $img.Width, $img.Height, [System.Drawing.GraphicsUnit]::Pixel, $attrs)
            $g.ResetClip()
        } finally {
            $img.Dispose()
        }
    }
} finally {
    $g.Dispose()
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
# A new file name each time, so Windows doesn't show an old cached copy.
$outFile = Join-Path $OutDir ("combined-{0}.jpg" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
try {
    $jpeg = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
    $params = New-Object System.Drawing.Imaging.EncoderParameters -ArgumentList 1
    $params.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter -ArgumentList ([System.Drawing.Imaging.Encoder]::Quality), ([long]95)
    $canvas.Save($outFile, $jpeg, $params)
} finally {
    $canvas.Dispose()
}

# 4. Set it with the fit "Span", so Windows lays it across all screens.
$DWPOS_SPAN = 5
$set = $false
try {
    $nat::SetPosition($DWPOS_SPAN)
    $nat::SetAll($outFile)
    $set = $true
} catch {
    Write-Warning "Windows' wallpaper setting refused it: $(Get-ErrorText $_). Trying the older way."
}
if (-not $set) {
    try {
        Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value '22'
        Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name TileWallpaper  -Value '0'
        $set = $nat::SetClassic($outFile)
        if (-not $set) { Write-Warning "The older way failed too (error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))." }
    } catch {
        Write-Warning "The older way failed too: $(Get-ErrorText $_)"
    }
}

# 5. Read it back.
Write-Host ""
if ($set) {
    Start-Sleep -Milliseconds 800
    $problems = @()
    try {
        if ($nat::GetPosition() -ne $DWPOS_SPAN) { $problems += "the fit isn't Span" }
        $got = $nat::GetAll()
        if ($got -and ($got -ne $outFile)) { $problems += "Windows shows a different picture ($got)" }
    } catch {
        $problems += "couldn't read the setting back: $(Get-ErrorText $_)"
    }
    if ($problems.Count -gt 0) {
        Write-Warning "Set, but $($problems -join '; '). Something on this PC may be managing the wallpaper."
    } else {
        Write-Host "Done. Each screen now shows its own picture."
    }
    # Keep only the newest combined picture.
    Get-ChildItem -LiteralPath $OutDir -Filter 'combined-*.jpg' |
        Where-Object { $_.FullName -ne $outFile } |
        Remove-Item -Force -ErrorAction SilentlyContinue
} else {
    Write-Warning "The wallpaper wasn't changed. The combined picture is at $outFile if you want to set it yourself with the fit 'Span'."
}

if ($missing.Count -gt 0) {
    Write-Host ""
    Write-Host "Add $($missing -join ', ') to this folder to give every screen its own picture."
}
Write-Host "If two screens show each other's pictures, swap those two file names."
