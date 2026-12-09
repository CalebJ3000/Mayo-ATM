# What changed (v5: service mode + live inventory)

- v6: two-stage nurse flow added to the app (test KIT code first, then treatment code after the result upload). See DEMO_GUIDE.md for the full setup and filming script.

- Staff type the admin ID (default `000000`, change with `ATM_ADMIN_ID`) on the kiosk keypad to open SERVICE MODE: load / restock / unload each of the 4 racks (name, test kit or treatment, quantity) with an on-screen keyboard, and test-spin a rack.
- What is loaded is saved in `inventory.json` on the Pi. The app reads it from `GET /api/inventory` (needs the access key) and the AI is told to pick only from it.
- A code is only created if the item is loaded and in stock. The rack decides test kit vs treatment. The Pi dispenses from that rack and subtracts 1 only after the limit switch trips.
- `racks.json` is gone (replaced by service mode).
- Flutter files to copy over `atm_mayo/lib/`: `services/atm_pi_service.dart`, `widgets/atm_pi_connection_sheet.dart`, `screens/chat_screen.dart`, `screens/nurse_patient_detail_screen.dart`. Not compiled here.
