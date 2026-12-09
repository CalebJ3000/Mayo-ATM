# Wiring: Arduino Uno R3, 4 servos, 4 limit switches, external 5 V supply

Reference table. Wire one part at a time following the chat steps.

| Rack | Servo signal (orange/yellow) | Limit switch (one wire to pin, other to GND) |
|---|---|---|
| 1 | D9  | D2 |
| 2 | D10 | D3 |
| 3 | D11 | D4 |
| 4 | D6  | D7 |

Servo red wire -> breadboard + rail (external 5 V). Servo brown/black wire -> breadboard - rail.
Breadboard - rail -> Arduino GND (this joins the grounds; without it the servos twitch or ignore commands).
Arduino 5V pin: NOT connected to anything. Arduino is powered by the USB cable from the Pi.
No capacitor is used. If a servo twitches or the others glitch when one starts, use a bigger supply (or add a 470-1000 uF capacitor across the rails later).
Power supply: 5 V (not 6 V+), at least 3 A recommended for 4 continuous servos.
Limit switch: use COM and NO terminals. No resistor needed (the Arduino's internal pull-up is on).
