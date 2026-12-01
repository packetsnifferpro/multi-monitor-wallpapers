# set-wallpapers.ps1
# Sets a different wallpaper on each active monitor using the Windows IDesktopWallpaper COM interface.
#   3 active monitors -> monitor1.jpg on the built-in laptop screen, then monitor2.jpg and
#                        monitor3.jpg on the external screens (in Windows' monitor order)
#   2 active monitors -> monitor2.jpg, monitor3.jpg (laptop lid closed; externals keep their images)
#   1 active monitor  -> monitor1.jpg
# Missing image files are skipped. Only the per-monitor wallpaper image is changed;
# fit/position, background colour, slideshow and all other settings are left alone.
#
# Keep this script and the three images together in one folder. The folder can live
# anywhere (Desktop, Downloads, USB stick...). Double-click "Set Wallpapers.bat" to run it.

$ErrorActionPreference = 'Stop'
# Images are read from the same folder as this script, wherever it is.
$WallpaperDir = $PSScriptRoot

if (-not ('WallpaperInterop.DesktopWallpaperFactory' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

namespace WallpaperInterop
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
        // Remaining interface methods (SetBackgroundColor, GetBackgroundColor, SetPosition,
        // GetPosition, SetSlideshow, ...) are intentionally not declared; they are never called.
    }

    [ComImport, Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")]
    public class DesktopWallpaperClass { }

    // PowerShell cannot call COM interface methods on the runtime object directly,
    // so all calls go through these static wrappers.
    public static class DesktopWallpaperFactory
    {
        private static IDesktopWallpaper _dw;
        private static IDesktopWallpaper DW
        {
            get { if (_dw == null) _dw = (IDesktopWallpaper)new DesktopWallpaperClass(); return _dw; }
        }
        public static uint Count() { return DW.GetMonitorDevicePathCount(); }
        public static string PathAt(uint i) { return DW.GetMonitorDevicePathAt(i); }
        public static RECT Rect(string id) { return DW.GetMonitorRECT(id); }
        public static void Set(string id, string file) { DW.SetWallpaper(id, file); }
    }
}
'@
}

$dw = [WallpaperInterop.DesktopWallpaperFactory]

# Enumerate monitor paths; inactive ones (e.g. closed laptop lid) fail GetMonitorRECT or have zero size.
$count = $dw::Count()
$active = @()
for ($i = 0; $i -lt $count; $i++) {
    $path = $dw::PathAt($i)
    try {
        $r = $dw::Rect($path)
        if (($r.Right - $r.Left) -gt 0 -and ($r.Bottom - $r.Top) -gt 0) {
            $active += [pscustomobject]@{ Index = $i; Path = $path; Rect = "$($r.Left),$($r.Top) $($r.Right - $r.Left)x$($r.Bottom - $r.Top)" }
            continue
        }
    } catch { }
    Write-Host "Monitor path $i is not active - ignored."
}

Write-Host "Found $count monitor path(s), $($active.Count) active."

# Put the built-in (laptop) screen first so it gets monitor1.jpg and the external screens
# get the same images whether the lid is open or closed. Windows reports a built-in panel
# with VideoOutputTechnology 0x80000000. If this lookup fails, Windows' order is kept.
$internalIds = @()
try {
    $internalIds = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorConnectionParams -ErrorAction Stop |
        Where-Object { [uint32]$_.VideoOutputTechnology -eq [uint32]2147483648 } |
        ForEach-Object { ($_.InstanceName -replace '_\d+$', '').ToUpper() }
} catch {
    Write-Warning "Could not detect the built-in screen; using Windows' monitor order."
}
foreach ($m in $active) {
    # \\?\DISPLAY#AUO259B#5&...&UID256#{guid}  ->  DISPLAY\AUO259B\5&...&UID256
    $id = ($m.Path -replace '^\\\\\?\\', '' -replace '#\{[^}]+\}$', '' -replace '#', '\').ToUpper()
    $m | Add-Member -NotePropertyName Internal -NotePropertyValue ($internalIds -contains $id)
}
$active = @($active | Where-Object Internal) + @($active | Where-Object { -not $_.Internal })

switch ($active.Count) {
    3       { $images = 'monitor1.jpg', 'monitor2.jpg', 'monitor3.jpg' }
    2       { $images = 'monitor2.jpg', 'monitor3.jpg' }
    1       { $images = @('monitor1.jpg') }
    default { Write-Warning "Unsupported number of active monitors ($($active.Count)). Nothing changed."; return }
}

for ($n = 0; $n -lt $active.Count; $n++) {
    $mon  = $active[$n]
    $file = Join-Path $WallpaperDir $images[$n]
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        Write-Warning "Monitor $($n + 1) (path $($mon.Index), $($mon.Rect)$(if ($mon.Internal) { ', built-in' })): $file not found - skipped."
        continue
    }
    try {
        $dw::Set($mon.Path, $file)
        Write-Host "Monitor $($n + 1) (path $($mon.Index), $($mon.Rect)$(if ($mon.Internal) { ', built-in' })): set to $file"
    } catch {
        Write-Warning "Monitor $($n + 1) (path $($mon.Index)): failed to set $file - $($_.Exception.Message)"
    }
}
