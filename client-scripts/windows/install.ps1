# ---------------------------------------------------------------------------------------
# Project: BusyLight Installation Script
# Author: Evaristo R. Rivieccio Vega - SysAdmin
# GitHub: https://github.com/evaristorivi
# LinkedIn: https://www.linkedin.com/in/evaristorivieccio/
# Web: https://www.evaristorivieccio.es/
# ---------------------------------------------------------------------------------------
# Description:
# This PowerShell script is designed to automate the installation and configuration of the 
# BusyLight Windows client. It performs the following tasks:
# 
# 1. **Checks for Python and Pip**: Ensures that Python and Pip are installed and available 
#    in the system PATH.
# 2. **Installs Dependencies**: Reads the `requirements.txt` file to install the necessary 
#    Python packages required by the BusyLight client script.
# 3. **Configures Scheduled Task**: Sets up a Windows Scheduled Task to run the 
#    `mic-in-use-windows.py` script automatically at user logon. This ensures that the 
#    BusyLight client script starts running when the user logs in, monitoring microphone 
#    usage and sending appropriate signals to the BusyLight API.
# 
# The script will:
# - Verify if Python and Pip are installed.
# - Install the Python dependencies if `requirements.txt` is present.
# - Check for an existing scheduled task with the same name and remove it if necessary.
# - Create a new scheduled task to run the BusyLight client script (pythonw.exe, standard
#   user privileges) at logon.
# - The script files are copied (not moved) to C:\busylight, so the repository is left intact.
#
# Usage:
# 1. Ensure that `mic-in-use-windows.py` and `requirements.txt` are in the same folder. 

# 2. Run this PowerShell script, signed in as the user who will use the BusyLight, to install
#    and configure the client. A fresh install does not need administrator rights; run it as
#    Administrator only to replace a task created by an older version (-RunLevel Highest) or
#    if Python is installed for all users.
#
# Example:
#    powershell -ExecutionPolicy Bypass -File .\install.ps1
#
# ---------------------------------------------------------------------------------------

# Paths for installation and files
$installPath = "C:\busylight"
$pythonScriptPath = "$installPath\mic-in-use-windows.py"
$requirementsPath = "$installPath\requirements.txt"
$taskName = "MicInUseTask"
$taskDescription = "Task to run the mic-in-use-windows.py script at logon."

# Create installation folder if it does not exist
if (-not (Test-Path -Path $installPath)) {
    Write-Output "Creating installation directory at $installPath..."
    New-Item -ItemType Directory -Path $installPath
}

# Get the location of the script (current directory)
$scriptDirectory = Split-Path -Parent $MyInvocation.MyCommand.Definition

# Check if the files exist and copy them (copy, not move, so the repository stays intact)
if (Test-Path "$scriptDirectory\mic-in-use-windows.py") {
    Write-Output "Copying mic-in-use-windows.py to $installPath..."
    Copy-Item -Path "$scriptDirectory\mic-in-use-windows.py" -Destination $pythonScriptPath -Force
} else {
    Write-Error "mic-in-use-windows.py not found in the script directory."
    exit 1
}

if (Test-Path "$scriptDirectory\requirements.txt") {
    Write-Output "Copying requirements.txt to $installPath..."
    Copy-Item -Path "$scriptDirectory\requirements.txt" -Destination $requirementsPath -Force
} else {
    Write-Error "requirements.txt not found in the script directory."
    exit 1
}

# Check if Python is installed
$pythonPath = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $pythonPath) {
    Write-Error "Python is not installed or not in the PATH."
    exit 1
}

