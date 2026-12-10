#!/usr/bin/env python3
"""
Patch your ORIGINAL atm_mayo Flutter app for the simple demo.  Usage:

    python3 apply_app_patch.py /path/to/atm_mayo

What it does (your Gemini key and everything else are left alone):
  1. Codes now start with the rack digit: 1 Fastep test, 2 Oseltamivir, 3 Flowflex test, 4 bottle.
  2. The app only knows the ATM's 4 items, and the AI follows the two-stage protocol
     (stage 1: prescribe a test, stage 2: read the test result and prescribe treatment).
  3. Turns off the Raspberry Pi network push (the code is simply typed on the ATM).
"""
import os
import sys

if len(sys.argv) != 2 or not os.path.isdir(os.path.join(sys.argv[1], "lib")):
    sys.exit("Usage: python3 apply_app_patch.py /path/to/atm_mayo   (the folder that contains lib/)")
LIB = os.path.join(sys.argv[1], "lib")


def edit(rel, pairs):
    path = os.path.join(LIB, rel)
    text = open(path, encoding="utf-8").read()
    if "demoCodeFor" in text or "DEMO MACHINE" in text or "demoNoNetwork" in text or "Fastep" in text:
        print(f"skip   {rel} (already patched)")
        return
    for old, new in pairs:
        if text.count(old) != 1:
            sys.exit(f"STOP: could not find the expected text in {rel}.\n"
                     f"Use a fresh copy of the ORIGINAL atm_mayo (do not apply other changes first).\n"
                     f"Missing: {old[:70]!r}")
        text = text.replace(old, new)
    open(path, "w", encoding="utf-8").write(text)
    print(f"patched {rel}")


DEMO_CODE = """import 'dart:math';

/// Demo ATM rule: the FIRST digit of the pickup code picks the rack.
///   1 = Fastep COVID-19 Test            2 = Oseltamivir Phosphate Capsules
///   3 = Flowflex COVID-19 Antigen Test  4 = Prescription Bottle (treatment)
String demoCodeFor(String itemName, bool isKit) {
  final n = itemName.toLowerCase();
  int rack;
  if (n.contains('fastep')) {
    rack = 1;
  } else if (n.contains('oseltamivir')) {
    rack = 2;
  } else if (n.contains('flowflex')) {
    rack = 3;
  } else if (n.contains('bottle')) {
    rack = 4;
  } else {
    rack = isKit ? 1 : 4; // any other test -> rack 1, any other treatment -> rack 4
  }
  final rnd = Random.secure();
  final rest = List.generate(5, (_) => rnd.nextInt(10)).join();
  return '$rack$rest';
}
"""
open(os.path.join(LIB, "services", "demo_code.dart"), "w", encoding="utf-8").write(DEMO_CODE)
print("created services/demo_code.dart")

IMPORT_OLD = "import '../services/atm_pi_service.dart';\n"
IMPORT_NEW = IMPORT_OLD + "import '../services/demo_code.dart';\n"
CODE_OLD = "final code = await _generateUniqueDispenseCode();"
CODE_NEW = "final code = demoCodeFor(itemName, isKit);"

edit("screens/chat_screen.dart", [(IMPORT_OLD, IMPORT_NEW), (CODE_OLD, CODE_NEW)])

edit("screens/nurse_patient_detail_screen.dart", [
    (IMPORT_OLD, IMPORT_NEW),
    (CODE_OLD, CODE_NEW),
    ("""    'COVID-19 Rapid Test Kit',
    'Influenza Test Kit',
    'Strep Throat Test Kit',
    'Amoxicillin 250mg Capsule',
    'Paracetamol 500mg Tablet',
    'Cough Syrup (Guaifenesin)',
  ];""", """    'Fastep COVID-19 Test',
    'Oseltamivir Phosphate Capsules',
    'Flowflex COVID-19 Antigen Home Test',
    'Prescription Bottle (Treatment)',
  ];"""),
])

