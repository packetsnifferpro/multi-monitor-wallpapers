# set-wallpapers.ps1
# Puts a different wallpaper on each active screen using the Windows IDesktopWallpaper COM interface.
#
# How it works:
#   1. Asks Windows which screens are switched on right now (the same list Display settings uses),
#      including screens on USB / DisplayLink docks.
#   2. Matches each screen to its wallpaper slot. Leftover connections Windows remembers (an old
#      monitor, a dock that isn't plugged in) are ignored.
#   3. Numbers the screens 1, 2, 3 ... in Windows' display order (\\.\DISPLAY1, DISPLAY2 ...) and gives
#      screen 1 monitor1.jpg, screen 2 monitor2.jpg, and so on, for any number of screens.
#      .jpg, .jpeg, .png and .bmp all work (monitor1.png is fine too).
#   4. Sets one screen at a time, then checks each screen kept its picture and retries once if not.
# A screen with no matching picture is left as it is, and the window says which picture is missing.
# Only the wallpaper image changes. The one exception: if the fit is set to Span, which stretches a
# single picture across all screens, it is changed to Fill so each screen can show its own picture.
#
# Keep this script and the pictures together in one folder. The folder can live anywhere.
# Double-click "Set Wallpapers.bat" to run it.

$ErrorActionPreference = 'Stop'
# Pictures are read from the same folder as this script, wherever it is.
$WallpaperDir = $PSScriptRoot
$Extensions   = '.jpg', '.jpeg', '.png', '.bmp'

if (-not ('MultiMonitorWallpaper.Native2' -as [type])) {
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
    public struct DISPLAY_DEVICE
    {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]  public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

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
    public static class Native2
    {
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum,
                                                      ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);
        private const uint EDD_GET_DEVICE_INTERFACE_NAME = 1;

        private delegate bool MonitorEnumProc(IntPtr hMonitor, IntPtr hdc, ref RECT lprcMonitor, IntPtr dwData);
        [DllImport("user32.dll")]
        private static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr lprcClip, MonitorEnumProc lpfnEnum, IntPtr dwData);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFOEX lpmi);
        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        private static IDesktopWallpaper _dw;
        private static IDesktopWallpaper DW
        {
            get { if (_dw == null) _dw = (IDesktopWallpaper)new DesktopWallpaperClass(); return _dw; }
        }
        public static uint Count() { return DW.GetMonitorDevicePathCount(); }
        public static string PathAt(uint i) { return DW.GetMonitorDevicePathAt(i); }
        public static RECT Rect(string id) { return DW.GetMonitorRECT(id); }
        public static void Set(string id, string file) { DW.SetWallpaper(id, file); }
        public static string Get(string id) { return DW.GetWallpaper(id); }
        public static int GetPosition() { return DW.GetPosition(); }
        public static void SetPosition(int position) { DW.SetPosition(position); }

        // Use real pixel sizes, so screen sizes match what IDesktopWallpaper reports
        // even when Windows scaling (125%, 150% ...) is on.
        public static void DpiAware() { try { SetProcessDPIAware(); } catch { } }

        // Screens that are switched on right now: "\\.\DISPLAYn<TAB>left<TAB>top<TAB>right<TAB>bottom".
        public static string[] ActiveMonitors()
        {
            List<string> list = new List<string>();
            MonitorEnumProc cb = delegate(IntPtr h, IntPtr hdc, ref RECT r, IntPtr d)
            {
                MONITORINFOEX mi = new MONITORINFOEX();
                mi.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
                if (GetMonitorInfo(h, ref mi))
                    list.Add(mi.szDevice + "\t" + mi.rcMonitor.Left + "\t" + mi.rcMonitor.Top + "\t" +
                             mi.rcMonitor.Right + "\t" + mi.rcMonitor.Bottom);
                return true;
            };
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, cb, IntPtr.Zero);
            GC.KeepAlive(cb);
            return list.ToArray();
        }

        // "\\.\DISPLAYn<TAB>monitor device path" for every monitor attached to a display output.
        public static string[] DisplayMap()
        {
            List<string> result = new List<string>();
            for (uint a = 0; ; a++)
            {
                DISPLAY_DEVICE adapter = new DISPLAY_DEVICE();
                adapter.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
                if (!EnumDisplayDevices(null, a, ref adapter, 0)) break;
                for (uint m = 0; ; m++)
                {
                    DISPLAY_DEVICE mon = new DISPLAY_DEVICE();
                    mon.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
                    if (!EnumDisplayDevices(adapter.DeviceName, m, ref mon, EDD_GET_DEVICE_INTERFACE_NAME)) break;
                    if (!String.IsNullOrEmpty(mon.DeviceID))
                        result.Add(adapter.DeviceName + "\t" + mon.DeviceID);
                }
            }
            return result.ToArray();
        }
    }
}
'@
}

