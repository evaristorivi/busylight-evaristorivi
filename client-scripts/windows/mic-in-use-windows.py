# ---------------------------------------------------------------------------------------
# Project: BusyLight Windows Client
# Author: Evaristo R. Rivieccio Vega - SysAdmin
# GitHub: https://github.com/evaristorivi
# LinkedIn: https://www.linkedin.com/in/evaristorivieccio/
# Web: https://www.evaristorivieccio.es/
# ---------------------------------------------------------------------------------------
# Description:
# This Python script is a Windows client designed to control the BusyLight system by 
# monitoring the status of audio sessions in real-time. The script uses the Pycaw library 
# to detect whether the microphone is in use by common communication applications 
# such as Microsoft Teams, Zoom, Skype, or Slack. 
# 
# When the microphone is in use, it sends a signal to the BusyLight API to turn the LED 
# strip red. When the microphone is not in use, it sends a signal to change the color to green.
#
# The client can operate in shared mode or full mode:
# - **Shared mode**: Controls either the left or right half of the LED strip (useful for shared offices).
# - **Full mode**: Controls the entire strip.
#
# The script continuously monitors the audio session states and only sends signals to 
# the API when a change in the microphone status is detected.
#
# Configuration options allow setting the mode (shared or full) and defining which half of 
# the strip to control in shared mode.
#
# Usage:
# Run the script directly using Python. Ensure the BusyLight API is correctly configured and running.
# Activity is logged with timestamps to busylight.log next to this script (C:\busylight\busylight.log
# when installed), and also to the console when run with python.exe.
#
# ---------------------------------------------------------------------------------------

import json
import logging
import os
import sys
import time
import winreg
from logging.handlers import RotatingFileHandler

import requests

# -----------------------------
# CONFIGURATION
# -----------------------------

base_url = "http://192.168.1.129:5000/API/signal"

USE_SHARED_MODE = True
SHARED_SIDE = "right"

MICROPHONE_REG_BASE = r"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone"

# Log file: busylight.log next to this script (C:\busylight when installed), rotated at
# LOG_MAX_BYTES keeping LOG_BACKUP_COUNT old files (busylight.log.1, .2, ...).
# Falls back to %LOCALAPPDATA%\busylight if that folder is not writable.
LOG_FILE_NAME = "busylight.log"
LOG_MAX_BYTES = 1_000_000
LOG_BACKUP_COUNT = 3

# -----------------------------
# LOGGING
# -----------------------------

log = logging.getLogger("busylight")


def setup_logging():
    """
    Logs to a rotating file and, when there is a console (python.exe), to the console too.
    Under pythonw.exe (scheduled task) there is no console, so the file is the only output.
    Returns the log file path, or None if no log file could be opened.
    """
    log.setLevel(logging.INFO)
    formatter = logging.Formatter("%(asctime)s %(levelname)-7s %(message)s", "%Y-%m-%d %H:%M:%S")

    log_path = None
    candidates = [
        os.path.dirname(os.path.abspath(__file__)),
        os.path.join(os.environ.get("LOCALAPPDATA", os.path.expanduser("~")), "busylight"),
    ]
    for folder in candidates:
        try:
            os.makedirs(folder, exist_ok=True)
            path = os.path.join(folder, LOG_FILE_NAME)
            handler = RotatingFileHandler(
                path, maxBytes=LOG_MAX_BYTES, backupCount=LOG_BACKUP_COUNT, encoding="utf-8"
            )
        except OSError:
            continue
        handler.setFormatter(formatter)
        log.addHandler(handler)
        log_path = path
        break

    if sys.stdout is not None:
        console = logging.StreamHandler(sys.stdout)
        console.setFormatter(formatter)
        log.addHandler(console)

    return log_path

# -----------------------------
# BUSYLIGHT API
# -----------------------------