edit("providers/clinical_provider.dart", [(
    """    InventoryItem(name: 'COVID-19 Rapid Test Kit', quantity: 15),
    InventoryItem(name: 'Influenza Test Kit', quantity: 8),
    InventoryItem(name: 'Strep Throat Test Kit', quantity: 12),
    InventoryItem(name: 'Amoxicillin 250mg Capsule', quantity: 30),
    InventoryItem(name: 'Paracetamol 500mg Tablet', quantity: 50),
    InventoryItem(name: 'Cough Syrup (Guaifenesin)', quantity: 20),
""", """    InventoryItem(name: 'Fastep COVID-19 Test', quantity: 20),
    InventoryItem(name: 'Oseltamivir Phosphate Capsules', quantity: 20),
    InventoryItem(name: 'Flowflex COVID-19 Antigen Home Test', quantity: 20),
    InventoryItem(name: 'Prescription Bottle (Treatment)', quantity: 20),
""")])

edit("services/atm_pi_service.dart", [
    ("  static const String defaultUrl = 'http://192.168.4.1:5000';\n",
     "  static const String defaultUrl = 'http://192.168.4.1:5000';\n"
     "  /// Demo: the code is typed on the ATM, so nothing is sent over the network.\n"
     "  static const bool demoNoNetwork = true;\n"),
    ("""  }) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/codes');""", """  }) async {
    if (demoNoNetwork) {
      _syncedCodes.add(code);
      notifyListeners();
      return PiCodeSyncResult(synced: true, code: code);
    }
    try {
      final uri = Uri.parse('$_baseUrl/api/codes');"""),
])

GEMINI_START = "   - ATM FORMULARY MATCHING"
GEMINI_END = "   - Populate `dosage`"
path = os.path.join(LIB, "services", "gemini_clinical_service.dart")
g = open(path, encoding="utf-8").read()
if "DEMO MACHINE" in g:
    print("skip   services/gemini_clinical_service.dart (already patched)")
else:
    a, b = g.find(GEMINI_START), g.find(GEMINI_END)
    q = g.find("Set `quick_replies` to helpful post-diagnosis follow-ups")
    if a < 0 or b < a or q < 0:
        sys.exit("STOP: could not find the prompt in gemini_clinical_service.dart. Use the ORIGINAL file.")
    block = '''   - ATM FORMULARY MATCHING (DEMO MACHINE): this ATM stocks ONLY these 4 items. Use the EXACT name, never anything else, and never add "(N in stock)" to the name:
     1. "Fastep COVID-19 Test" (pickup_type = "test_kit")
     2. "Oseltamivir Phosphate Capsules" (pickup_type = "medication")
     3. "Flowflex COVID-19 Antigen Home Test" (pickup_type = "test_kit")
     4. "Prescription Bottle (Treatment)" (pickup_type = "medication")
   - TWO-STAGE PROTOCOL:
     STAGE 1 (the patient has NOT yet reported a test result): once symptoms are gathered, set stage = "diagnosis_ready" and prescribe a TEST: pickup_type = "test_kit" and medication_name = "Fastep COVID-19 Test" by default (use "Flowflex COVID-19 Antigen Home Test" if the patient asks for Flowflex). Set recommended_test to the same name. In instructions tell the patient to go to the ATM, enter the code, take the test, then come back to this chat and tell you the result. Set quick_replies to exactly ["My test is POSITIVE", "My test is NEGATIVE"].
     STAGE 2 (the patient reports a test result in the chat): interpret it (POSITIVE, NEGATIVE or unclear), set stage = "diagnosis_ready" and prescribe TREATMENT with pickup_type = "medication". If POSITIVE use "Oseltamivir Phosphate Capsules" (75 mg, 1 capsule twice daily for 5 days, with food). Otherwise use "Prescription Bottle (Treatment)" with supportive-care instructions. Do not prescribe another test in stage 2.
'''
    g = g[:a] + block + g[b:]
    open(path, "w", encoding="utf-8").write(g)
    print("patched services/gemini_clinical_service.dart")

print("\nDone. Now run:  cd", sys.argv[1], "&& flutter pub get && flutter run -d chrome --web-port 8080")