$dw = [MultiMonitorWallpaper.Native2]
$dw::DpiAware()

# "\\?\DISPLAY#ACR0614#5&2a...&UID4352#{e6f07b5f-...}" -> "DISPLAY#ACR0614#5&2A...&UID4352"
function Get-ShortId([string]$p) {
    return ($p -replace '^\\\\\?\\', '' -replace '#\{[^}]+\}$', '').ToUpper()
}

# 1. Screens that are on right now, from Windows' own list.
$screens = @()
foreach ($line in $dw::ActiveMonitors()) {
    $dev, $l, $t, $r, $b = $line -split "`t"
    $num = $(if ($dev -match 'DISPLAY(\d+)$') { [int]$Matches[1] } else { [int]::MaxValue })
    $screens += [pscustomobject]@{
        Device = $dev; Number = $num
        Left = [int]$l; Top = [int]$t; Right = [int]$r; Bottom = [int]$b
        Size = "$([int]$r - [int]$l)x$([int]$b - [int]$t)"
        Paths = @(); Guessed = $false
    }
}
if ($screens.Count -eq 0) {
    Write-Warning "Windows didn't report any screens. Nothing changed."
    return
}
# Windows' display order, then left to right.
$screens = @($screens | Sort-Object Number, Left, Top)

# 2. Wallpaper slots Windows keeps (one per monitor it has ever seen).
$deviceOf = @{}
try {
    foreach ($line in $dw::DisplayMap()) {
        $dev, $iface = $line -split "`t", 2
        $deviceOf[(Get-ShortId $iface)] = $dev
    }
} catch { }

$slots = @()
$count = $dw::Count()
for ($i = 0; $i -lt $count; $i++) {
    $p = $dw::PathAt($i)
    $rect = $null
    try { $rect = $dw::Rect($p) } catch { }
    $slots += [pscustomobject]@{ Path = $p; Short = (Get-ShortId $p); Rect = $rect; Screen = $null }
}

# Match slots to screens: first by device name, then by position and size.
foreach ($s in $slots) {
    $dev = $deviceOf[$s.Short]
    if ($dev) {
        $match = $screens | Where-Object { $_.Device -eq $dev } | Select-Object -First 1
        if ($match) { $match.Paths += $s.Path; $s.Screen = $match }
    }
}
foreach ($s in $slots | Where-Object { -not $_.Screen -and $_.Rect }) {
    $r = $s.Rect
    if (($r.Right - $r.Left) -le 0) { continue }
    $match = $screens | Where-Object {
        $_.Paths.Count -eq 0 -and $_.Left -eq $r.Left -and $_.Top -eq $r.Top -and
        $_.Right -eq $r.Right -and $_.Bottom -eq $r.Bottom } | Select-Object -First 1
    if ($match) { $match.Paths += $s.Path; $s.Screen = $match }
}
# If exactly one screen is still unmatched, it must be one of the unmatched slots
# (this happens with some USB / DisplayLink docks). Give it all of them.
$unmatchedScreens = @($screens | Where-Object { $_.Paths.Count -eq 0 })
$unmatchedSlots   = @($slots | Where-Object { -not $_.Screen })
if ($unmatchedScreens.Count -eq 1 -and $unmatchedSlots.Count -gt 0) {
    $unmatchedScreens[0].Paths   = @($unmatchedSlots | ForEach-Object { $_.Path })
    $unmatchedScreens[0].Guessed = $true
}

