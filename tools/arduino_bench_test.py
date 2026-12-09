#!/usr/bin/env python3
"""
ATM Arduino bench test - talks to the Arduino directly (no codes, no web app).
Use it to check wiring BEFORE running server.py.  STOP server.py first (only one
program can hold the USB port).

  python3 arduino_bench_test.py                 # menu
  python3 arduino_bench_test.py /dev/ttyACM0    # choose the port yourself
"""
import glob
import sys
import time

import serial

port = sys.argv[1] if len(sys.argv) > 1 else next(iter(sorted(glob.glob("/dev/ttyACM*") + glob.glob("/dev/ttyUSB*"))), None)
if not port:
    sys.exit("No Arduino found. Check the USB cable.")

ser = serial.Serial(port, 9600, timeout=0.5)
print(f"Opened {port}, waiting for the Arduino to reboot...")
t0 = time.time()
while time.time() - t0 < 6 and ser.readline().decode(errors="ignore").strip() != "READY":
    pass


def send(cmd, wait=20):
    ser.reset_input_buffer()
    ser.write((cmd + "\n").encode())
    t0 = time.time()
    while time.time() - t0 < wait:
        line = ser.readline().decode(errors="ignore").strip()
        if line:
            print(f"   Arduino: {line}")
            return line
    print("   (no reply)")


MENU = """
 1-4  spin that dispense servo until the limit switch trips
 s    read all 4 limit switches (press one by hand, then press s)
 p    ping
 q    quit
"""
print(MENU)
while True:
    choice = input("> ").strip().lower()
    if choice in ("1", "2", "3", "4"):
        send(f"DISPENSE:{choice}")
    elif choice == "s":
        send("SWITCH?")
    elif choice == "p":
        send("PING")
    elif choice == "q":
        break
    else:
        print(MENU)