def send_signal(color):
    payload = {"color": color}

    if USE_SHARED_MODE:
        payload["half"] = SHARED_SIDE

    try:
        response = requests.post(
            base_url,
            headers={"Content-Type": "application/json"},
            data=json.dumps(payload),
            timeout=3
        )
        try:
            body = response.json()
        except ValueError:
            body = response.text
        level = logging.INFO if response.ok else logging.WARNING
        log.log(level, "API %s -> HTTP %s %s", color, response.status_code, body)

    except requests.RequestException as e:
        log.error("API %s -> could not reach %s: %s", color, base_url, e)

# -----------------------------
# MICROPHONE DETECTION
# -----------------------------

def _subkeys(key):
    """Yields the names of the direct subkeys of an open registry key."""
    i = 0
    while True:
        try:
            yield winreg.EnumKey(key, i)
        except OSError:
            return
        i += 1


def _is_in_use(app_key):
    """True if the app behind this registry key is using the microphone right now."""
    try:
        start, _ = winreg.QueryValueEx(app_key, "LastUsedTimeStart")
    except FileNotFoundError:
        return False
    try:
        stop, _ = winreg.QueryValueEx(app_key, "LastUsedTimeStop")
    except FileNotFoundError:
        stop = 0
    # If start > stop → microphone currently in use
    return start > stop


def _find_app_using_microphone(path):
    """
    Returns the name of the first app under `path` that is using the microphone, or None.
    Store (packaged) apps such as the new Teams are direct subkeys of the base key;
    desktop (non-packaged) apps such as browsers or classic Teams are grouped one level
    deeper, under the "NonPackaged" subkey, so that one is searched too.
    """
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, path) as key:
        for name in _subkeys(key):
            sub_path = path + "\\" + name
            if name == "NonPackaged":
                found = _find_app_using_microphone(sub_path)
                if found:
                    return found
                continue
            try:
                with winreg.OpenKey(winreg.HKEY_CURRENT_USER, sub_path) as app_key:
                    if _is_in_use(app_key):
                        return name
            except OSError:
                continue
    return None


_last_check_error = None


def any_app_using_microphone():
    """
    Returns (True, app_name) if any application is currently using the microphone.
    Uses Windows CapabilityAccessManager registry (reliable for Teams/WebView2 apps),
    covering both Store apps and desktop (NonPackaged) apps.
    """
    global _last_check_error
    try:
        app = _find_app_using_microphone(MICROPHONE_REG_BASE)
        if _last_check_error is not None:
            log.info("Microphone check working again")
            _last_check_error = None
        if app:
            return True, app
    except Exception as e:
        # The check runs every 2 s: log each distinct error once, not on every loop
        if str(e) != _last_check_error:
            log.error("Microphone check error: %s", e)
            _last_check_error = str(e)

    return False, None

# -----------------------------
# MAIN LOOP
# -----------------------------

def report(in_use, app):
    if in_use:
        log.info("Microphone in use by: %s", app)
        send_signal("red")
    else:
        log.info("Microphone not in use")
        send_signal("green")


def main():
    log_path = setup_logging()
    log.info(
        "BusyLight client started (PID %s, user %s, %s) - API %s, %s",
        os.getpid(), os.environ.get("USERNAME", "?"), os.path.basename(sys.executable),
        base_url, f"shared mode, {SHARED_SIDE} half" if USE_SHARED_MODE else "full mode",
    )
    log.info("Log file: %s", log_path or "none (no writable folder)")

    try:
        # Initial state
        mic_in_use, app = any_app_using_microphone()
        report(mic_in_use, app)

        # Monitoring loop
        while True:
            in_use, app = any_app_using_microphone()

            if in_use != mic_in_use:
                report(in_use, app)
                mic_in_use = in_use

            time.sleep(2)
    except KeyboardInterrupt:
        log.info("BusyLight client stopped (Ctrl+C)")
    except Exception:
        # Under pythonw there is no console: without this a crash would leave no trace
        log.exception("BusyLight client crashed")
        raise

# -----------------------------
# ENTRY POINT
# -----------------------------

if __name__ == "__main__":
    main()