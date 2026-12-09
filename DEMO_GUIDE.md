# ATM Mayo demo: set up everything, then film the full run

## What you need
- Raspberry Pi 4 + power supply + microSD card + touchscreen (on the Pi)
- Arduino Uno R3 + USB A-to-B cable
- 4 continuous-rotation servos, 4 limit switches (with COM + NO terminals)
- Breadboard, male-to-male jumper wires, a 5 V power supply (3 A or more)
- A laptop on the SAME Wi-Fi as the Pi (it runs the app and the Arduino IDE)

## Part A. Wire the hardware (power OFF, nothing plugged in)
1. Breadboard rails: supply + wire -> `+` rail, supply - wire -> `-` rail. If your rails are split in the middle, bridge each half with a jumper.
2. Join grounds: one jumper from the `-` rail to a GND pin on the Arduino.
3. Each servo has 3 wires: brown/black -> `-` rail, red -> `+` rail, orange/yellow (signal) -> Arduino pin:
   rack 1 = D9, rack 2 = D10, rack 3 = D11, rack 4 = D6.
4. Each limit switch: use COM and NO. One wire -> Arduino pin, the other -> `-` rail:
   rack 1 = D2, rack 2 = D3, rack 3 = D4, rack 4 = D7.
5. Arduino 5V pin: leave empty. The Arduino is powered by its USB cable.
6. Check that no red wire touches a blue-rail wire. Plug the Arduino USB in first, then switch on the 5 V supply.

Rack layout: 1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right. The paddle must press that rack's switch when the item is pushed out.

## Part B. Put the program on the Arduino (laptop)
1. Install the Arduino IDE from arduino.cc. Unzip `atm_pi_v5.zip` into a folder.
2. Open `arduino/atm_dispenser_v4/atm_dispenser_v4.ino`.
3. Tools > Board > Arduino AVR Boards > Arduino Uno. Tools > Port > the one that appeared when you plugged in.
4. Click Upload (right arrow). Wait for "Done uploading".
5. Tools > Serial Monitor, set 9600 baud, line ending "Newline". Type `PING` (reply `PONG`). Press a limit switch by hand and type `SWITCH?` (that rack shows PRESSED).
6. Try `DISPENSE:1`. The servo must spin and stop when the switch is pressed (press it by hand). If it spins the wrong way, change `SPIN_SPEED = 160` to `20` and upload again.
7. Close the Serial Monitor and move the USB cable from the laptop to the Pi.

## Part C. Set up the Raspberry Pi
1. Flash the SD card with Raspberry Pi Imager: Raspberry Pi OS (64-bit) with desktop. In its settings: hostname `atm-pi`, username `pi`, a password, your Wi-Fi, enable SSH.
2. Boot the Pi with the touchscreen attached. Open a terminal on it and run `hostname -I`. The first number is the Pi's IP address (write it down). Your laptop and Pi must be on the same Wi-Fi.
3. On the laptop, in the unzipped folder, copy the files over (replace `PI_IP`):
```
ssh pi@PI_IP "mkdir -p /home/pi/atm-mayo"
scp -r server.py requirements.txt dist deploy tools pi@PI_IP:/home/pi/atm-mayo/
```
(No ssh? Copy those same items with a USB stick into `/home/pi/atm-mayo`.)
4. On the Pi terminal:
```
cd /home/pi/atm-mayo
python3 -m venv venv
./venv/bin/pip install -r requirements.txt
cp deploy/atm.env.example atm.env
python3 -c "import secrets;print(secrets.token_urlsafe(24))"
nano atm.env
```
   Replace `CHANGE-ME-to-a-long-random-string` with the random text printed above (this is the access key; keep a copy). Save with Ctrl+O, Enter, Ctrl+X. Then `chmod 600 atm.env`.
5. Test the servos: `./venv/bin/python tools/arduino_bench_test.py`. Type `1`, `2`, `3`, `4`. Each rack must spin and stop on its own switch and reply `OK:n`. `q` quits.
6. Start on power-on:
```
sudo cp deploy/atm-mayo.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now atm-mayo
curl http://localhost:5000/api/health
```
   You should see `"ok":true`, `"keyConfigured":true`, `"kioskReady":true`.
7. Open the touchscreen automatically: `chmod +x deploy/start-kiosk-browser.sh`, then `sudo raspi-config` > System Options > Boot / Auto Login > Desktop Autologin. Then:
```
mkdir -p ~/.config/labwc
echo '/home/pi/atm-mayo/deploy/start-kiosk-browser.sh &' >> ~/.config/labwc/autostart
```
   (Pi OS from 2025 uses labwc. If `~/.config/wayfire.ini` exists instead, add `kiosk = /home/pi/atm-mayo/deploy/start-kiosk-browser.sh` under its `[autostart]` heading. On old LXDE systems append `@/home/pi/atm-mayo/deploy/start-kiosk-browser.sh` to `~/.config/lxsession/LXDE-pi/autostart`.)
