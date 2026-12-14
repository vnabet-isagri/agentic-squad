<#
.SYNOPSIS
  Keep a WSL2 distro awake, so the squad's Orca service keeps running.

.DESCRIPTION
  WSL stops a distro that has no open session after about a minute, and the Orca service stops
  with it. This registers a Windows scheduled task, for the current user, that opens a session
  (`sleep infinity`) when you log on, and starts it now. No administrator rights are needed.
  Run it again to change the distro: it replaces the task. Use -Remove to undo it.

.PARAMETER Distro
  The WSL distro hosting the squad (default: agentic-squad).

.PARAMETER Remove
  Stop and remove the task for that distro.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File install\wsl-keepalive.ps1 -Distro agentic-squad
  powershell -NoProfile -ExecutionPolicy Bypass -File install\wsl-keepalive.ps1 -Distro agentic-squad -Remove
#>
[CmdletBinding()]
param(
  [string]$Distro = 'agentic-squad',
  [switch]$Remove
)
$ErrorActionPreference = 'Stop'

# The name ends up in a command line: keep it to what WSL distro names are made of.
if ($Distro -notmatch '^[A-Za-z0-9._-]+$') { throw "Unexpected distro name: '$Distro'" }
$task = "agentic-squad keep-alive ($Distro)"

if ($Remove) {
  if (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) {
    Stop-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $task -Confirm:$false
    Write-Host "Removed the task '$task'."
  } else {
    Write-Host "There is no task '$task'."
  }
  return
}

# wsl.exe prints UTF-16: drop the NUL bytes before comparing.
$installed = @(wsl.exe -l -q) | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ }
if ($installed -notcontains $Distro) {
  throw "No WSL distro named '$Distro'. Installed: $($installed -join ', ')"
}

$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
  -Argument "-NoProfile -WindowStyle Hidden -Command `"wsl.exe -d $Distro -u root -- sleep infinity`""
$trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
  -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) `
  -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $task -Action $action -Trigger $trigger -Settings $settings -Force `
  -Description "Keeps the WSL distro '$Distro' awake for the agentic-squad." | Out-Null
Start-ScheduledTask -TaskName $task

Write-Host "Registered the task '$task': it runs at each logon, and is started now."
Write-Host "Undo it with: install\wsl-keepalive.ps1 -Distro $Distro -Remove"
