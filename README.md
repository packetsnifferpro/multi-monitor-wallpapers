# multi-monitor-wallpapers

A different wallpaper on each monitor in Windows 10/11, set by a PowerShell script. You don't need to
install anything or have admin rights.

## How it picks images

The script finds the screens that are switched on and numbers them 1, 2, 3 and so on, in
Windows' display order. Screen 1 gets `monitor1.jpg`, screen 2 gets `monitor2.jpg`, and so on.
It works with any number of screens.

- It uses the same list of screens as Windows' Display settings, including screens on USB / DisplayLink docks,
  and reads each screen's true size, even when screens use different scaling (like a laptop at 150% and
  monitors at 100%).
- It builds one picture the shape of your whole desktop, with each screen's picture cropped to fill exactly
  that screen, and sets it with the fit **Span**. This works on every kind of screen, including DisplayLink docks.
  The combined picture is kept in `%LOCALAPPDATA%\MultiMonitorWallpapers`. Your own pictures aren't changed.
- The window tells you how many screens you have and which picture went on each one, with Windows' name
  and size for each screen (like `\\.\DISPLAY1, 1920x1200, 150%`).
- If a screen has no picture, the window says which file to add (for example `monitor4.jpg`).
  That screen shows black until you add it.
- `.jpg`, `.jpeg`, `.png` and `.bmp` all work, so `monitor2.png` is fine too.
- If two screens get each other's pictures, swap the file names.
- Run it again after you plug in, unplug or move a screen, or set up the scheduled task below to do it for you.

## Use it

1. Download or clone this repository. If you downloaded a ZIP, **extract it first**.
2. Put one picture per screen in the folder, named `monitor1.jpg`, `monitor2.jpg`, `monitor3.jpg` and so on.
   The sample pictures are there to replace.
3. Double-click **`Set Wallpapers.bat`**.

The folder can be anywhere, as long as the files stay together. The images are read from
the folder they're in, so keep the folder in a permanent place.

If Windows shows "Windows protected your PC" the first time, click **More info → Run anyway**.

## Run it automatically (optional)

To re-apply the wallpapers at log on and whenever you plug in or unplug a monitor or close the lid,
run this once from the folder:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\register-task.ps1
```

This creates a scheduled task named **Set Wallpapers** for your own account, with normal privileges.
If you move the folder, run it again. To remove the task:

```powershell
Unregister-ScheduledTask -TaskName 'Set Wallpapers' -Confirm:$false
```

## Files

- `set-wallpapers.ps1`: the script
- `Set Wallpapers.bat`: double-click launcher. Execution policy is bypassed for that one run only.
- `register-task.ps1`: optional scheduled task setup
- `monitor1.jpg`, `monitor2.jpg`, `monitor3.jpg`: sample pictures for three screens
