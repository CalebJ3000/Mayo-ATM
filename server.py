"""
ATM Mayo - ATM machine server for the Raspberry Pi 4 (v2: Arduino + strict codes).

Runs on the Raspberry Pi and does four jobs:
  1. Serves the touchscreen kiosk (the React build in dist/, with its on-screen keypad).
  2. Receives pickup codes from the web/mobile app over the local network
     (POST /api/codes).  Requires the shared key ATM_API_KEY.
  3. Checks codes typed on the touchscreen.  ONLY codes the app registered are accepted:
     exactly 6 digits, right pickup type, not used, not expired.  Wrong guesses are
     counted per terminal and locked out after 5 misses.
  4. Talks to the Arduino over USB serial to spin the dispense servo until that rack's
     limit switch trips.
  5. SERVICE MODE: type the admin ID (default 000000) on the kiosk keypad to load, restock
     or unload the 4 racks. What is loaded is what the web app is told is available
     (GET /api/inventory), and a code is only accepted for an item that is loaded.

Run on the Pi:    ATM_API_KEY=your-secret python3 server.py
Kiosk (on Pi):    http://localhost:5000
Health check:     http://<pi-ip>:5000/api/health

Environment variables (all optional except ATM_API_KEY):
  ATM_API_KEY            shared secret the web app must send in the X-Kiosk-Key header
  ATM_PORT               default 5000
  ATM_HARDWARE           "arduino" (default) or "off" (no hardware: dev/testing only)
  ATM_SERIAL_PORT        e.g. /dev/ttyACM0 (default: auto-detect)
  ATM_ADMIN_ID           admin ID typed on the kiosk keypad for service mode   (default 000000)
  ATM_INVENTORY_DB       what is loaded in each rack (default: inventory.json next to server.py)
  ATM_CODE_TTL_HOURS     codes expire after this many hours             (default 24)
  ATM_ALLOW_REMOTE_KIOSK set to 1 to let other devices call /api/validate and /api/dispense
"""

import glob
import json
import os
import secrets
import socket
import threading
import time
from datetime import datetime, timedelta

from flask import Flask, jsonify, request, send_from_directory

try:
    import serial  # pyserial
except ImportError:  # only needed when ATM_HARDWARE=arduino
    serial = None

HERE = os.path.dirname(os.path.abspath(__file__))
DIST_CANDIDATES = [
    os.path.join(HERE, "dist"),
    os.path.join(HERE, "atm_mayo", "kiosk", "dist"),
]
CODES_DB_PATH = os.environ.get("ATM_CODES_DB", os.path.join(HERE, "codes_db.json"))
PORT = int(os.environ.get("ATM_PORT", "5000"))
API_KEY = os.environ.get("ATM_API_KEY", "").strip()
HARDWARE_MODE = os.environ.get("ATM_HARDWARE", "arduino").strip().lower()
SERIAL_PORT = os.environ.get("ATM_SERIAL_PORT", "").strip()
BAUD = 9600
CODE_TTL = timedelta(hours=float(os.environ.get("ATM_CODE_TTL_HOURS", "24")))
ALLOW_REMOTE_KIOSK = os.environ.get("ATM_ALLOW_REMOTE_KIOSK", "") == "1"

VALID_TYPES = {"test_kit", "medication"}
DEFAULT_ITEMS = {"test_kit": "Test Kit", "medication": "Medication"}
ADMIN_ID = os.environ.get("ATM_ADMIN_ID", "000000").strip()
INVENTORY_PATH = os.environ.get("ATM_INVENTORY_DB", os.path.join(HERE, "inventory.json"))
ADMIN_SESSION_SECS = 600

# Wrong-guess lockout (server side, so reloading the page does not reset it)
MAX_MISSES = 5
LOCKOUT_SECS = 300

# Must be a little longer than SPIN_TIMEOUT_MS in the Arduino sketch (15 s)
DISPENSE_REPLY_TIMEOUT = 20.0