8. `sudo reboot`. About a minute later the kiosk must show "Touch to Begin" with no keyboard or mouse. That is the power-on test.
9. From the laptop browser, open `http://PI_IP:5000/api/health`. If it loads, the network works.

## Part D. Load the racks (kiosk service mode)
1. On the kiosk: Touch to Begin > Test kit > on the keypad type `000000` > Confirm & Dispense. The Service mode screen opens.
2. For each rack tap Load, pick Test kit or Treatment, tap the name box and type the name, tap the quantity box and type a number, tap Save rack:
   - Rack 1: `Covid-19 Test Strip` (Test kit), 5
   - Rack 2: `Covid/Flu A/B Test` (Test kit), 5
   - Rack 3: the exact name of your Z... 75 mg treatment (Treatment), 5
   - Rack 4: `Empty Rx Bottle` (Treatment), 5
3. Put the products in the racks and tap Test on each rack. It must spin and report "limit switch tripped". Tap Exit.

## Part E. Run the app (laptop)
1. Install Flutter (docs.flutter.dev/get-started/install) and Chrome. In a terminal run `flutter doctor` and fix anything marked with a red cross.
2. Unzip your original `atm_mayo_shipping.zip`. Copy everything inside `flutter_app_changes/lib/` from my zip over `atm_mayo/lib/` (same folder names, say yes to replace).
3. In a terminal: `cd atm_mayo`, `flutter pub get`, `flutter run -d chrome --web-port 8080`.
4. For filming, press F12 in Chrome, then Ctrl+Shift+M (device toolbar) and choose a phone size.
5. On the login screen tap "Configure Raspberry Pi ATM Connection". Enter `PI_IP`, paste the access key, tap Test Connection & Sync Codes. You need a green "Pi Live" and "ATM has 4 item type(s) loaded".
Important: the app keeps its data in memory. Do not refresh the page during the demo, or the patient and nurse records reset.

## Part F. The demo script
Accounts: `patient1` / `password`, `nurse1` / `password` (log out and back in to switch; data is kept).
1. Patient: log in as patient1. Show the dashboard. Tap Report Symptoms, fill the 3 steps, continue to the chat (needs internet for the AI; skip with Back if it errors).
2. Nurse: Logout, log in as nurse1, open John Doe. Under "Test Approvals & Logs" find the COVID-19 Test (PENDING). Tap "Approve Test Kit & Issue Code". The list shows only what the ATM has loaded. Choose "Covid/Flu A/B Test", type instructions, tap "Approve & Generate". Read out the 6-digit code (call it code A). Tap Done.
3. Patient: Logout, log in as patient1. The card shows TEST KIT TICKET with code A.
4. Kiosk: Touch to Begin > Test kit > type code A > Confirm & Dispense. Rack 2 spins and stops, then "Please collect your test kit". Take it and tap Next.
5. Patient: tap the test card > pick `test_result_positive.png` > Submit Test Results > Done.
6. Nurse: log in as nurse1 > John Doe. The card says SUBMITTED. Tap "Review & Prescribe", choose the Z... 75 mg treatment, type instructions, Approve & Generate. Read out code B.
7. Patient: log in as patient1. The card shows the ATM DISPENSING TICKET with code B and "Synced to ATM Raspberry Pi".
8. Kiosk: Touch to Begin > Medication > type code B > Confirm > "Yes, dispense medication". Rack 3 spins and stops. Collect the treatment and tap Done.

## Reset between takes
On the Pi: `sudo systemctl stop atm-mayo; rm /home/pi/atm-mayo/codes_db.json; sudo systemctl start atm-mayo`. Restart the app in Chrome (`r` in the terminal does a hot restart). Racks keep their counts; restock in service mode.

## If something goes wrong
- App says Pi unreachable: same Wi-Fi? Guest Wi-Fi blocks devices. Test `http://PI_IP:5000/api/health` in the laptop browser.
- "rejected the access key": the key in the app must match `ATM_API_KEY` in `atm.env`; after changing it run `sudo systemctl restart atm-mayo`.
- Nurse list is empty or "not loaded": load the racks in service mode first, then reconnect in the app so it refreshes.
- Kiosk shows the jam screen: switch not wired, paddle not reaching it, or rack empty. The code is not used; fix and try again.
- Servos twitch or reset: use a stronger 5 V supply, check the ground jumper.
- Live logs on the Pi: `journalctl -u atm-mayo -f`.
