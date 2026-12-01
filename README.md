# multi-monitor-wallpapers

A different wallpaper on each monitor in Windows 10/11, set by a PowerShell script through
the built-in `IDesktopWallpaper` COM interface. You don't need to install anything or have admin rights.

## How it picks images

The script finds the screens that are switched on and numbers them 1, 2, 3 and so on, in
Windows' display order. Screen 1 gets `monitor1.jpg`, screen 2 gets `monitor2.jpg`, and so on.
It works with any number of screens.

- It uses the same list of screens as Windows' Display settings, including screens on USB / DisplayLink docks.
  Old connections Windows remembers, like a monitor or dock that isn't plugged in, are ignored.
- Screens are set one at a time, then checked. If a screen lost its picture, it is set again.
- The window tells you how many screens you have and which picture went on each one, with Windows' name
  for each screen (like `\\.\DISPLAY1`).
- If a screen has no picture, the window says which file to add (for example `monitor4.jpg`).
  That screen keeps its current wallpaper.
- `.jpg`, `.jpeg`, `.png` and `.bmp` all work, so `monitor2.png` is fine too.
- Only the wallpaper image changes. The one exception: if the fit is set to **Span**, which stretches one
  picture across all screens, the script switches it to **Fill** so each screen gets its own picture.
- If two screens get each other's pictures, swap the file names.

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
