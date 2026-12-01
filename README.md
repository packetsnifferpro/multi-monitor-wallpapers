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
If the window says "The publisher could not be verified. Are you sure you want to run this software?",
type **R** to run it. To stop that question coming back, unblock the files once in PowerShell from the folder:

```powershell
Get-ChildItem | Unblock-File
```

If the screens don't change right away, sign out of Windows and back in. The pictures then stay put,
including when you undock and dock again.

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

## Troubleshooting: what went wrong and how it was fixed

I tested this on my work laptop with two Acer monitors on a Lenovo USB-C DisplayLink dock. It took several
rounds to get right. Here's what went wrong each time and what fixed it.

1. **Screens that were on were reported as "not active".** The first script expected a fixed set of monitors.
   Windows also remembers old display connections (an old monitor, a dock that isn't plugged in), and the
   script mixed those up with real screens. **Fix:** detect the screens that are on right now and ignore the
   leftovers.
2. **The same picture showed on every screen.** Setting the screens one after another made each picture
   overwrite the last one, and with the fit set to Span Windows stretched one picture across everything.
   **Fix (first try):** set each screen in turn and check it kept its picture. This helped on normal screens
   but not on the dock (see 4).
3. **Only 2 of 3 screens were found.** On the DisplayLink dock, one Acer was treated as a leftover connection.
   **Fix:** take the list of screens from Windows itself, the same list Display settings shows.
4. **Wrong screen sizes, and per-screen pictures didn't stick on the dock.** My laptop runs at 150% scaling
   and the monitors at 100%, so the 1920x1080 monitors were reported as 2880x1620. Windows also ignored
   per-screen pictures on the DisplayLink screens. **Fix:** read each screen's true size, build one picture
   the shape of the whole desktop with each picture in its own spot, and set it with Span. This is how the
   script works now.
5. **The old version kept running.** After downloading a new version, the old copy was still the one running.
   The folder couldn't be deleted while the script's window or a File Explorer window had it open.
   **Fix:** close those windows, delete the old folder, download the ZIP fresh and extract it again.
6. **The screens didn't update straight away.** **Fix:** sign out of Windows and back in. After that all three
   pictures showed separately, and they stayed when I disconnected and reconnected the dock.

## Files

- `set-wallpapers.ps1`: the script
- `Set Wallpapers.bat`: double-click launcher. Execution policy is bypassed for that one run only.
- `register-task.ps1`: optional scheduled task setup
- `monitor1.jpg`, `monitor2.jpg`, `monitor3.jpg`: sample pictures for three screens
