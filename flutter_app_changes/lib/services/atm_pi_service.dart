import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class PiConnectionResult {
  final bool connected;
  final String url;
  final String? hostname;
  final String? reportedIp;
  final int pendingCodes;
  final bool kioskReady;
  final String? error;

  const PiConnectionResult({
    required this.connected,
    required this.url,
    this.hostname,
    this.reportedIp,
    this.pendingCodes = 0,
    this.kioskReady = false,
    this.error,
  });
}

/// One thing the ATM currently has loaded and can dispense (set by staff in kiosk service mode).
class PiInventoryItem {
  final String name;
  final String type; // 'test_kit' | 'medication'
  final int available;
  final int rack;

  const PiInventoryItem({
    required this.name,
    required this.type,
    required this.available,
    required this.rack,
  });
}

class PiCodeSyncResult {
  final bool synced;
  final String code;
  final String? error;

  const PiCodeSyncResult({
    required this.synced,
    required this.code,
    this.error,
  });
}

/// Manages the local Wi-Fi / hotspot connection between the mobile app and the
/// Raspberry Pi ATM server (`server.py` on port 5000).
class AtmPiService extends ChangeNotifier {
  static const String _prefsKey = 'atm_pi_base_url';
  static const String _apiKeyPrefsKey = 'atm_pi_api_key';
  static const String defaultUrl = 'http://192.168.4.1:5000';

  final http.Client _client;
  String _baseUrl = defaultUrl;
  String _apiKey = '';
  bool _isConnected = false;
  bool _isChecking = false;
  String? _lastError;
  String? _piHostname;
  String? _piReportedIp;
  int _piPendingCodes = 0;
  final Set<String> _syncedCodes = {};
  List<PiInventoryItem> _inventory = [];
  bool _inventoryLoaded = false;

  AtmPiService({http.Client? client, String? initialUrl})
      : _client = client ?? http.Client() {
    if (initialUrl != null && initialUrl.trim().isNotEmpty) {
      _baseUrl = normalizeUrl(initialUrl);
    }
  }

  String get baseUrl => _baseUrl;
  String get apiKey => _apiKey;

  /// Headers for endpoints that register codes. Must match ATM_API_KEY on the Pi.
  Map<String, String> get _jsonHeaders => {
        'Content-Type': 'application/json',
        'X-Kiosk-Key': _apiKey,
      };
  bool get isConnected => _isConnected;
  bool get isChecking => _isChecking;
  String? get lastError => _lastError;
  List<PiInventoryItem> get inventory => _inventory;

  /// True once the ATM has told us what it has loaded (even if that list is empty).
  bool get inventoryLoaded => _inventoryLoaded;

  /// Lines for the AI prompt: only what the ATM can actually dispense right now.
  List<String> get inventoryPromptList => _inventory
      .map((i) => '${i.name} (${i.type == 'test_kit' ? 'test kit' : 'treatment'}, ${i.available} in stock)')
      .toList();

  static String _norm(String s) => s.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');

  /// Maps an AI-written item name to the exact name loaded on the ATM
  /// (drops a trailing "(... in stock)" and ignores case). Returns [raw] if nothing matches.
  String resolveItemName(String raw) {
    final cleaned = _norm(raw.replaceAll(RegExp(r'\s*\([^)]*in stock\)\s*$'), ''));
    for (final i in _inventory) {
      if (_norm(i.name) == cleaned) return i.name;
    }
    return raw;
  }

