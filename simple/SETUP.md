# ATM Mayo simple demo: exact setup

The ATM accepts any 6-digit code whose FIRST digit is 1-4:
1 = Fastep COVID-19 test (rack 1), 2 = Oseltamivir capsules (rack 2), 3 = Flowflex COVID-19 antigen home test (rack 3), 4 = prescription bottle (rack 4).
Any other first digit is rejected. The app and the ATM do not need to be on the same network: the patient types the code shown in the app on the ATM touchscreen.

## 1. Wire it (everything unplugged)
- Breadboard: 5 V supply + to the `+` rail, supply - to the `-` rail. Jumper from the `-` rail to an Arduino GND pin.
- Servos (brown/black to `-`, red to `+`, signal to Arduino): rack 1 = D9, rack 2 = D10, rack 3 = D11, rack 4 = D6.
- Limit switches (COM and NO terminals; one wire to the Arduino pin, the other to the `-` rail): rack 1 = D2, rack 2 = D3, rack 3 = D4, rack 4 = D7.
- Leave the Arduino 5V pin empty. Plug the Arduino USB cable in first, then switch on the 5 V supply.
- Rack layout: 1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right. Each paddle must press its own switch when the item is pushed out.

## 2. Arduino (laptop)
1. Install the Arduino IDE (arduino.cc). Open `simple/arduino/atm_simple/atm_simple.ino`.
2. Tools > Board > Arduino Uno. Tools > Port > your Arduino. Click Upload.
3. Move the USB cable to the Raspberry Pi. (If a servo spins the wrong way, change `SPIN_SPEED = 160` to `20` and upload again.)

## 3. Raspberry Pi (4 commands)
Use Raspberry Pi OS (64-bit) with desktop, with the touchscreen attached. Open a terminal on the Pi:
```
sudo apt update && sudo apt install -y git
git clone https://github.com/CalebJ3000/Mayo-ATM
cd Mayo-ATM/simple
bash install_on_pi.sh
```
Then `sudo reboot`. About a minute later the touchscreen shows "Enter your 6-digit pickup code". From then on it starts by itself every time the Pi powers on.

Test without the app: tap `1 2 3 4 5 6`. Rack 1 spins until its switch trips, the screen says "Please collect your item below". Try `5 1 2 3 4 5`: it is rejected.

## 4. The app (laptop)
1. Install Flutter (docs.flutter.dev/get-started/install) and Chrome. Run `flutter doctor`.
2. Unzip your ORIGINAL `atm_mayo_shipping.zip` (a fresh copy, without earlier changes). Clone this repo too: `git clone https://github.com/CalebJ3000/Mayo-ATM`.
3. Patch the app and run it:
```
python3 Mayo-ATM/simple/apply_app_patch.py path/to/atm_mayo
cd path/to/atm_mayo
flutter pub get
flutter run -d chrome --web-port 8080
```
(The AI chat needs internet.) Do not refresh the page during the demo; the app keeps its data in memory.

## 5. Run the demo
Stage 1: symptoms, test prescribed, code, ATM dispenses the test
1. Log in: `patient1` / `password`. Tap Report Symptoms, fill the 3 steps. The chat opens.
2. Type: `I have had a fever, cough and body aches for 2 days.` Answer the questions (tap the chips) or tap **Diagnose Now**.
3. The AI shows a prescription card for a test (say "I'd like the Flowflex test" to get that one instead of Fastep). Tap **Generate ATM Pickup Code**.
4. A code appears that starts with 1 (Fastep) or 3 (Flowflex), e.g. `148203`. Read the instructions on screen.
5. At the ATM, type the code. The rack spins, you collect the test.

Stage 2: test result, treatment prescribed, new code, ATM dispenses treatment
6. Back in the app chat tap **My test is POSITIVE** (or type the result, for example `I took the test and it is positive`).
7. The AI analyses the result and prescribes treatment. Positive gives Oseltamivir (code starts with 2); negative gives the prescription bottle (code starts with 4). Tap **Generate ATM Pickup Code**.
8. At the ATM, type the new code. The rack spins, you collect the treatment.

If the AI picks something unexpected the demo still works: any test gives a code starting with 1, any other treatment a code starting with 4. You can also type a code yourself at any time (for example `300000` for the Flowflex rack).

## Fixes
- Nothing on the touchscreen after reboot: on the Pi run `sudo systemctl status atm-simple` and `curl http://localhost:5000/health`.
- Screen works but no servo moves: `journalctl -u atm-simple -f` shows `[ARDUINO ERROR]` if the USB cable is not found.
- Jam message after about 15 seconds: the switch is not wired, the paddle does not reach it, or the rack is empty.
- Try the screen without hardware: `ATM_HARDWARE=off python3 atm_simple.py` and open http://localhost:5000
- Update later: `cd ~/Mayo-ATM && git pull && sudo systemctl restart atm-simple`
