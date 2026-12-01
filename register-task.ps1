# register-task.ps1
# Optional: creates a scheduled task "Set Wallpapers" that runs set-wallpapers.ps1 automatically
#   - at log on (10 s delay, so the desktop is ready)
#   - whenever a device is configured (Kernel-PnP event 400, 5 s delay), e.g. closing the
#     laptop lid or plugging in a monitor
# The task runs as the current user, only when logged on, with normal privileges, and is
# allowed to run on battery. An existing task with the same name is replaced.
#
# Run it once from the folder that holds set-wallpapers.ps1:
#   powershell.exe -ExecutionPolicy Bypass -File .\register-task.ps1
# If you move the folder later, run it again. To remove the task:
#   Unregister-ScheduledTask -TaskName 'Set Wallpapers' -Confirm:$false

$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'set-wallpapers.ps1'
if (-not (Test-Path -LiteralPath $script)) { throw "set-wallpapers.ps1 not found next to this script ($PSScriptRoot)." }
$user = "$env:USERDOMAIN\$env:USERNAME"

$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""

# Trigger 1: at log on of this user, 10 s delay
$logon = New-ScheduledTaskTrigger -AtLogOn -User $user
$logon.Delay = 'PT10S'

# Trigger 2: Kernel-PnP event 400, 5 s delay. Windows writes this event to the
# Kernel-PnP/Configuration log (not the System log).
$cls = Get-CimClass -Namespace 'Root/Microsoft/Windows/TaskScheduler' -ClassName 'MSFT_TaskEventTrigger'
$pnp = New-CimInstance -CimClass $cls -ClientOnly
$pnp.Enabled = $true
$pnp.Delay = 'PT5S'
$pnp.Subscription = @'
<QueryList><Query Id="0" Path="Microsoft-Windows-Kernel-PnP/Configuration"><Select Path="Microsoft-Windows-Kernel-PnP/Configuration">*[System[Provider[@Name='Microsoft-Windows-Kernel-PnP'] and EventID=400]]</Select></Query></QueryList>
'@

$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

Register-ScheduledTask -TaskName 'Set Wallpapers' -Action $action -Trigger @($logon, $pnp) `
    -Principal $principal -Settings $settings -Force | Out-Null
"Registered scheduled task 'Set Wallpapers' for $user -> $script"
