# ---------------------------------------------------------------------------------------
# Project: BusyLight Windows Client - microphone debug
# Author: Evaristo R. Rivieccio Vega - SysAdmin
# GitHub: https://github.com/evaristorivi
# ---------------------------------------------------------------------------------------
# Description:
# Shows what mic-in-use-windows.py sees: the Windows microphone privacy registry
# (CapabilityAccessManager) for the current user, both Store apps (new Teams,
# MSTeams_8wekyb3d8bbwe) and desktop apps (NonPackaged: browsers, classic Teams...).
# An app is "in use" when LastUsedTimeStart > LastUsedTimeStop, the same rule the client uses.
# It also shows the privacy switches, the HKLM copy, the scheduled task and the client log.
#
# Run it as the user who uses the BusyLight, from a normal PowerShell, during a call:
#    powershell -ExecutionPolicy Bypass -File .\debug-mic.ps1
#    powershell -ExecutionPolicy Bypass -File .\debug-mic.ps1 -Watch   # refresh every 2 s
# ---------------------------------------------------------------------------------------

param([switch]$Watch)

$rel = 'Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone'

function Get-MicApps($hive) {
    $base = "${hive}:\$rel"
    Get-ChildItem $base, "$base\NonPackaged" -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -ne 'NonPackaged' } |
        ForEach-Object {
            $p = Get-ItemProperty $_.PSPath
            $start = [int64]$p.LastUsedTimeStart
            $stop  = [int64]$p.LastUsedTimeStop
            [pscustomobject]@{
                EnUso   = $start -gt $stop
                Tipo    = if ($_.PSParentPath -like '*NonPackaged') { 'Escritorio' } else { 'Store' }
                Inicio  = if ($start) { [datetime]::FromFileTime($start) } else { $null }
                Fin     = if ($stop)  { [datetime]::FromFileTime($stop) }  else { $null }
                Permiso = $p.Value
                App     = $_.PSChildName -replace '#', '\'
            }
        } |
        Sort-Object Inicio -Descending
}

function Show-Header {
    $base = "HKCU:\$rel"
    "Usuario:                    $(whoami)"
    "Acceso al micro (usuario):  $((Get-ItemProperty $base -Name Value -ErrorAction SilentlyContinue).Value)"
    "Apps de escritorio:         $((Get-ItemProperty "$base\NonPackaged" -Name Value -ErrorAction SilentlyContinue).Value)"
    "Acceso al micro (equipo):   $((Get-ItemProperty "HKLM:\$rel" -Name Value -ErrorAction SilentlyContinue).Value)"
    if (-not (Test-Path $base)) { "!! No existe la clave HKCU del micro: el cliente no puede detectar nada" }
}

if ($Watch) {
    while ($true) {
        Clear-Host
        Show-Header
        ""
        "HKCU (lo que lee el cliente) - Ctrl+C para salir"
        Get-MicApps 'HKCU' | Select-Object -First 15 | Format-Table -AutoSize | Out-String
        Start-Sleep -Seconds 2
    }
}

Show-Header
""
"=== HKCU (lo que lee el cliente) ==="
Get-MicApps 'HKCU' | Format-Table -AutoSize

"=== HKLM (solo informativo, el cliente no lo lee) ==="
Get-MicApps 'HKLM' | Format-Table -AutoSize

"=== Tarea programada MicInUseTask ==="
$task = Get-ScheduledTask -TaskName 'MicInUseTask' -ErrorAction SilentlyContinue
if ($task) {
    $info = $task | Get-ScheduledTaskInfo
    "Estado: $($task.State)  Usuario: $($task.Principal.UserId)  RunLevel: $($task.Principal.RunLevel)"
    "Ultima ejecucion: $($info.LastRunTime)  Resultado: $($info.LastTaskResult)"
} else {
    "No existe"
}
""
"=== Proceso del cliente ==="
$procs = Get-CimInstance Win32_Process -Filter "Name like 'python%'" |
    Where-Object { $_.CommandLine -like '*mic-in-use-windows.py*' }
if ($procs) {
    $procs | ForEach-Object {
        $owner = Invoke-CimMethod -InputObject $_ -MethodName GetOwner
        "PID $($_.ProcessId)  $($_.Name)  usuario $($owner.Domain)\$($owner.User)"
    }
} else {
    "No se esta ejecutando"
}
""
"=== Ultimas lineas de C:\busylight\busylight.log ==="
$log = 'C:\busylight\busylight.log'
if (-not (Test-Path $log)) { $log = Join-Path $env:LOCALAPPDATA 'busylight\busylight.log' }
if (Test-Path $log) { Get-Content $log -Tail 15 } else { "No hay log" }
