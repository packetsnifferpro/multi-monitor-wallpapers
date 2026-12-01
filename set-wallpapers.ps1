# set-wallpapers.ps1
# Puts a different wallpaper on each active screen using the Windows IDesktopWallpaper COM interface.
#
# How it works:
#   1. Finds the screens that are switched on. Leftover connections Windows remembers (an old
#      monitor, a dock that isn't plugged in) are ignored.
#   2. Numbers the active screens 1, 2, 3 ... in Windows' display order (\\.\DISPLAY1, DISPLAY2 ...),
#      the same order Windows uses for its display numbers.
#   3. Gives screen 1 monitor1.jpg, screen 2 monitor2.jpg, and so on, for any number of screens.
#      .jpg, .jpeg, .png and .bmp all work (monitor1.png is fine too).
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

if (-not ('MultiMonitorWallpaper.Native' -as [type])) {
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

    // PowerShell cannot call COM interface methods on the runtime object directly,
    // so all calls go through these static wrappers.
    public static class Native
    {
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum,
                                                      ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);
        private const uint EDD_GET_DEVICE_INTERFACE_NAME = 1;

        private static IDesktopWallpaper _dw;
        private static IDesktopWallpaper DW
        {
            get { if (_dw == null) _dw = (IDesktopWallpaper)new DesktopWallpaperClass(); return _dw; }
        }
        public static uint Count() { return DW.GetMonitorDevicePathCount(); }
        public static string PathAt(uint i) { return DW.GetMonitorDevicePathAt(i); }
        public static RECT Rect(string id) { return DW.GetMonitorRECT(id); }
        public static void Set(string id, string file) { DW.SetWallpaper(id, file); }
        public static int GetPosition() { return DW.GetPosition(); }
        public static void SetPosition(int position) { DW.SetPosition(position); }

        // Returns "\\.\DISPLAYn<TAB>monitor device path" for every monitor attached to a display
        // output. The device path matches the one IDesktopWallpaper reports.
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

$dw = [MultiMonitorWallpaper.Native]

# Windows' display number for each monitor device path (\\.\DISPLAY3 -> 3).
$displayNumber = @{}
try {
    foreach ($line in $dw::DisplayMap()) {
        $name, $devicePath = $line -split "`t", 2
        if ($name -match 'DISPLAY(\d+)$') { $displayNumber[$devicePath.ToUpper()] = [int]$Matches[1] }
    }
} catch {
    Write-Warning "Could not read Windows' display numbers; screens will be numbered left to right."
}

# Find the active screens. Inactive connections fail GetMonitorRECT or have zero size.
$count  = $dw::Count()
$active = @()
for ($i = 0; $i -lt $count; $i++) {
    $path = $dw::PathAt($i)
    try {
        $r = $dw::Rect($path)
        $w = $r.Right - $r.Left
        $h = $r.Bottom - $r.Top
        if ($w -gt 0 -and $h -gt 0) {
            $num = $displayNumber[$path.ToUpper()]
            $active += [pscustomobject]@{
                Path    = $path
                Display = $(if ($num) { $num } else { [int]::MaxValue })
                Left    = $r.Left
                Top     = $r.Top
                Size    = "${w}x${h}"
            }
        }
    } catch { }
}

if ($active.Count -eq 0) {
    Write-Warning "No active screens found. Nothing changed."
    return
}

# Windows' display order first; any screen without a display number goes after, left to right.
$active = @($active | Sort-Object Display, Left, Top)

$ignored = $count - $active.Count
$plural  = $(if ($active.Count -eq 1) { 'screen' } else { 'screens' })
Write-Host "You have $($active.Count) $plural."
if ($ignored -gt 0) { Write-Host "($ignored leftover display connection(s) Windows remembers were ignored.)" }
Write-Host ""

# With the fit set to Span, Windows stretches one picture across every screen, so only the last
# picture set would show. Switch to Fill so each screen keeps its own picture.
$DWPOS_FILL = 4; $DWPOS_SPAN = 5
if ($active.Count -gt 1) {
    try {
        if ($dw::GetPosition() -eq $DWPOS_SPAN) {
            $dw::SetPosition($DWPOS_FILL)
            Write-Host "Your wallpaper fit was set to Span, which stretches one picture across all screens."
            Write-Host "Changed it to Fill so each screen gets its own picture."
            Write-Host ""
        }
    } catch {
        Write-Warning "Could not check the wallpaper fit. If every screen shows the same picture, set 'Choose a fit' to Fill in Settings > Personalization > Background."
    }
}

$missing = @()
for ($n = 0; $n -lt $active.Count; $n++) {
    $screen = $n + 1
    $mon    = $active[$n]
    $label  = "Screen $screen ($($mon.Size)$(if ($mon.Display -ne [int]::MaxValue) { ", Windows display $($mon.Display)" }))"

    $file = $null
    foreach ($ext in $Extensions) {
        $candidate = Join-Path $WallpaperDir "monitor$screen$ext"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $file = $candidate; break }
    }
    if (-not $file) {
        Write-Warning "$label`: no picture named monitor$screen.jpg in $WallpaperDir - left as it is."
        $missing += "monitor$screen.jpg"
        continue
    }
    try {
        $dw::Set($mon.Path, $file)
        Write-Host "$label -> $(Split-Path -Leaf $file)"
    } catch {
        Write-Warning "$label`: could not set $(Split-Path -Leaf $file) - $($_.Exception.Message)"
    }
}

if ($missing.Count -gt 0) {
    Write-Host ""
    Write-Host "Add $($missing -join ', ') to this folder to give every screen its own picture."
}
