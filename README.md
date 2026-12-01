# multi-monitor-wallpapers

A different wallpaper on each monitor in Windows 10/11, set by a PowerShell script through
the built-in `IDesktopWallpaper` COM interface. You don't need to install anything or have admin rights.

## How it picks images

| Active monitors | Images used |
|---|---|
| 3 | `monitor1.jpg` on the built-in laptop screen, `monitor2.jpg` and `monitor3.jpg` on the external screens |
| 2 (e.g. laptop lid closed) | `monitor2.jpg`, `monitor3.jpg` — the external screens keep the same images |
| 1 | `monitor1.jpg` |

- The built-in laptop screen is detected automatically. External screens follow Windows' monitor order.
- Missing images are skipped.
- Only the wallpaper image changes. Fit style, background colour, slideshow and other settings are left alone.

## Use it

1. Download or clone this repository. If you downloaded a ZIP, **extract it first**.
2. Replace `monitor1.jpg`, `monitor2.jpg` and `monitor3.jpg` with your own pictures, keeping the same names.
3. Double-click **`Set Wallpapers.bat`**.

The folder can be anywhere, as long as the files stay together. The images are read from
the folder they're in, so keep the folder in a permanent place.

If Windows shows "Windows protected your PC" the first time, click **More info → Run anyway**.

## Run it automatically (optional)

To re-apply the wallpapers at log on and whenever you close the lid or plug in a monitor,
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
- `monitor1.jpg`, `monitor2.jpg`, `monitor3.jpg`: the images
