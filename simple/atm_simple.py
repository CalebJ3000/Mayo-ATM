#!/usr/bin/env python3
"""
ATM Mayo - SIMPLE DEMO ATM (Raspberry Pi 4)

One file. Shows a touchscreen keypad. The patient types the 6-digit code from the app.

    first digit 1  -> rack 1  Fastep COVID-19 test
    first digit 2  -> rack 2  Oseltamivir phosphate capsules box
    first digit 3  -> rack 3  Flowflex COVID-19 antigen home test
    first digit 4  -> rack 4  Prescription bottle (treatment)
    anything else  -> rejected

The rack's servo spins (Arduino) until its limit switch trips. No network link to the app is needed:
the code shown in the app is simply typed on the ATM.  DEMO ONLY: any code that starts with 1-4 works.

Run:  python3 atm_simple.py          Open: http://localhost:5000
Set ATM_HARDWARE=off to try the screen without an Arduino.
"""
import glob
import os
import threading
import time

from flask import Flask, jsonify, request

try:
    import serial  # python3-serial
except ImportError:
    serial = None

PORT = int(os.environ.get("ATM_PORT", "5000"))
HARDWARE = os.environ.get("ATM_HARDWARE", "arduino").lower()
SERIAL_PORT = os.environ.get("ATM_SERIAL_PORT", "")
REPLY_TIMEOUT = 20  # Arduino gives up after 15 s

ITEMS = {
    1: "Fastep COVID-19 Test",
    2: "Oseltamivir Phosphate Capsules",
    3: "Flowflex COVID-19 Antigen Home Test",
    4: "Prescription Bottle (Treatment)",
}

app = Flask(__name__)
busy = threading.Lock()
_ser = None


def arduino_dispense(rack):
    """Spin one rack until its limit switch trips. True = item pushed out."""
    global _ser
    if HARDWARE == "off":
        time.sleep(2)
        return True
    try:
        if _ser is None or not _ser.is_open:
            if serial is None:
                raise RuntimeError("python3-serial is not installed")
            port = SERIAL_PORT or next(iter(sorted(glob.glob("/dev/serial/by-id/*") + glob.glob("/dev/ttyACM*") + glob.glob("/dev/ttyUSB*"))), None)
            if not port:
                raise RuntimeError("Arduino USB cable not found")
            _ser = serial.Serial(port, 9600, timeout=0.5)
            t0 = time.time()
            while time.time() - t0 < 6 and _ser.readline().decode("ascii", "ignore").strip() != "READY":
                pass
            print(f"[ARDUINO] connected on {port}", flush=True)
        _ser.reset_input_buffer()
        _ser.write(f"DISPENSE:{rack}\n".encode())
        t0 = time.time()
        while time.time() - t0 < REPLY_TIMEOUT:
            line = _ser.readline().decode("ascii", "ignore").strip()
            if line == f"OK:{rack}":
                return True
            if line.startswith(("FAIL", "ERR")):
                return False
        return False
    except Exception as exc:
        print(f"[ARDUINO ERROR] {exc}", flush=True)
        try:
            if _ser:
                _ser.close()
        except Exception:
            pass
        _ser = None
        return False


@app.post("/api/code")
def code():
    entered = str((request.get_json(silent=True) or {}).get("code", "")).strip()
    ok_format = len(entered) == 6 and all(c in "0123456789" for c in entered)
    if not ok_format or entered[0] not in "1234":
        print(f"[REJECT]   {entered!r}", flush=True)
        return jsonify(ok=False, reason="invalid", message="That code is not valid. Please check your app and try again.")
    rack = int(entered[0])
    if not busy.acquire(blocking=False):
        return jsonify(ok=False, reason="busy", message="The machine is busy. Please wait.")
    try:
        print(f"[DISPENSE] {entered} -> rack {rack}: {ITEMS[rack]}", flush=True)
        if arduino_dispense(rack):
            return jsonify(ok=True, rack=rack, item=ITEMS[rack])
        print(f"[JAM]      rack {rack} did not trip its limit switch", flush=True)
        return jsonify(ok=False, reason="jam", message="Sorry, the machine could not dispense. Please see staff.")
    finally:
        busy.release()


@app.get("/health")
def health():
    return jsonify(ok=True, hardware=HARDWARE)


