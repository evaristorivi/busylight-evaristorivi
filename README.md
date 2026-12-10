![BusyLight](images/BusyLight2.jpg)

# BusyLight - for Remote Work - DIY Waveshare Raspberry Pi RGB LED 

## Description
<img src="images/2.jpg" alt="BusyLight" width="500"/>
<img src="images/3.jpg" alt="BusyLight" width="500"/>
<img src="images/green.jpg" alt="BusyLight" width="500"/>
<img src="images/redall.jpg" alt="BusyLight" width="500"/>
<img src="images/red_green.jpg" alt="BusyLight" width="500"/>


**BusyLight** is a solution designed for remote work or office environments, allowing others to know if you're in a meeting or available. It works by monitoring microphone activity with a script, which then sends a signal to an API that controls an RGB LED light, indicating your status.

This system can be used for a single office or in shared mode, where the light can be split to show the availability of two different workspaces. Whether you're at home or in the office, BusyLight helps communicate your availability clearly, without interruptions.

"If you're looking for how to detect microphone usage on Windows or on Mac, you'll find it here too."


**Hardware Shopping list and blog in Spanish**  
[https://www.evaristorivieccio.es/2024/09/busylight-un-semaforo-para-teletrabajar-diy.html](https://www.evaristorivieccio.es/2024/09/busylight-un-semaforo-para-teletrabajar-diy.html)


## Project Components

- **API Server**: A backend service that receives signals and controls the light.
- **Windows Client**: A Python script for Windows to monitor microphone status and communicate with the API server.
- **macOS Client (modern)**: A Python script for modern macOS systems to check microphone status and send signals.
- **macOS Client (legacy)**: A Python script using system commands for older macOS versions. If the modern version doesn't work for you, use this one.
- **Shutdown Script**: A cross-platform script to turn off the light through the API.

## API Server

**Description:**
The API has been installed on a Raspberry Pi Zero 2W with a Waveshare RGB LED HAT. This API controls the Waveshare RGB LED HAT, designed to function as a BusyLight indicator. It supports multiple lighting modes, including the ability to set different colors (green, red, orange) and adjust the intensity. The API can operate in full mode or shared mode (left and right sides). It also includes scheduling functionality to enforce operating hours and can respond to system status requests such as CPU temperature.

**Key Features:**
- Control the color and intensity of the LED strip.
- Split the control between the left and right halves of the strip (in shared mode).
- Schedule operation hours with automatic shutdown outside of operating times.
- Monitor CPU temperature.

**Usage:**
- Send POST requests to `/API/signal` to control the LED colors and intensity.
- Send POST requests to `/API/off` to turn off all or part of the LED strip.
- Use GET requests to `/API/temperature` to retrieve the current CPU temperature.

**API Documentation:**
- API docs: http://API.IP...:5000/docs
- API Redoc: http://API.IP...:5000/redoc


### API Server Configuration
```
# Configuration API
DEFAULT_INTENSITY = 20  # Default intensity percentage (0-100)
CONTROL_INTENSITY = True  # Set to False to ignore intensity settings from the API
VERSION = '1.2.0'

# Schedule configuration
USE_SCHEDULE = True  # Set to True to enforce the schedule
START_TIME = time(8, 0)  # Start time in the format (hour, minute)
END_TIME = time(17, 0)   # End time in the format (hour, minute)
WEEKDAYS = [0, 1, 2, 3, 4]  # Days of the week to apply the schedule (0 = Monday, 4 = Friday)

# Orientation configuration
INVERT_POSITION = False  # Set to True if the device is mounted upside-down
```
### API Server Installation
1. **Clone the Repository**

   ```
   #Download the repository or clone it
   git clone https://github.com/evaristorivi/busylight-evaristorivi
   cd busylight-evaristorivi/api-BusyLight/
2. **Run Installation Script**
   ```
   chmod +x install.sh
   sudo ./install.sh
This will install in the current directory the virtual python environment with its dependencies and set up a systemd service.

Note: It is recommended to use a static IP address for the API server, either configured manually or through DHCP, as this IP address will be used in the client scripts.

### Scripts Clients Configuration
Configs in mic-in-use-windows.py
```
# Define the base URL for your API
base_url = "http://192.168.1.129:5000/API/signal"  # CHANGES ACCORDING TO THE ADDRESS OF YOUR API SERVER

# Configuration
USE_SHARED_MODE = True  # Set to False for full mode, True for shared mode
SHARED_SIDE = "right"  # Options: "left" or "right", only used if USE_SHARED_MODE is True
```

### Scripts Clients Installation
#### Windows
##### Requirements
- **Python 3.x**: Ensure Python 3.x is installed on your system. - https://www.python.org/downloads/
   - If you installed it from the Store, it is likely that the Path variable is not configured. Configure it. https://realpython.com/add-python-to-path/ 
- **Pip**: Python package manager for installing dependencies.


1. **Clone the Repository**

   ```
   #Download the repository or clone it
   git clone https://github.com/evaristorivi/busylight-evaristorivi #If you don't have git, download the zip.
   cd busylight-evaristorivi\client-scripts\windows\
   ```
2. **Run Installation Script** from a normal PowerShell, **signed in as the user who will use the BusyLight** (no administrator needed).
   ```
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```
This script copies the client to `C:\busylight` (the repository files are left in place), installs the dependencies and sets up a scheduled task that runs the client with `pythonw.exe` (no console window) at logon, with standard user privileges.

##### When administrator rights are needed
A fresh install does not need them. Run PowerShell as Administrator only if:
- **You are upgrading from an older install.** Older versions created the scheduled task with administrator rights (`-RunLevel Highest`), and only an administrator can remove it. The script stops with an explicit error if it cannot replace the task.
- **Python is installed for all users** (under `C:\Program Files`), so `pip install` needs administrator rights.

#### Fix Error
The scheduled task is created for the user running the script (`$env:USERDOMAIN\$env:USERNAME`). If you are a normal user and you elevate PowerShell with a different admin account, the task is created for that admin account and will not detect your microphone. You should know which is your user with whoami in powershell and then edit this line in install.ps1:

example:

Original
```
$taskUser = "$($env:USERDOMAIN)\$($env:USERNAME)"
```
whoami output:
- AzureAD\Youruser

Change to
```
$taskUser = "AzureAD\Youruser"
```

#### Logs
The client runs without a console window (`pythonw.exe`), so everything it does is written with timestamps to `C:\busylight\busylight.log`: startup, every microphone change (and which app caused it), each API call with its response, and errors (API unreachable, outside operating hours, crashes). The file rotates at 1 MB, keeping 3 old copies (`busylight.log.1`, ...).

To follow it live:
```
Get-Content C:\busylight\busylight.log -Tail 20 -Wait
```

Example:
```
2026-12-10 16:20:01 INFO    BusyLight client started (PID 1234, user Youruser, pythonw.exe) - API http://192.168.1.129:5000/API/signal, shared mode, right half
2026-12-10 16:20:01 INFO    Microphone checks: registry + audio sessions (fallback)
2026-12-10 16:20:01 INFO    Microphone not in use
2026-12-10 16:20:01 INFO    API green -> HTTP 200 {'status': 'success', 'message': 'LEDs right set to green with 20% intensity'}
2026-12-10 16:21:15 INFO    Microphone in use by: MSTeams_8wekyb3d8bbwe
2026-12-10 16:21:15 INFO    API red -> HTTP 200 {'status': 'success', 'message': 'LEDs right set to red with 20% intensity'}
```

### Identifying Applications That Trigger BusyLight (Updated Method)

BusyLight uses two sources to know whether any application is using the microphone.

**1. Windows Privacy API (CapabilityAccessManager), the main one.** Windows records in the registry which apps use the microphone and when. It covers both kinds of apps Windows records there: Store apps (such as the new Teams, `MSTeams_8wekyb3d8bbwe`) and desktop apps (browsers running Teams Web, classic Teams, etc.), which Windows groups under the `NonPackaged` key.

**2. Audio engine capture sessions (Pycaw), the fallback.** On some computers Windows tracks the microphone use (the taskbar icon appears and the app is listed in *Recent activity*) but stops updating those registry keys. When the registry shows no app, the client asks the audio engine which processes have a microphone open (an active capture session on any active input device). The log shows which source detected it: `Microphone in use by: chrome.exe (audio session)` comes from this fallback. It needs `pycaw` (in `requirements.txt`); without it the client works with the registry alone and says so in the log at startup.

Earlier versions used Pycaw on the **playback** (speaker) sessions, which missed Teams; the fallback looks at the **capture** (microphone) sessions instead.

If a program keeps the microphone open all the time (noise suppression or voice changer services, voice assistants...) and the light stays red, add its process name, as shown in the log, to `IGNORED_CAPTURE_PROCESSES` in `mic-in-use-windows.py`:
```python
IGNORED_CAPTURE_PROCESSES = {"Voicemod.exe"}
```
This only affects the fallback check; an app the registry reports as in use still turns the light red.

#### Debugging microphone detection
If the light does not turn red, first find out whether Windows is recording the microphone use or whether the client is not picking it up. Do this while the microphone is in use (a call, or a microphone test web page in the browser), signed in as the user who uses the BusyLight, from a normal PowerShell (not "Run as administrator").

1. **Taskbar icon.** When an app uses the microphone, Windows shows a microphone icon next to the clock; hovering over it tells you which app. No icon means Windows is not recording the use, so the client has nothing to read.

2. **Quick check (paste as is).** Lists every app Windows records for the current user; `True` means it is using the microphone right now:
   ```powershell
   $k='HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone'; Get-ChildItem $k, "$k\NonPackaged" | Where-Object PSChildName -ne 'NonPackaged' | ForEach-Object { $p = Get-ItemProperty $_.PSPath; '{0}  {1}' -f ($p.LastUsedTimeStart -gt $p.LastUsedTimeStop), $_.PSChildName }
   ```

3. **Full diagnostic.** `client-scripts/windows/debug-mic.ps1` shows the same data as a table (with start/stop times), the microphone privacy switches, the `HKLM` copy, the scheduled task and its user, the running client process and its user, and the last lines of the log:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\debug-mic.ps1
   powershell -ExecutionPolicy Bypass -File .\debug-mic.ps1 -Watch   # refreshes every 2 s
   ```

4. **Audio engine check.** `client-scripts/windows/debug-capture-sessions.py` does not use the registry: it asks the Windows audio engine which processes have a microphone open, on every active input device. `ACTIVE` means that process is capturing right now:
   ```powershell
   pip install pycaw
   python debug-capture-sessions.py
   python debug-capture-sessions.py --watch   # refreshes every 2 s
   ```
   Example while Chrome uses the microphone:
   ```
   Micro: Microphone Array (Intel Smart Sound Technology for Digital Microphones)
      Inactive PID 0      System
      ACTIVE   PID 73976  chrome.exe
   ```

How to read it:
- **The app shows `True` but the light does not change:** the problem is in the client. Check that the task and process user match `whoami` (see [Fix Error](#fix-error)) and look at the log; `could not reach` means this computer cannot reach the API.
- **No app shows `True` (not even the browser on a microphone test page):** Windows is not writing the microphone use to the registry for this user, so the client cannot detect it. Check that the microphone access switches are `Allow` and whether the app only appears in the `HKLM` table.
- **No app shows `True`, but the taskbar icon appears and the app is listed in Settings > Privacy & security > Microphone > Recent activity:** Windows tracks the use but does not update the registry keys the client reads (seen on a Windows 11 24H2 laptop, build 26100, whose registry entries stopped updating). Run step 4: if the app shows as `ACTIVE` there, the client's fallback check detects it too. If the light still does not change, check that the log says `registry + audio sessions (fallback)` at startup; if it says `registry only`, run `install.ps1` again so it installs `pycaw`.
- **Teams does not appear at all:** it may be Teams on the web; then the browser (`chrome.exe`, `msedge.exe`) shows up instead.

#### macOS Installation
There is no installation script at the moment. But you can automate it yourself with LaunchAgents or Automator.
##### Requirements
- **Python 3.x**: Ensure Python 3.x is installed on your system.
- **Pip**: Python package manager for installing dependencies.

   ```
   git clone https://github.com/evaristorivi/busylight-evaristorivi
   cd busylight-evaristorivi/client-scripts/macOS/NEWS/
   # or
   cd busylight-evaristorivi/client-scripts/macOS/LEGACY/
   pip install -r requirements.txt # if you get error: externally-managed-environment see how to create virtual environment before in the gnu-linux section. It is the same for macOS.
   python3 mic-in-use_macOS-News.py
   # or
   python3 mic-in-use-macOS-Legacy.py
   ```

busylight-evaristorivi/client-scripts/macOS/NEWS is for current macOS as sonoma.

busylight-evaristorivi/client-scripts/macOS/LEGACY has been tested on el capitan.

On Mac you will have to be the one to automate with Automations. Here are the steps:

Open Automator and select create an Application.

<img src="images/a.jpg" alt="BusyLight" width="500"/>


You have to find out the python path but be careful, from root otherwise it will give you a different one with your user:

which python3

<img src="images/b.png" alt="BusyLight" width="500"/>

Also if you use virtual environment the path would be then "VENV_DIR"/bin/python3

Then select Run Shell Script and enter the path to python3 followed by the path to the script (You can drag the script here and it will do the magic of autocompleting the full path.).

<img src="images/d.png" alt="BusyLight" width="500"/>

Click Run and if it asks for permissions, give them.

Done, after this you can save it in a directory, and then go to ‘Login Items’ in preferences and add the .app we just created.

macOS Sonoma:

<img src="images/e.jpg" alt="BusyLight" width="500"/>

In Sonoma you'll always see a spinning icon in the top bar, but it's not annoying.
<img src="images/icomacos.png" alt="BusyLight" width="500"/>


macOS El Capitan:
The nice thing about El Capitan is that you can hide the task. 

<img src="images/elcapitan.png" alt="BusyLight" width="500"/>


Restart and we'll see how our green light comes on (or red if they're just calling us!). :D

You can also do it with .plist from LaunchDaemons or LaunchAgent but as it worked for me I didn't try it any other way.

#### GNU-Linux Installation
##### Requirements
- **Python 3.x**: Ensure Python 3.x is installed on your system.
- **Pip**: Python package manager for installing dependencies.

   ```
   git clone https://github.com/evaristorivi/busylight-evaristorivi
   cd busylight-evaristorivi/client-scripts/gnu-linux/
   # creation of the virtual environment, because in the latest python updates without this it will give error: externally-managed-environment
   mkdir -p venv
   python3 -m venv venv
   venv/bin/pip install --upgrade pip
   venv/bin/pip install -r requirements.txt
   venv/bin/python3 mic-in-use-gnu-linux.py
   ```

### Tested Environments and Known Limitations
Each client has only been tested in the environment listed below. Other setups have not been tested and may not work. If you need support for one of them, please [open an issue](https://github.com/evaristorivi/busylight-evaristorivi/issues) and it can be looked into.

- **Windows**: tested on Windows 11, with Store apps (new Teams) and desktop apps (Chrome, Zoom, etc.).
- **GNU/Linux**: detection relies on `pactl` (PulseAudio, or PipeWire with `pipewire-pulse`).
  - ALSA-only systems (no `pactl`) are not supported: the client stops at startup, and the ALSA check would report the microphone as always in use.
  - Run it as the desktop user, not as root or as a system service: `pactl` only sees the audio of the user running it.
  - Any app capturing audio counts as microphone in use (volume meters, EasyEffects, screen recorders recording audio, etc.).
- **macOS NEWS**: tested on macOS Sonoma with the system language in English.
  - It reads the English text shown by Control Center ("Microphone ... in use"), so with macOS in another language the microphone is not detected.
  - Other macOS versions have not been tested.
- **macOS LEGACY**: tested on El Capitan (Intel Mac).
- **GNU/Linux, macOS and the shutdown script**: if the API cannot be reached (for example while the Raspberry Pi restarts), the client stops and must be started again. They do not write a log file (only the Windows client does).
   
###  [Shutdown Script - Optional]
The leds-off_Windows_and_macOS.py script is intended to turn off the LED lights when the system is shut down. It can be configured to run automatically when the user logs off.

This is optional as the API server will turn off the lights outside of the configured schedule anyway.

###  Result

<img src="images/door.jpg" alt="BusyLight" width="500"/>
<img src="images/me.jpg" alt="BusyLight" width="500"/>
<img src="images/me2.jpg" alt="BusyLight" width="500"/>

With two 3D printed diffusers together to obtain a fully diffused light without the LED dots being visible.
The outer layer is also printed with initials.


## License
This project is licensed under the MIT License - see the [LICENSE file](./LICENSE) for details.

## Inspired

- [Building a Busy Light for Microsoft Teams Presence](https://www.eliostruyf.com/diy-building-busy-light-show-microsoft-teams-presence)
- [Unicorn Busy Server](https://github.com/carolinedunn/unicorn-busy-server)