app = Flask(__name__, static_folder=None)
lock = threading.Lock()
codes = {}  # "123456" -> {type, itemName, ..., status, createdAt, dispensedAt}
misses = []  # timestamps (monotonic) of recent wrong guesses
racks = {n: None for n in range(1, 5)}  # n -> {"name", "type", "count"} or None (empty rack)
admin_sessions = {}  # token -> monotonic expiry


# ----------------------------------------------------------------- helpers
def resolve_dist_dir():
    for candidate in DIST_CANDIDATES:
        if os.path.isfile(os.path.join(candidate, "index.html")):
            return candidate
    return DIST_CANDIDATES[0]


def now():
    return datetime.now().isoformat(timespec="seconds")


def is_valid_code(code):
    """Exactly six ASCII digits (str.isdigit() alone would also accept things like '²')."""
    return len(code) == 6 and all(c in "0123456789" for c in code)


def is_expired(rx):
    try:
        return datetime.now() - datetime.fromisoformat(rx["createdAt"]) > CODE_TTL
    except Exception:
        return False


def load_codes_from_disk():
    if not os.path.isfile(CODES_DB_PATH):
        return {}
    try:
        with open(CODES_DB_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        if not isinstance(data, dict):
            return {}
        for rx in data.values():  # a restart mid-dispense must not leave a code stuck
            if rx.get("status") == "dispensing":
                rx["status"] = "pending"
        return data
    except Exception as exc:
        print(f"[WARN] Could not load {CODES_DB_PATH}: {exc}", flush=True)
        return {}


def save_codes_to_disk():
    tmp_path = f"{CODES_DB_PATH}.tmp"
    try:
        with open(tmp_path, "w", encoding="utf-8") as f:
            json.dump(codes, f, indent=2)
        os.replace(tmp_path, CODES_DB_PATH)
    except Exception as exc:
        print(f"[WARN] Could not persist {CODES_DB_PATH}: {exc}", flush=True)


def get_local_ip():
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.connect(("8.8.8.8", 80))  # no packet is sent; this just picks the LAN interface
        ip = sock.getsockname()[0]
        sock.close()
        return ip
    except Exception:
        return "127.0.0.1"


def read_body():
    data = request.get_json(silent=True) or {}
    inner = data.get("data")
    return inner if isinstance(inner, dict) else data


def from_this_machine():
    return request.remote_addr in ("127.0.0.1", "::1")


def api_key_ok():
    if not API_KEY:
        return False
    sent = request.headers.get("X-Kiosk-Key", "")
    return secrets.compare_digest(sent.encode(), API_KEY.encode())


def require_app_key():
    """For endpoints the web/mobile app uses to register codes."""
    if not API_KEY:
        return jsonify(success=False, reason="server_not_configured",
                       message="ATM_API_KEY is not set on the Pi."), 503
    if not api_key_ok():
        return jsonify(success=False, reason="unauthorized",
                       message="Missing or wrong X-Kiosk-Key."), 401
    return None


def require_kiosk():
    """For endpoints the touchscreen uses: only the Pi itself unless explicitly opened up."""
    if from_this_machine() or ALLOW_REMOTE_KIOSK:
        return None
    return jsonify(success=False, reason="forbidden",
                   message="Kiosk endpoints are only available on the ATM itself."), 403


def require_admin():
    """Service-mode endpoints: the Pi itself only, plus a live admin session token."""
    if not from_this_machine():
        return jsonify(success=False, reason="forbidden", message="Service mode is only on the ATM itself."), 403
    token = request.headers.get("X-Admin-Token", "")
    exp = admin_sessions.get(token)
    if not exp or exp < time.monotonic():
        admin_sessions.pop(token, None)
        return jsonify(success=False, reason="admin_expired", message="Service session expired."), 401
    admin_sessions[token] = time.monotonic() + ADMIN_SESSION_SECS
    return None


def locked_out_seconds():
    """Seconds left on the wrong-guess lockout (0 if not locked). Call with `lock` held."""
    cutoff = time.monotonic() - LOCKOUT_SECS
    misses[:] = [t for t in misses if t > cutoff]
    if len(misses) >= MAX_MISSES:
        return int(misses[0] + LOCKOUT_SECS - time.monotonic()) + 1
    return 0


def norm(name):
    return " ".join(str(name or "").lower().split())


def load_inventory():
    try:
        with open(INVENTORY_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        for key, val in (data.get("racks") or {}).items():
            if key in ("1", "2", "3", "4") and isinstance(val, dict) and val.get("name"):
                racks[int(key)] = {"name": str(val["name"]).strip(),
                                   "type": val.get("type") if val.get("type") in VALID_TYPES else "medication",
                                   "count": max(0, int(val.get("count", 0)))}
    except FileNotFoundError:
        pass
    except Exception as exc:
        print(f"[WARN] Could not read {INVENTORY_PATH}: {exc}", flush=True)


def save_inventory():
    tmp = f"{INVENTORY_PATH}.tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"racks": {str(n): v for n, v in racks.items()}}, f, indent=2)
        os.replace(tmp, INVENTORY_PATH)
    except Exception as exc:
        print(f"[WARN] Could not persist {INVENTORY_PATH}: {exc}", flush=True)


def reserved(n):
    """Codes already issued for rack n and not yet collected. Call with `lock` held."""
    return sum(1 for rx in codes.values()
               if rx.get("rack") == n and rx.get("status") in ("pending", "dispensing"))


def rack_view(n):
    r = racks[n]
    if not r:
        return {"rack": n, "loaded": False, "name": "", "type": "", "count": 0, "reserved": 0, "available": 0}
    res = reserved(n)
    return {"rack": n, "loaded": True, "name": r["name"], "type": r["type"], "count": r["count"],
            "reserved": res, "available": max(0, r["count"] - res)}


def find_rack_for_new_code(b):
    """Pick the rack for a code the app is registering: explicit rack, else by item name.
    Returns (rack_number, None) or (None, error message). Call with `lock` held."""
    wanted = parse_rack(b.get("rack"))
    name = norm(b.get("itemName"))
    candidates = [wanted] if wanted else [n for n in racks if racks[n] and norm(racks[n]["name"]) == name]
    candidates = [n for n in candidates if racks[n] and (not name or norm(racks[n]["name"]) == name)]
    candidates.sort(key=lambda n: -rack_view(n)["available"])
    for n in candidates:
        if rack_view(n)["available"] > 0:
            return n, None
    if candidates:
        return None, f"'{racks[candidates[0]]['name']}' is out of stock."
    return None, "That item is not loaded in this machine."


def current_rack_of(rx):
    """The rack that really holds this code's item right now, or None. Call with `lock` held."""
    n = rx.get("rack")
    if n in racks and racks[n] and racks[n]["count"] > 0 and norm(racks[n]["name"]) == rx.get("rackItem"):
        return n
    return None


def parse_rack(value):
    """1-4 or None (None = use the default rack for the pickup type)."""
    try:
        rack = int(value)
    except (TypeError, ValueError):
        return None
    return rack if 1 <= rack <= 4 else None


def build_entry(b, kind, rack=None):
    return {
        "type": kind,
        "itemName": (racks[rack]["name"] if rack else None) or b.get("itemName") or DEFAULT_ITEMS[kind],
        "patientId": b.get("patientId"),
        "patientName": b.get("patientName") or "Verified Patient",
        "dosage": b.get("dosage") or "Follow prescribed healthcare provider instructions.",
        "instructions": b.get("instructions") or [],
        "predictedDisease": b.get("predictedDisease") or "",
        "prescriber": b.get("prescriber") or "Mayo AI / Care Team",
        "rack": rack,
        "rackItem": norm(racks[rack]["name"]) if rack else "",
        "status": "pending",
        "createdAt": now(),
        "dispensedAt": None,
    }


def new_code():
    """Random 6-digit code from a cryptographic generator, never one already in use."""
    while True:
        code = f"{secrets.randbelow(1_000_000):06d}"
        if code != ADMIN_ID and (code not in codes or codes[code].get("status") != "pending"):
            return code


# ------------------------------------------------------------ Arduino link
class Arduino:
    """USB-serial link to the Arduino Uno (see arduino/atm_dispenser_v3).

    One command at a time (self.io lock).  The port is opened lazily and re-opened
    if the cable is unplugged and plugged back in.
    """

    def __init__(self):
        self.io = threading.Lock()
        self.ser = None
        self.last_error = ""

    @property
    def enabled(self):
        return HARDWARE_MODE == "arduino"

    def _find_port(self):
        if SERIAL_PORT:
            return SERIAL_PORT
        found = (sorted(glob.glob("/dev/serial/by-id/*")) + sorted(glob.glob("/dev/ttyACM*"))
                 + sorted(glob.glob("/dev/ttyUSB*")))
        return found[0] if found else None

    def _open(self):
        if self.ser is not None and self.ser.is_open:
            return
        if serial is None:
            raise RuntimeError("pyserial is not installed (pip install pyserial)")
        port = self._find_port()
        if not port:
            raise RuntimeError("no Arduino serial port found (is the USB cable plugged in?)")
        self.ser = serial.Serial(port, BAUD, timeout=0.5)
        # Opening the port resets an Uno; wait for its READY line.
        deadline = time.monotonic() + 6
        while time.monotonic() < deadline:
            line = self.ser.readline().decode("ascii", "ignore").strip()
            if line == "READY":
                break
        self.ser.reset_input_buffer()
        print(f"[ARDUINO]  connected on {port}", flush=True)

    def _close(self):
        try:
            if self.ser:
                self.ser.close()
        except Exception:
            pass
        self.ser = None

    def command(self, cmd, expect, timeout):
        """Send one line, wait for a reply line starting with `expect`. Returns the reply."""
        if not self.enabled:
            return expect  # simulated
        with self.io:
            try:
                self._open()
                self.ser.reset_input_buffer()
                self.ser.write((cmd + "\n").encode("ascii"))
                deadline = time.monotonic() + timeout
                while time.monotonic() < deadline:
                    line = self.ser.readline().decode("ascii", "ignore").strip()
                    if line.startswith(expect) or line.startswith("FAIL") or line.startswith("ERR"):
                        self.last_error = ""
                        return line
                raise RuntimeError(f"no reply to {cmd!r} within {timeout}s")
            except Exception as exc:
                self.last_error = str(exc)
                self._close()
                print(f"[ARDUINO ERR] {exc}", flush=True)
                return None

    def dispense(self, rack):
        reply = self.command(f"DISPENSE:{rack}", "OK:", DISPENSE_REPLY_TIMEOUT)
        return reply == f"OK:{rack}" or (reply is not None and not self.enabled)



arduino = Arduino()


# -------------------------------------------------------------------- CORS
@app.after_request
def allow_cors(resp):
    resp.headers["Access-Control-Allow-Origin"] = "*"
    resp.headers["Access-Control-Allow-Headers"] = "Content-Type, X-Kiosk-Key"
    resp.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
    return resp


@app.route("/api/<path:_>", methods=["OPTIONS"])
def api_preflight(_):
    return ("", 204)


# ------------------------------------------------------------------ health
@app.get("/api/health")
def health():
    with lock:
        pending_count = sum(1 for v in codes.values() if v.get("status") == "pending")
        total_count = len(codes)
    return jsonify(
        ok=True,
        service="atm-mayo-pi",
        hostname=socket.gethostname(),
        ip=get_local_ip(),
        port=PORT,
        pendingCodes=pending_count,
        totalCodes=total_count,
        kioskReady=os.path.isfile(os.path.join(resolve_dist_dir(), "index.html")),
        keyConfigured=bool(API_KEY),
        hardware=HARDWARE_MODE,
        arduinoError=arduino.last_error,
        racksLoaded=sum(1 for r in racks.values() if r),
    )


# ------------------------------------- Web/mobile app side: register codes
@app.post("/api/codes")
def create_code():
    denied = require_app_key()
    if denied:
        return denied
    b = read_body()
    kind = str(b.get("type", "test_kit")).strip().lower()
    if kind not in VALID_TYPES:
        return jsonify(success=False, reason="bad_type",
                       message="type must be test_kit or medication"), 400

    code = str(b.get("code") or "").strip()
    if code and not is_valid_code(code):
        return jsonify(success=False, reason="bad_code",
                       message="code must be exactly 6 digits"), 400

    if code == ADMIN_ID:
        return jsonify(success=False, reason="bad_code", message="That code is reserved."), 400

    with lock:
        if code and code in codes and codes[code].get("status") in ("pending", "dispensing"):
            return jsonify(success=False, reason="code_in_use",
                           message="That code is already registered."), 409
        rack, why = find_rack_for_new_code(b)
        if rack is None:
            return jsonify(success=False, reason="out_of_stock", message=why), 409
        kind = racks[rack]["type"]  # the rack decides test kit vs treatment
        if not code:
            code = new_code()
        codes[code] = build_entry(b, kind, rack)
        save_codes_to_disk()
        rx = codes[code]

    print(f"[NEW]      {code}  rack {rack}  {rx['itemName']}  ({rx['patientName']})", flush=True)
    return jsonify(success=True, code=code, type=kind, rack=rack, itemName=rx["itemName"])


@app.post("/api/codes/sync")
def sync_codes():
    denied = require_app_key()
    if denied:
        return denied
    b = read_body()
    items = b.get("codes")
    if not isinstance(items, list):
        return jsonify(success=False, message="codes must be a list"), 400

    synced = 0
    with lock:
        for entry in items:
            if not isinstance(entry, dict):
                continue
            code = str(entry.get("code") or "").strip()
            kind = str(entry.get("type", "medication")).strip().lower()
            if not is_valid_code(code) or code == ADMIN_ID:
                continue
            if code in codes and codes[code].get("status") in ("dispensed", "dispensing"):
                continue
            if code in codes and codes[code].get("status") == "pending":
                synced += 1  # already registered: keep original createdAt/expiry
                continue
            rack, _why = find_rack_for_new_code(entry)
            if rack is None:
                continue  # item not loaded / out of stock: not registered
            codes[code] = build_entry(entry, racks[rack]["type"], rack)
            synced += 1
        if synced:
            save_codes_to_disk()

    print(f"[SYNC]     Synced {synced} code(s) from app", flush=True)
    return jsonify(success=True, synced=synced)


@app.get("/api/codes")
def list_codes():
    denied = require_app_key()
    if denied:
        return denied
    with lock:
        return jsonify(codes)


# --------------------------------------------- Touchscreen side: check + dispense
def check_code(code, kind):
    """Shared by /api/validate and /api/dispense. Call with `lock` held.

    Returns (rx, None) when the code may be redeemed, else (None, (json, http_status)).
    """
    wait = locked_out_seconds()
    if wait:
        return None, (dict(success=False, reason="rate_limited",
                           message=f"Too many wrong codes. Try again in {wait // 60 + 1} min."), 429)
    if not is_valid_code(code) or kind not in VALID_TYPES:
        return None, (dict(success=False, reason="missing_parameters",
                           message="A 6-digit code and a pickup type are required."), 400)

    rx = codes.get(code)
    if not rx:
        misses.append(time.monotonic())
        print(f"[REJECT]   {code}  not found", flush=True)
        return None, (dict(success=False, reason="not_found", message="Invalid or expired code."), 200)
    if rx.get("status") == "dispensed":
        misses.append(time.monotonic())
        print(f"[REJECT]   {code}  already dispensed", flush=True)
        return None, (dict(success=False, reason="already_dispensed",
                           message="This prescription has already been dispensed."), 200)
    if rx.get("status") == "dispensing":
        return None, (dict(success=False, reason="busy", message="Dispensing in progress."), 200)
    if is_expired(rx):
        misses.append(time.monotonic())
        print(f"[REJECT]   {code}  expired", flush=True)
        return None, (dict(success=False, reason="not_found", message="Invalid or expired code."), 200)
    if rx.get("type") != kind:
        print(f"[REJECT]   {code}  is {rx['type']}, kiosk picked {kind}", flush=True)
        return None, (dict(success=False, reason="wrong_type", actualType=rx["type"],
                           selectedType=kind,
                           message="This code is for a different pickup type."), 200)
    if current_rack_of(rx) is None:
        print(f"[NO RACK]  {code}  '{rx.get('itemName')}' is no longer loaded in rack {rx.get('rack')}", flush=True)
        return None, (dict(success=False, reason="not_stocked",
                           message="This item is not stocked in this machine. Please see staff."), 200)
    return rx, None


def item_payload(code, rx):
    return {
        "success": True,
        "itemName": rx["itemName"],
        "prescriptionId": code,
        "patientId": rx.get("patientId"),
        "patientName": rx.get("patientName") or "Verified Patient",
        "dosage": rx.get("dosage") or "Follow prescribed healthcare provider instructions.",
        "instructions": rx.get("instructions") or [],
        "predictedDisease": rx.get("predictedDisease") or "",
        "prescriber": rx.get("prescriber") or "Mayo AI / Care Team",
    }


@app.post("/api/validate")
def validate():
    """Check a code WITHOUT using it up. The patient then confirms, and /api/dispense runs."""
    denied = require_kiosk()
    if denied:
        return denied
    b = read_body()
    code = str(b.get("code", "")).strip()
    kind = str(b.get("type", "")).strip().lower()
    if code == ADMIN_ID:
        if not from_this_machine():
            return jsonify(success=False, reason="not_found", message="Invalid or expired code."), 200
        token = secrets.token_hex(16)
        admin_sessions[token] = time.monotonic() + ADMIN_SESSION_SECS
        print("[ADMIN]    service mode opened", flush=True)
        return jsonify(success=False, reason="admin", adminToken=token)
    with lock:
        rx, err = check_code(code, kind)
        if err:
            return jsonify(err[0]), err[1]
        payload = item_payload(code, rx)
    print(f"[VALID]    {code}  {payload['itemName']}  ({payload['patientName']})", flush=True)
    return jsonify(payload)


@app.post("/api/dispense")
def dispense():
    """Redeem a code: spin that rack's servo until its limit switch trips."""
    denied = require_kiosk()
    if denied:
        return denied
    b = read_body()
    code = str(b.get("code", "")).strip()
    kind = str(b.get("type", "")).strip().lower()

    with lock:
        rx, err = check_code(code, kind)
        if err:
            return jsonify(err[0]), err[1]
        rx["status"] = "dispensing"  # blocks double-taps and second terminals
        save_codes_to_disk()
        payload = item_payload(code, rx)

    with lock:
        rack = current_rack_of(rx)
    print(f"[DISPENSE] {code}  rack {rack}  {payload['itemName']}", flush=True)
    ok = arduino.dispense(rack)

    with lock:
        if ok:
            rx["status"] = "dispensed"
            rx["dispensedAt"] = now()
            if racks[rack]:
                racks[rack]["count"] = max(0, racks[rack]["count"] - 1)
                save_inventory()
        else:
            rx["status"] = "pending"  # nothing came out: the patient keeps their code
        save_codes_to_disk()

    if not ok:
        print(f"[JAM]      {code}  rack {rack} did not reach the limit switch", flush=True)
        return jsonify(success=False, reason="jam", rack=rack,
                       message="The machine could not dispense. Your code was not used."), 200
    return jsonify(payload)


# --------------------------------------------------- Inventory (what the app may prescribe)
@app.get("/api/inventory")
def inventory():
    denied = require_app_key()
    if denied:
        return denied
    with lock:
        views = [rack_view(n) for n in racks]
    items = [{"name": v["name"], "type": v["type"], "available": v["available"], "rack": v["rack"]}
             for v in views if v["loaded"] and v["available"] > 0]
    return jsonify(success=True, racks=views, items=items)


# ------------------------------------------------------------ Service mode (kiosk only)
@app.get("/api/admin/racks")
def admin_racks():
    denied = require_admin()
    if denied:
        return denied
    with lock:
        return jsonify(success=True, racks=[rack_view(n) for n in racks])


@app.post("/api/admin/load")
def admin_load():
    """Set what is in a rack: name, type, how many. Used for first load and for restocking."""
    denied = require_admin()
    if denied:
        return denied
    b = read_body()
    n = parse_rack(b.get("rack"))
    name = " ".join(str(b.get("name", "")).split())[:60]
    kind = str(b.get("type", "")).strip().lower()
    try:
        count = int(b.get("count"))
    except (TypeError, ValueError):
        count = -1
    if not n or not name or kind not in VALID_TYPES or not 0 <= count <= 999:
        return jsonify(success=False, message="Rack 1-4, a name, a type and a count (0-999) are required."), 400
    with lock:
        racks[n] = {"name": name, "type": kind, "count": count}
        save_inventory()
        view = rack_view(n)
    print(f"[ADMIN]    rack {n} = {count} x {name} ({kind})", flush=True)
    return jsonify(success=True, rack=view)


@app.post("/api/admin/unload")
def admin_unload():
    denied = require_admin()
    if denied:
        return denied
    n = parse_rack(read_body().get("rack"))
    if not n:
        return jsonify(success=False, message="Rack 1-4 required."), 400
    with lock:
        stranded = reserved(n)
        racks[n] = None
        save_inventory()
    print(f"[ADMIN]    rack {n} unloaded ({stranded} issued code(s) now unusable)", flush=True)
    return jsonify(success=True, rack=rack_view(n), strandedCodes=stranded)


@app.post("/api/admin/test")
def admin_test_spin():
    """Spin one rack once (does not change counts) to check servo + limit switch."""
    denied = require_admin()
    if denied:
        return denied
    n = parse_rack(read_body().get("rack"))
    if not n:
        return jsonify(success=False, message="Rack 1-4 required."), 400
    return jsonify(success=arduino.dispense(n), rack=n)


@app.post("/api/admin/logout")
def admin_logout():
    denied = require_admin()
    if denied:
        return denied
    admin_sessions.pop(request.headers.get("X-Admin-Token", ""), None)
    return jsonify(success=True)


# --------------------------------------------------------- Kiosk app (React)
@app.get("/", defaults={"path": ""})
@app.get("/<path:path>")
def kiosk(path):
    dist_dir = resolve_dist_dir()
    if path and os.path.isfile(os.path.join(dist_dir, path)):
        return send_from_directory(dist_dir, path)
    if os.path.isfile(os.path.join(dist_dir, "index.html")):
        return send_from_directory(dist_dir, "index.html")
    return ("Kiosk build not found. Run 'npm run build' in kiosk/ and copy dist/ next to server.py.", 404)


codes.update(load_codes_from_disk())
load_inventory()


if __name__ == "__main__":
    local_ip = get_local_ip()
    print(f"ATM Mayo Pi server listening on http://0.0.0.0:{PORT}", flush=True)
    print(f"Address for the web app:  http://{local_ip}:{PORT}", flush=True)
    print(f"Kiosk UI (on the Pi):     http://localhost:{PORT}", flush=True)
    print(f"Codes DB file: {CODES_DB_PATH} ({len(codes)} loaded)", flush=True)
    print(f"Hardware: {HARDWARE_MODE}   racks loaded: {sum(1 for r in racks.values() if r)}/4", flush=True)
    print(f"Service mode: type the admin ID on the kiosk keypad", flush=True)
    if not API_KEY:
        print("[WARN] ATM_API_KEY is not set: the app will be refused until you set it.", flush=True)
    app.run(host="0.0.0.0", port=PORT, threaded=True)