PAGE = """<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,user-scalable=no">
<title>ATM Mayo</title>
<style>
*{box-sizing:border-box;-webkit-user-select:none;user-select:none;-webkit-tap-highlight-color:transparent}
html,body{margin:0;height:100%;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#fff;color:#14213d;overflow:hidden}
#app{height:100%;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2vh;padding:2vh 3vw}
h1{margin:0;font-size:clamp(26px,5vh,54px);text-align:center}
p{margin:0;font-size:clamp(16px,2.8vh,28px);color:#5b6178;text-align:center;min-height:1.4em}
#boxes{display:flex;gap:1.2vw}
.box{width:clamp(44px,8vh,84px);height:clamp(56px,10vh,104px);border:3px solid #cfd6e4;border-radius:14px;display:flex;align-items:center;justify-content:center;font-size:clamp(28px,6vh,60px);font-weight:800}
.box.on{border-color:#1D5EE0}
#msg{font-weight:700;color:#14213d}
#msg.err{color:#c62828}#msg.ok{color:#1b873f}
#pad{display:grid;grid-template-columns:repeat(3,1fr);gap:1.4vh 1.4vw;width:min(92vw,52vh)}
button{font:inherit;font-size:clamp(26px,5vh,52px);font-weight:800;height:clamp(60px,9.5vh,100px);border-radius:18px;border:3px solid #cfd6e4;background:#fff;color:#14213d}
button:active{background:#e8f0ff;border-color:#1D5EE0}
button.fn{font-size:clamp(16px,2.8vh,28px);background:#f3f5f9}
#shake{animation:sh .4s}
@keyframes sh{20%{transform:translateX(-12px)}40%{transform:translateX(12px)}60%{transform:translateX(-8px)}80%{transform:translateX(8px)}}
.spin{width:8vh;height:8vh;border:8px solid #cfd6e4;border-top-color:#1D5EE0;border-radius:50%;animation:r 1s linear infinite}
@keyframes r{to{transform:rotate(360deg)}}
.hide{display:none!important}
</style></head><body><div id="app">
<h1 id="title">Enter your 6-digit pickup code</h1>
<p id="sub">Use the code shown in the ATM Mayo app</p>
<div id="shake"><div id="boxes"></div></div>
<p id="msg"></p>
<div id="busy" class="spin hide"></div>
<div id="pad"></div>
</div>
<script>
let code="", locked=false;
const boxes=document.getElementById("boxes"), pad=document.getElementById("pad");
const $=id=>document.getElementById(id);
for(let i=0;i<6;i++){const d=document.createElement("div");d.className="box";boxes.appendChild(d)}
["1","2","3","4","5","6","7","8","9","Clear","0","\\u232B"].forEach(k=>{
  const b=document.createElement("button");b.textContent=k;
  if(k==="Clear"||k==="\\u232B")b.className="fn";
  b.onclick=()=>press(k);pad.appendChild(b)});
function draw(){[...boxes.children].forEach((b,i)=>{b.textContent=code[i]?"\\u2022":"";b.className="box"+(i===code.length?" on":"")})}
function press(k){
  if(locked)return;
  if(k==="Clear")code="";
  else if(k==="\\u232B")code=code.slice(0,-1);
  else if(code.length<6)code+=k;
  $("msg").textContent="";$("msg").className="";draw();
  if(code.length===6)submit();
}
document.addEventListener("keydown",e=>{
  if(/^[0-9]$/.test(e.key))press(e.key);
  else if(e.key==="Backspace")press("\\u232B");
});
document.addEventListener("contextmenu",e=>e.preventDefault());
function reset(){code="";locked=false;$("title").textContent="Enter your 6-digit pickup code";
  $("sub").textContent="Use the code shown in the ATM Mayo app";$("msg").textContent="";$("msg").className="";
  $("pad").classList.remove("hide");$("boxes").parentElement.classList.remove("hide");$("busy").classList.add("hide");draw()}
async function submit(){
  locked=true;$("pad").classList.add("hide");$("busy").classList.remove("hide");
  $("title").textContent="Dispensing...";$("sub").textContent="Please wait";
  let r;
  try{r=await (await fetch("/api/code",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({code})})).json()}
  catch(e){r={ok:false,message:"The machine is not responding. Please see staff."}}
  $("busy").classList.add("hide");
  if(r.ok){
    $("boxes").parentElement.classList.add("hide");
    $("title").textContent="Please collect your item below";
    $("sub").textContent=r.item;$("msg").textContent="Dispensed. Thank you!";$("msg").className="ok";
    setTimeout(reset,9000);
  }else{
    $("title").textContent="Code not accepted";$("sub").textContent="";
    $("msg").textContent=r.message||"Please try again.";$("msg").className="err";
    const s=$("shake");s.style.animation="none";void s.offsetWidth;s.style.animation="";s.id="shake";
    setTimeout(reset,4000);
  }
}
draw();
</script></body></html>"""


@app.get("/")
def index():
    return PAGE


if __name__ == "__main__":
    print(f"ATM Mayo simple demo on http://localhost:{PORT}  (hardware: {HARDWARE})", flush=True)
    app.run(host="0.0.0.0", port=PORT, threaded=True)