  /// Asks the ATM what is loaded. Needs the access key. Keeps the old list if the Pi is unreachable.
  Future<bool> refreshInventory() async {
    try {
      final resp = await _client
          .get(Uri.parse('$_baseUrl/api/inventory'), headers: _jsonHeaders)
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode != 200) return false;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final items = (data['items'] as List? ?? []).whereType<Map>().map((m) => PiInventoryItem(
            name: m['name'].toString(),
            type: m['type'].toString(),
            available: (m['available'] as num?)?.toInt() ?? 0,
            rack: (m['rack'] as num?)?.toInt() ?? 0,
          ));
      _inventory = items.toList();
      _inventoryLoaded = true;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('AtmPiService refreshInventory skipped: $e');
      return false;
    }
  }
  String? get piHostname => _piHostname;
  String? get piReportedIp => _piReportedIp;
  int get piPendingCodes => _piPendingCodes;

  bool isCodeSynced(String? code) => code != null && _syncedCodes.contains(code);

  /// Normalizes user-entered Pi addresses like `192.168.1.42` or `atm-pi.local`
  /// into `http://192.168.1.42:5000`.
  static String normalizeUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultUrl;
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && !parsed.hasPort && parsed.scheme == 'http') {
      return parsed.replace(port: 5000).toString();
    }
    return trimmed;
  }

  Future<void> loadSavedUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _baseUrl = normalizeUrl(saved);
      }
      _apiKey = prefs.getString(_apiKeyPrefsKey) ?? '';
      notifyListeners();
    } catch (e) {
      debugPrint('AtmPiService loadSavedUrl skipped: $e');
    }
  }

  Future<void> setBaseUrl(String rawUrl) async {
    final normalized = normalizeUrl(rawUrl);
    _baseUrl = normalized;
    _isConnected = false;
    _lastError = null;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, normalized);
    } catch (e) {
      debugPrint('AtmPiService save url skipped: $e');
    }
  }

  Future<void> setApiKey(String key) async {
    _apiKey = key.trim();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_apiKeyPrefsKey, _apiKey);
    } catch (e) {
      debugPrint('AtmPiService save key skipped: $e');
    }
  }

  /// Returns null if the Pi accepts our key, otherwise a message to show the user.
  Future<String?> checkApiKey() async {
    try {
      final resp = await _client
          .get(Uri.parse('$_baseUrl/api/codes'), headers: _jsonHeaders)
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) return null;
      if (resp.statusCode == 401) return 'The Pi rejected the access key. It must match ATM_API_KEY on the Pi.';
      if (resp.statusCode == 503) return 'ATM_API_KEY is not set on the Pi. Start server.py with it.';
      return 'Unexpected response from the Pi (HTTP ${resp.statusCode}).';
    } catch (e) {
      return 'Could not check the access key: $e';
    }
  }

  Future<PiConnectionResult> testConnection({String? overrideUrl}) async {
    if (overrideUrl != null && overrideUrl.trim().isNotEmpty) {
      await setBaseUrl(overrideUrl);
    }

    _isChecking = true;
    _lastError = null;
    notifyListeners();

    try {
      final uri = Uri.parse('$_baseUrl/api/health');
      final resp = await _client.get(uri).timeout(const Duration(seconds: 4));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (data['ok'] == true) {
          _isConnected = true;
          _piHostname = data['hostname']?.toString();
          _piReportedIp = data['ip']?.toString();
          _piPendingCodes = (data['pendingCodes'] as num?)?.toInt() ?? 0;
          _lastError = null;
          _isChecking = false;
          notifyListeners();
          return PiConnectionResult(
            connected: true,
            url: _baseUrl,
            hostname: _piHostname,
            reportedIp: _piReportedIp,
            pendingCodes: _piPendingCodes,
            kioskReady: data['kioskReady'] == true,
          );
        }
      }

      _isConnected = false;
      _lastError = 'Unexpected response from ATM Pi (HTTP ${resp.statusCode}).';
    } catch (e) {
      _isConnected = false;
      _lastError = 'Could not reach ATM Pi at $_baseUrl ($e)';
    }

    _isChecking = false;
    notifyListeners();
    return PiConnectionResult(
      connected: false,
      url: _baseUrl,
      error: _lastError,
    );
  }

  /// Registers a 6-digit pickup code directly on the Raspberry Pi ATM server.
  Future<PiCodeSyncResult> pushPickupCode({
    required String code,
    required String type,
    required String itemName,
    String? patientId,
    String? patientName,
    String? dosage,
    List<String>? instructions,
    String? predictedDisease,
    String? prescriber,
  }) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/codes');
      final resp = await _client
          .post(
            uri,
            headers: _jsonHeaders,
            body: jsonEncode({
              'code': code,
              'type': type,
              'itemName': itemName,
              'patientId': patientId,
              'patientName': patientName,
              'dosage': dosage,
              'instructions': instructions ?? [],
              'predictedDisease': predictedDisease ?? '',
              'prescriber': prescriber ?? 'Mayo AI / Care Team',
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          _isConnected = true;
          _lastError = null;
          _syncedCodes.add(code);
          notifyListeners();
          return PiCodeSyncResult(synced: true, code: code);
        }
        final msg = data['message']?.toString() ?? 'Pi rejected pickup code.';
        _lastError = msg;
        notifyListeners();
        return PiCodeSyncResult(synced: false, code: code, error: msg);
      }

      String piMessage = '';
      try {
        piMessage = (jsonDecode(resp.body) as Map<String, dynamic>)['message']?.toString() ?? '';
      } catch (_) {}
      final err = resp.statusCode == 401
          ? 'The Pi rejected the access key. Check it in the ATM Pi settings.'
          : (piMessage.isNotEmpty ? piMessage : 'Pi server returned HTTP ${resp.statusCode}');
      _isConnected = resp.statusCode == 401 || resp.statusCode == 409;
      _lastError = err;
      notifyListeners();
      return PiCodeSyncResult(synced: false, code: code, error: err);
    } catch (e) {
      final err = 'Pi unreachable at $_baseUrl: $e';
      _isConnected = false;
      _lastError = err;
      notifyListeners();
      return PiCodeSyncResult(synced: false, code: code, error: err);
    }
  }

  /// Batch-syncs all pending 6-digit codes stored locally in the mobile app to the Pi.
  Future<int> syncBatch(List<Map<String, dynamic>> codeEntries) async {
    if (codeEntries.isEmpty) return 0;
    try {
      final uri = Uri.parse('$_baseUrl/api/codes/sync');
      final resp = await _client
          .post(
            uri,
            headers: _jsonHeaders,
            body: jsonEncode({'codes': codeEntries}),
          )
          .timeout(const Duration(seconds: 5));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          _isConnected = true;
          _lastError = null;
          for (final entry in codeEntries) {
            final c = entry['code']?.toString();
            if (c != null) _syncedCodes.add(c);
          }
          notifyListeners();
          return (data['synced'] as num?)?.toInt() ?? codeEntries.length;
        }
      }
    } catch (e) {
      debugPrint('AtmPiService batch sync error: $e');
    }
    return 0;
  }

  /// Validates a 6-digit code directly against the Raspberry Pi server.
  Future<Map<String, dynamic>?> validateCodeOnPi({
    required String code,
    required String type,
  }) async {
    try {
      final uri = Uri.parse('$_baseUrl/api/validate');
      final resp = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'code': code.trim(), 'type': type.trim().toLowerCase()}),
          )
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200 || resp.statusCode == 400) {
        return jsonDecode(resp.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('AtmPiService validateCodeOnPi error: $e');
    }
    return null;
  }
}
