import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/clinical_provider.dart';
import '../services/atm_pi_service.dart';
import '../theme/app_theme.dart';
import 'pill_button.dart';

/// Builds a list of pending 6-digit ticket payloads from [ClinicalProvider]
/// ready to sync to the Raspberry Pi server.
List<Map<String, dynamic>> collectPendingPiTickets(ClinicalProvider clinical) {
  final payloads = <Map<String, dynamic>>[];
  for (final t in clinical.testSuggestions) {
    final code = t.atmCode?.trim() ?? '';
    if (t.status == 'approved' && code.length == 6 && int.tryParse(code) != null) {
      final item = t.prescription ?? t.testType;
      final isKit = item.toLowerCase().contains('kit') || item.toLowerCase().contains('test');
      final patient = clinical.getPatientById(t.patientId);
      payloads.add({
        'code': code,
        'type': isKit ? 'test_kit' : 'medication',
        'itemName': item,
        'patientId': t.patientId,
        'patientName': patient?.name ?? 'Verified Patient',
        'dosage': t.approvalNotes ?? 'Follow prescribed healthcare provider instructions.',
        'instructions': [
          if (t.approvalNotes != null && t.approvalNotes!.trim().isNotEmpty) t.approvalNotes!.trim(),
          'Collect item from the dispensing chute below.',
        ],
        'predictedDisease': t.testType.replaceFirst('AI Consult: ', ''),
      });
    }
  }
  return payloads;
}

Future<void> showAtmPiConnectionSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _AtmPiConnectionSheet(),
  );
}

class _AtmPiConnectionSheet extends StatefulWidget {
  const _AtmPiConnectionSheet();

  @override
  State<_AtmPiConnectionSheet> createState() => _AtmPiConnectionSheetState();
}

class _AtmPiConnectionSheetState extends State<_AtmPiConnectionSheet> {
  late TextEditingController _urlController;
  late TextEditingController _keyController;
  String? _statusMessage;
  bool _statusSuccess = false;

  @override
  void initState() {
    super.initState();
    final piService = Provider.of<AtmPiService>(context, listen: false);
    _urlController = TextEditingController(text: piService.baseUrl);
    _keyController = TextEditingController(text: piService.apiKey);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _connectAndSync() async {
    final piService = Provider.of<AtmPiService>(context, listen: false);
    final clinical = Provider.of<ClinicalProvider>(context, listen: false);

    await piService.setApiKey(_keyController.text);
    final result = await piService.testConnection(overrideUrl: _urlController.text);
    if (!mounted) return;
    _urlController.text = result.url;

    final keyProblem = result.connected ? await piService.checkApiKey() : null;
    if (!mounted) return;
    if (keyProblem != null) {
      setState(() {
        _statusSuccess = false;
        _statusMessage = keyProblem;
      });
      return;
    }

    if (result.connected) {
      await piService.refreshInventory();
      final pending = collectPendingPiTickets(clinical);
      final syncedCount = await piService.syncBatch(pending);
      if (!mounted) return;
      setState(() {
        _statusSuccess = true;
        _statusMessage =
            'Connected to ${result.hostname ?? "Raspberry Pi"} (${result.reportedIp ?? result.url}). '
            'Synced $syncedCount ticket(s). ATM has ${piService.inventory.length} item type(s) loaded.';
      });
    } else {
      setState(() {
        _statusSuccess = false;
        _statusMessage = result.error ?? 'Could not reach Raspberry Pi server.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final piService = Provider.of<AtmPiService>(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppTheme.textSecondary.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (piService.isConnected ? AppTheme.success : AppTheme.primary)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    piService.isConnected ? Icons.wifi_tethering : Icons.router_outlined,
                    color: piService.isConnected ? AppTheme.success : AppTheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Raspberry Pi ATM Connection",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        "Send generated 6-digit pickup codes to the local ATM machine",
                        style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              "Raspberry Pi Server URL or IP Address",
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                hintText: "e.g. 192.168.4.1 or http://192.168.1.50:5000",
                hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                prefixIcon: const Icon(Icons.link, color: AppTheme.primary),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _presetChip("Pi Hotspot (192.168.4.1)", "http://192.168.4.1:5000"),
                _presetChip("mDNS (atm-pi.local)", "http://atm-pi.local:5000"),
                _presetChip("Localhost (5000)", "http://localhost:5000"),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              "Access key (same value as ATM_API_KEY on the Pi)",
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _keyController,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.key, color: AppTheme.primary),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                ),
              ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_statusSuccess ? AppTheme.success : AppTheme.error)
                      .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _statusSuccess ? AppTheme.success : AppTheme.error,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _statusSuccess ? Icons.check_circle_outline : Icons.error_outline,
                      color: _statusSuccess ? AppTheme.success : AppTheme.error,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            PillButton(
              text: "Test Connection & Sync Codes",
              isLoading: piService.isChecking,
              onPressed: _connectAndSync,
            ),
            const SizedBox(height: 10),
            const Text(
              "Make sure your phone and the Raspberry Pi are on the same Wi-Fi or Pi hotspot, and `python3 server.py` is running on the Pi.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetChip(String label, String url) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      onPressed: () {
        setState(() {
          _urlController.text = url;
        });
      },
      backgroundColor: AppTheme.background,
      side: const BorderSide(color: AppTheme.border),
    );
  }
}

/// Compact AppBar status chip/button for opening the Raspberry Pi connection sheet.
class AtmPiStatusAction extends StatelessWidget {
  const AtmPiStatusAction({super.key});

  @override
  Widget build(BuildContext context) {
    final piService = Provider.of<AtmPiService>(context);
    final connected = piService.isConnected;
    final color = connected ? AppTheme.success : AppTheme.primary;

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: TextButton.icon(
        onPressed: () => showAtmPiConnectionSheet(context),
        icon: Icon(
          connected ? Icons.wifi_tethering : Icons.router_outlined,
          size: 18,
          color: color,
        ),
        label: Text(
          connected ? "Pi Live" : "ATM Pi",
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          backgroundColor: color.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
    );
  }
}