$plural  = $(if ($screens.Count -eq 1) { 'screen' } else { 'screens' })
Write-Host "You have $($screens.Count) $plural."
Write-Host ""

# With the fit set to Span, Windows stretches one picture across every screen, so only the last
# picture set would show. Switch to Fill so each screen keeps its own picture.
$DWPOS_FILL = 4; $DWPOS_SPAN = 5
if ($screens.Count -gt 1) {
    try {
        if ($dw::GetPosition() -eq $DWPOS_SPAN) {
            $dw::SetPosition($DWPOS_FILL)
            Start-Sleep -Milliseconds 1000
            Write-Host "Your wallpaper fit was set to Span, which stretches one picture across all screens."
            Write-Host "Changed it to Fill so each screen gets its own picture."
            Write-Host ""
        }
    } catch {
        Write-Warning "Could not check the wallpaper fit. If every screen shows the same picture, set 'Choose a fit' to Fill in Settings > Personalization > Background."
    }
}

# 3. Set one screen at a time.
$missing = @()
$planned = @()
for ($n = 0; $n -lt $screens.Count; $n++) {
    $num   = $n + 1
    $sc    = $screens[$n]
    $label = "Screen $num ($($sc.Device), $($sc.Size))"

    $file = $null
    foreach ($ext in $Extensions) {
        $candidate = Join-Path $WallpaperDir "monitor$num$ext"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $file = $candidate; break }
    }
    if (-not $file) {
        Write-Warning "$label`: no picture named monitor$num.jpg in $WallpaperDir - left as it is."
        $missing += "monitor$num.jpg"
        continue
    }
    if ($sc.Paths.Count -eq 0) {
        Write-Warning "$label`: Windows didn't give this script a wallpaper slot for this screen - left as it is."
        continue
    }
    $ok = $false
    foreach ($p in $sc.Paths) {
        try { $dw::Set($p, $file); $ok = $true } catch { }
        Start-Sleep -Milliseconds 400
    }
    if ($ok) {
        $planned += [pscustomobject]@{ Label = $label; Screen = $sc; File = $file }
        Write-Host "$label -> $(Split-Path -Leaf $file)$(if ($sc.Guessed) { '  (matched by elimination)' })"
    } else {
        Write-Warning "$label`: Windows refused to set $(Split-Path -Leaf $file)."
    }
}

# 4. Check each screen kept its picture; set it again once if another screen's picture replaced it.
Start-Sleep -Milliseconds 800
$wrong = @()
foreach ($item in $planned) {
    $got = $null
    try { $got = $dw::Get($item.Screen.Paths[0]) } catch { }
    if ($got -and ($got -ne $item.File)) {
        foreach ($p in $item.Screen.Paths) { try { $dw::Set($p, $item.File) } catch { }; Start-Sleep -Milliseconds 400 }
        Start-Sleep -Milliseconds 800
        try { $got = $dw::Get($item.Screen.Paths[0]) } catch { }
        if ($got -ne $item.File) { $wrong += $item.Label }
    }
}
if ($wrong.Count -gt 0) {
    Write-Host ""
    Write-Warning "Windows didn't keep the picture on: $($wrong -join '; '). Something on this PC may be resetting the wallpaper."
}

if ($missing.Count -gt 0) {
    Write-Host ""
    Write-Host "Add $($missing -join ', ') to this folder to give every screen its own picture."
}

# Details for troubleshooting.
$leftover = @($slots | Where-Object { -not $_.Screen } | Where-Object { $sp = $_.Path; -not ($screens | Where-Object { $_.Paths -contains $sp }) })
if ($leftover.Count -gt 0) {
    Write-Host ""
    Write-Host "($($leftover.Count) leftover display connection(s) Windows remembers were ignored.)"
}