# Resolve the real interpreter (not a PATH lookup at logon) and use pythonw.exe next to it,
# so the scheduled task runs a fixed path and shows no console window
$pythonOutput = & $pythonPath -c "import sys; print(sys.executable)" 2>$null
$pythonExitCode = $LASTEXITCODE
$pythonExe = @($pythonOutput)[0]
if ($pythonExitCode -ne 0 -or -not $pythonExe -or -not (Test-Path $pythonExe.Trim())) {
    Write-Error "Could not resolve the Python interpreter from $pythonPath (is it the Microsoft Store stub?)."
    exit 1
}
$pythonExe = $pythonExe.Trim()
$pythonwExe = Join-Path (Split-Path -Parent $pythonExe) "pythonw.exe"
if (-not (Test-Path $pythonwExe)) {
    Write-Warning "pythonw.exe not found next to $pythonExe; the task will use python.exe (console window visible)."
    $pythonwExe = $pythonExe
}
Write-Output "Scheduled task will run: $pythonwExe"

# Check if pip is installed
$pipPath = (Get-Command pip -ErrorAction SilentlyContinue).Source
if (-not $pipPath) {
    Write-Error "Pip is not installed or not in the PATH."
    exit 1
}

# Install dependencies from requirements.txt
if (Test-Path $requirementsPath) {
    Write-Output "Installing dependencies from $requirementsPath..."
    & $pipPath install -r $requirementsPath
} else {
    Write-Error "requirements.txt not found at the specified location."
    exit 1
}

# Check if the scheduled task already exists and unregister it if so
if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
    Write-Output "Task $taskName already exists. Unregistering..."
    try {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction Stop
    } catch {
        Write-Error "Could not remove the existing task $taskName ($($_.Exception.Message)). A task created with administrator rights can only be replaced from PowerShell run as Administrator."
        exit 1
    }
}

# Stop any client instance still running (e.g. started by a previous install), so the new
# version does not run alongside the old one
Get-CimInstance Win32_Process -Filter "Name like 'python%'" |
    Where-Object { $_.CommandLine -like "*mic-in-use-windows.py*" } |
    ForEach-Object {
        Write-Output "Stopping running BusyLight client (PID $($_.ProcessId))..."
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }

# Define the configuration for the scheduled task
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -RunOnlyIfNetworkAvailable `
    -Hidden:$false `
    -WakeToRun:$false `
    -ExecutionTimeLimit (New-TimeSpan -Seconds 0) `
    -Priority 7 `
    -MultipleInstances IgnoreNew `
    -DontStopOnIdleEnd `
    -RestartOnIdle `
    -IdleWaitTimeout (New-TimeSpan -Minutes 10)

# Define the action for the scheduled task
$action = New-ScheduledTaskAction `
    -Execute $pythonwExe `
    -Argument "`"$pythonScriptPath`"" `
    -WorkingDirectory $installPath

# User the task runs for (DOMAIN\user, e.g. AzureAD\YourUser or PCNAME\YourUser)
$taskUser = "$($env:USERDOMAIN)\$($env:USERNAME)"

# Define the trigger for the scheduled task
# Logon of this user only: a trigger for any user's logon (no -User) can only be
# created by an administrator
$trigger = New-ScheduledTaskTrigger `
    -AtLogon `
    -User $taskUser

# Define the principal for the scheduled task
# Limited: the client only reads the user's own registry (HKCU) and calls the API,
# so it does not need an elevated (administrator) token
$principal = New-ScheduledTaskPrincipal `
    -UserId $taskUser `
    -LogonType Interactive `
    -RunLevel Limited

# Register the scheduled task
if (Test-Path $pythonScriptPath) {
    Write-Output "Registering the scheduled task..."
    try {
        Register-ScheduledTask `
            -TaskName $taskName `
            -Action $action `
            -Trigger $trigger `
            -Settings $settings `
            -Principal $principal `
            -Description $taskDescription `
            -ErrorAction Stop | Out-Null
    } catch {
        Write-Error "Could not register the scheduled task $taskName ($($_.Exception.Message))."
        exit 1
    }

    # Start the newly created task immediately
    Write-Output "Starting the scheduled task..."
    Start-ScheduledTask -TaskName $taskName
} else {
    Write-Error "The Python script was not found at the specified location."
    exit 1
}

Write-Output "Installation and configuration completed successfully."
