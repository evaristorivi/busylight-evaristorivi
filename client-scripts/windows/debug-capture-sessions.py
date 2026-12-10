# ---------------------------------------------------------------------------------------
# Project: BusyLight Windows Client - capture sessions debug
# Author: Evaristo R. Rivieccio Vega - SysAdmin
# GitHub: https://github.com/evaristorivi
# ---------------------------------------------------------------------------------------
# Description:
# Lists the audio CAPTURE sessions (microphones) of every active input device, with the
# process behind each one and its state. Unlike the privacy registry used by
# mic-in-use-windows.py, this asks the audio engine directly, so it works even where
# Windows does not write LastUsedTimeStart/Stop to the registry.
#
# Run it while an app is using the microphone:
#    pip install pycaw
#    python debug-capture-sessions.py          # one snapshot
#    python debug-capture-sessions.py --watch  # refresh every 2 s (Ctrl+C to stop)
# ---------------------------------------------------------------------------------------

import os
import sys
import time

import psutil
from comtypes import CLSCTX_ALL, CoInitialize
from pycaw.pycaw import AudioUtilities, IAudioSessionControl2, IAudioSessionManager2

E_CAPTURE = 1                 # EDataFlow: eCapture (input devices)
DEVICE_STATE_ACTIVE = 1
STATES = {0: "Inactive", 1: "ACTIVE", 2: "Expired"}


def device_name(dev):
    try:
        return AudioUtilities.CreateDevice(dev).FriendlyName
    except Exception:
        return dev.GetId()


def process_name(pid):
    if pid == 0:
        return "System"
    try:
        return psutil.Process(pid).name()
    except psutil.Error:
        return "?"


def snapshot():
    enumerator = AudioUtilities.GetDeviceEnumerator()
    collection = enumerator.EnumAudioEndpoints(E_CAPTURE, DEVICE_STATE_ACTIVE)
    lines = []
    for i in range(collection.GetCount()):
        dev = collection.Item(i)
        lines.append(f"Micro: {device_name(dev)}")
        try:
            mgr = dev.Activate(IAudioSessionManager2._iid_, CLSCTX_ALL, None)
            mgr = mgr.QueryInterface(IAudioSessionManager2)
            sessions = mgr.GetSessionEnumerator()
            count = sessions.GetCount()
        except Exception as e:
            lines.append(f"   error reading sessions: {e}")
            continue
        if count == 0:
            lines.append("   (no sessions)")
        for j in range(count):
            try:
                ctl = sessions.GetSession(j).QueryInterface(IAudioSessionControl2)
                pid = ctl.GetProcessId()
                state = STATES.get(ctl.GetState(), ctl.GetState())
                lines.append(f"   {state:<8} PID {pid:<6} {process_name(pid)}")
            except Exception as e:
                lines.append(f"   error reading session: {e}")
    return lines


def main():
    CoInitialize()
    if "--watch" in sys.argv:
        while True:
            os.system("cls")
            print(time.strftime("%H:%M:%S"), "- Ctrl+C to stop")
            print("\n".join(snapshot()))
            time.sleep(2)
    else:
        print("\n".join(snapshot()))


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
