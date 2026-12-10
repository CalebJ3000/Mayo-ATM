// ATM Mayo SIMPLE DEMO - Arduino Uno R3: 4 servos + 4 limit switches (same wiring as before)
//
// Commands from the Raspberry Pi (USB serial, 9600 baud, newline-terminated):
//   DISPENSE:n  -> spins servo n (1-4) UNTIL THAT RACK'S LIMIT SWITCH IS TRIPPED
//                  replies OK:n  or  FAIL:n (safety timeout)
//   PING        -> replies PONG
//   SWITCH?     -> replies e.g. SWITCH:1=OPEN,2=PRESSED,3=OPEN,4=OPEN   (wiring check)
//   anything else -> replies ERR:CMD
//
// The Arduino never sees pickup codes: the Pi checks the code, then sends DISPENSE.
//
// PIN MAP (rack n uses servo pin n and switch pin n)
//   Rack 1: servo signal D9   switch D2 -> GND
//   Rack 2: servo signal D10  switch D3 -> GND
//   Rack 3: servo signal D11  switch D4 -> GND
//   Rack 4: servo signal D6   switch D7 -> GND
//   Servo power (red) and ground (brown/black) come from the breadboard 5 V rails,
//   NOT from the Arduino. Breadboard GND rail must connect to an Arduino GND pin.

#include <Servo.h>

const int SERVO_PINS[4]  = {9, 10, 11, 6};
const int SWITCH_PINS[4] = {2, 3, 4, 7};

// Continuous-rotation servos: 90 = stop, >90 one way, <90 the other.
// If a servo spins the wrong way, change SPIN_SPEED to 20.
const int SERVO_STOP = 90;
const int SPIN_SPEED = 160;

// Safety limits only. Normally the servo stops when the switch trips, long before these.
const unsigned long SPIN_TIMEOUT_MS    = 15000;  // no press by now -> FAIL (jam / empty rack / broken switch wire)
const unsigned long RELEASE_TIMEOUT_MS = 5000;   // paddle stuck on the switch -> FAIL
// TIMED MODE: set USE_LIMIT_SWITCHES to false and the servo just spins for SPIN_TIME_MS, then stops.
// No switches needed. Make SPIN_TIME_MS longer/shorter until the item drops out the right distance.
const bool USE_LIMIT_SWITCHES = false;
const unsigned long SPIN_TIME_MS = 2500;
const unsigned long DEBOUNCE_MS        = 30;
const unsigned long EXTRA_PUSH_MS      = 0;      // keep spinning this long after the trip (tune if needed)

Servo dispenser[4];

bool switchPressed(int rack) {
  return digitalRead(SWITCH_PINS[rack - 1]) == LOW;   // INPUT_PULLUP: pressed = LOW
}

bool switchPressedDebounced(int rack) {
  if (!switchPressed(rack)) return false;
  delay(DEBOUNCE_MS);
  return switchPressed(rack);
}

bool dispenseItem(int rack) {
  Servo &sv = dispenser[rack - 1];
  bool confirmed = false;

  sv.attach(SERVO_PINS[rack - 1]);
  sv.write(SPIN_SPEED);
  unsigned long start = millis();

  if (!USE_LIMIT_SWITCHES) {                      // timed mode: spin, wait, stop
    delay(SPIN_TIME_MS);
    sv.write(SERVO_STOP);
    delay(200);
    sv.detach();
    return true;
  }

  // Phase 1: if the paddle is resting on the switch from last time, spin off it first.
  bool released = true;
  while (switchPressedDebounced(rack)) {
    if (millis() - start > RELEASE_TIMEOUT_MS) { released = false; break; }
  }

  // Phase 2: spin until the paddle trips this rack's switch.
  if (released) {
    while (millis() - start < SPIN_TIMEOUT_MS) {
      if (switchPressedDebounced(rack)) { confirmed = true; break; }
    }
  }

  if (confirmed && EXTRA_PUSH_MS > 0) delay(EXTRA_PUSH_MS);
  sv.write(SERVO_STOP);
  delay(200);
  sv.detach();                                    // no jitter while idle
  return confirmed;
}

void setup() {
  Serial.begin(9600);
  for (int i = 0; i < 4; i++) pinMode(SWITCH_PINS[i], INPUT_PULLUP);
  Serial.println("READY");
}

void loop() {
  if (!Serial.available()) return;
  String cmd = Serial.readStringUntil('\n');
  cmd.trim();

  if (cmd.startsWith("DISPENSE:")) {
    String arg = cmd.substring(9);
    int rack = (arg.length() == 1 && arg[0] >= '1' && arg[0] <= '4') ? arg.toInt() : 0;
    if (rack == 0) {
      Serial.println("ERR:RACK");
    } else {
      Serial.print(dispenseItem(rack) ? "OK:" : "FAIL:");
      Serial.println(rack);
    }
  } else if (cmd == "PING") {
    Serial.println("PONG");
  } else if (cmd == "SWITCH?") {
    Serial.print("SWITCH:");
    for (int r = 1; r <= 4; r++) {
      Serial.print(r);
      Serial.print(switchPressed(r) ? "=PRESSED" : "=OPEN");
      if (r < 4) Serial.print(",");
    }
    Serial.println();
  } else if (cmd.length() > 0) {
    Serial.println("ERR:CMD");
  }
}
