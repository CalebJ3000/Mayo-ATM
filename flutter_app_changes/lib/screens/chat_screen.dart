import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../providers/onboarding_provider.dart';
import '../providers/role_provider.dart';
import '../providers/clinical_provider.dart';
import '../services/gemini_clinical_service.dart';
import '../services/atm_pi_service.dart';
import '../widgets/atm_pi_connection_sheet.dart';
import '../theme/app_theme.dart';
import '../widgets/pill_button.dart';

class ChatScreen extends StatefulWidget {
  final String? patientId;
  final String? patientName;

  const ChatScreen({
    super.key,
    this.patientId,
    this.patientName,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GeminiClinicalService _geminiService = GeminiClinicalService();

  bool _isInitializing = false;
  bool _isBotTyping = false;
  bool _hasHandledInitialFlow = false;
  bool _useLocalFallback = false;
  String? _aiErrorBanner;

  // Local fallback chat buffer used if Firestore is offline or denied by security rules.
  final List<Map<String, dynamic>> _localMessages = [];
  // Tracks generated ATM pickup codes per message key in this session.
  final Map<String, String> _generatedCodesByMsgKey = {};
  final Set<String> _generatingCodeKeys = {};

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  String _resolvePatientId(BuildContext context) {
    if (widget.patientId != null && widget.patientId!.isNotEmpty) {
      return widget.patientId!;
    }
    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    if (routeArgs is Map<String, dynamic> && routeArgs['patientId'] != null) {
      return routeArgs['patientId'] as String;
    }
    if (routeArgs is String && routeArgs.isNotEmpty) {
      return routeArgs;
    }
    final roleProvider = Provider.of<RoleProvider>(context, listen: false);
    final user = roleProvider.currentUser;
    if (user != null && user.role == 'patient') {
      return user.username;
    }
    return 'patient1';
  }

  String _resolvePatientName(BuildContext context, String patientId) {
    if (widget.patientName != null && widget.patientName!.isNotEmpty) {
      return widget.patientName!;
    }
    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    if (routeArgs is Map<String, dynamic> && routeArgs['patientName'] != null) {
      return routeArgs['patientName'] as String;
    }
    final clinicalProvider = Provider.of<ClinicalProvider>(context, listen: false);
    final patient = clinicalProvider.getPatientById(patientId);
    if (patient != null) return patient.name;

    final onboarding = Provider.of<OnboardingProvider>(context, listen: false);
    if (onboarding.fullName.trim().isNotEmpty) {
      return onboarding.fullName.trim();
    }

    final roleProvider = Provider.of<RoleProvider>(context, listen: false);
    if (roleProvider.currentUser?.username == patientId) {
      return roleProvider.currentUser?.displayName ?? 'John Doe';
    }
    return 'Patient ($patientId)';
  }

  bool _isFromSymptomCheck(BuildContext context) {
    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    return routeArgs is Map<String, dynamic> && routeArgs['fromSymptomCheck'] == true;
  }

  PatientClinicalContext _buildPatientContext(
    BuildContext context,
    String patientId,
    String patientName,
  ) {
    final onboarding = Provider.of<OnboardingProvider>(context, listen: false);
    final clinical = Provider.of<ClinicalProvider>(context, listen: false);
    final patient = clinical.getPatientById(patientId);

    String ageStr = 'Unknown';
    if (onboarding.dob != null) {
      final now = DateTime.now();
      var age = now.year - onboarding.dob!.year;
      if (now.month < onboarding.dob!.month ||
          (now.month == onboarding.dob!.month && now.day < onboarding.dob!.day)) {
        age--;
      }
      ageStr = '$age years';
    } else if (patient != null) {
      ageStr = '${patient.age} years';
    }

    final medHistory = onboarding.diagnoses.isNotEmpty
        ? onboarding.diagnoses.join(', ')
        : (patient?.medicalHistory ?? 'None reported');

    final surgHistory = onboarding.surgeries.isNotEmpty
        ? onboarding.surgeries.map((s) => '${s.name} (${s.side}, ${s.year})').join(', ')
        : (patient?.surgicalHistory ?? 'None reported');

    final currentMeds = onboarding.medications.isNotEmpty
        ? onboarding.medications.map((m) => '${m.name} (${m.dosage}, ${m.frequency})').join(', ')
        : (patient?.medications ?? 'None reported');

    // Prefer what the ATM itself says is loaded; fall back to the app's own list.
    final pi = Provider.of<AtmPiService>(context, listen: false);
    final inventory = pi.inventoryLoaded
        ? pi.inventoryPromptList
        : clinical.inventory
            .where((i) => i.quantity > 0)
            .map((i) => '${i.name} (${i.quantity} in stock)')
            .toList();

    return PatientClinicalContext(
      patientId: patientId,
      name: patientName,
      age: ageStr,
      gender: onboarding.gender.isNotEmpty ? onboarding.gender : 'Unspecified',
      medicalHistory: medHistory,
      surgicalHistory: surgHistory,
      currentMedications: currentMeds,
      mainComplaint: onboarding.mainComplaint,
      duration: onboarding.duration,
      additionalSymptoms: onboarding.additionalSymptoms,
      betterTriggers: onboarding.betterTriggers,
      worseTriggers: onboarding.worseTriggers,
      availableAtmInventory: inventory,
    );
  }

  Future<void> _appendMessage({
    required String patientId,
    required String senderId,
    required String senderRole,
    required String text,
    String? attachmentUrl,
    List<String>? quickReplies,
    Map<String, dynamic>? assessment,
    String? modelUsed,
  }) async {
    final localEntry = <String, dynamic>{
      'id': 'local_${DateTime.now().microsecondsSinceEpoch}',
      'senderId': senderId,
      'senderRole': senderRole,
      'text': text,
      'timestamp': DateTime.now(),
      'attachmentUrl': attachmentUrl,
      'quickReplies': ?(quickReplies != null && quickReplies.isNotEmpty ? quickReplies : null),
      'assessment': ?assessment,
      'modelUsed': ?(modelUsed != null && modelUsed.isNotEmpty ? modelUsed : null),
    };

    if (_useLocalFallback) {
      if (mounted) {
        setState(() => _localMessages.add(localEntry));
      }
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('chats')
          .doc(patientId)
          .collection('messages')
          .add({
        'senderId': senderId,
        'senderRole': senderRole,
        'text': text,
        'timestamp': FieldValue.serverTimestamp(),
        'attachmentUrl': attachmentUrl,
        'quickReplies': ?(quickReplies != null && quickReplies.isNotEmpty ? quickReplies : null),
        'assessment': ?assessment,
        'modelUsed': ?(modelUsed != null && modelUsed.isNotEmpty ? modelUsed : null),
      }).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('Firestore chat write failed, switching to local fallback: $e');
      if (mounted) {
        setState(() {
          _useLocalFallback = true;
          _localMessages.add(localEntry);
        });
      }
    }
  }

  Future<void> _ensureInitialConsultStarted(
    String patientId,
    String patientName,
  ) async {
    if (_hasHandledInitialFlow || _isInitializing) return;
    _hasHandledInitialFlow = true;
    _isInitializing = true;

    try {
      final fromSymptomCheck = _isFromSymptomCheck(context);
      QuerySnapshot<Map<String, dynamic>>? query;

      if (!_useLocalFallback) {
        try {
          query = await FirebaseFirestore.instance
              .collection('chats')
              .doc(patientId)
              .collection('messages')
              .limit(1)
              .get()
              .timeout(const Duration(seconds: 6));
        } catch (e) {
          debugPrint('Firestore initial read failed, using local session: $e');
          if (mounted) setState(() => _useLocalFallback = true);
        }
      }

      final shouldStartNew = _useLocalFallback
          ? _localMessages.isEmpty
          : (query == null || query.docs.isEmpty || fromSymptomCheck);

      if (shouldStartNew) {
        if (fromSymptomCheck && !_useLocalFallback && query != null && query.docs.isNotEmpty) {
          // Clear previous thread so the newly submitted Symptom Check starts cleanly
          await _clearFirestoreMessages(patientId);
        }
        await _runOpeningAiGreeting(patientId, patientName);
      }
    } finally {
      _isInitializing = false;
    }
  }

  Future<void> _clearFirestoreMessages(String patientId) async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('chats')
          .doc(patientId)
          .collection('messages')
          .get()
          .timeout(const Duration(seconds: 6));
      if (snap.docs.isNotEmpty) {
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit().timeout(const Duration(seconds: 6));
      }
    } catch (e) {
      debugPrint('Failed clearing previous messages: $e');
    }
  }

  Future<void> _startFreshConsultation(String patientId, String patientName) async {
    if (_isBotTyping) return;
    setState(() {
      _aiErrorBanner = null;
      _generatedCodesByMsgKey.clear();
      _localMessages.clear();
    });
    if (!_useLocalFallback) {
      await _clearFirestoreMessages(patientId);
    }
    await _runOpeningAiGreeting(patientId, patientName);
  }

  Future<void> _runOpeningAiGreeting(String patientId, String patientName) async {
    if (!mounted) return;
    setState(() {
      _isBotTyping = true;
      _aiErrorBanner = null;
    });

    try {
      await Provider.of<AtmPiService>(context, listen: false).refreshInventory();
      if (!mounted) return;
      final patientCtx = _buildPatientContext(context, patientId, patientName);
      final aiResp = await _geminiService.startConsultation(context: patientCtx);

      if (!mounted) return;
      if (aiResp.isDiagnosisReady || aiResp.isEmergency) {
        Provider.of<ClinicalProvider>(context, listen: false)
            .recordAiAssessment(patientId, aiResp);
      }

      await _appendMessage(
        patientId: patientId,
        senderId: 'mayo_bot',
        senderRole: 'nurse',
        text: aiResp.reply,
        quickReplies: aiResp.quickReplies,
        assessment: (aiResp.isDiagnosisReady || aiResp.isEmergency) ? aiResp.toJson() : null,
        modelUsed: aiResp.modelUsed,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _aiErrorBanner = 'Mayo AI connection issue: $e');
      await _appendMessage(
        patientId: patientId,
        senderId: 'mayo_bot',
        senderRole: 'nurse',
        text:
            "Hello $patientName! I'm Mayo AI, your virtual clinical assistant. Please describe your symptoms (and how long you've had them) so I can assess your condition and recommend care.",
        quickReplies: const ["Sore throat", "Fever", "Cough", "Headache", "Other"],
      );
    } finally {
      if (mounted) {
        setState(() => _isBotTyping = false);
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    }
  }

  List<AiChatTurn> _buildConversationHistory(List<Map<String, dynamic>> rawMessages) {
    // Keep the most recent 14 turns for fast, focused context without exceeding token limits.
    final recent = rawMessages.length > 14
        ? rawMessages.sublist(rawMessages.length - 14)
        : rawMessages;
    return recent
        .map((m) {
          final role = (m['senderRole'] == 'patient') ? 'user' : 'model';
          final text = (m['text'] ?? '').toString().trim();
          return AiChatTurn(role: role, text: text);
        })
        .where((t) => t.text.isNotEmpty)
        .toList();
  }

  Future<void> _sendMessage(
    String patientId,
    String patientName,
    String currentUserId,
    String currentRole,
    String text,
    List<Map<String, dynamic>> currentThreadMessages, {
    String? attachmentUrl,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty && attachmentUrl == null) return;
    if (_isBotTyping && currentRole == 'patient') return;

    _messageController.clear();
    final historyBeforeSend = _buildConversationHistory(currentThreadMessages);

    try {
      await _appendMessage(
        patientId: patientId,
        senderId: currentUserId,
        senderRole: currentRole,
        text: cleanText,
        attachmentUrl: attachmentUrl,
      );

      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

      if (currentRole == 'patient') {
        await _triggerGeminiTriageResponse(
          patientId: patientId,
          patientName: patientName,
          history: historyBeforeSend,
          userText: cleanText,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error sending message: $e'), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  Future<void> _triggerGeminiTriageResponse({
    required String patientId,
    required String patientName,
    required List<AiChatTurn> history,
    required String userText,
  }) async {
    if (!mounted) return;
    setState(() {
      _isBotTyping = true;
      _aiErrorBanner = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

    try {
      await Provider.of<AtmPiService>(context, listen: false).refreshInventory();
      if (!mounted) return;
      final patientCtx = _buildPatientContext(context, patientId, patientName);
      final aiResp = await _geminiService.sendConsultationTurn(
        context: patientCtx,
        history: history,
        userMessage: userText,
        thinkingLevel: 'LOW',
      );

      if (!mounted) return;

      final clinicalProvider = Provider.of<ClinicalProvider>(context, listen: false);
      if (aiResp.collectedSummary.isNotEmpty) {
        clinicalProvider.updatePatientSymptomReport(patientId, aiResp.collectedSummary);
      }
      if (aiResp.isDiagnosisReady || aiResp.isEmergency) {
        clinicalProvider.recordAiAssessment(patientId, aiResp);
      }

      await _appendMessage(
        patientId: patientId,
        senderId: 'mayo_bot',
        senderRole: 'nurse',
        text: aiResp.reply,
        quickReplies: aiResp.quickReplies,
        assessment: (aiResp.isDiagnosisReady || aiResp.isEmergency) ? aiResp.toJson() : null,
        modelUsed: aiResp.modelUsed,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiErrorBanner = 'AI response error: $e';
      });
      await _appendMessage(
        patientId: patientId,
        senderId: 'mayo_bot',
        senderRole: 'nurse',
        text:
            "I encountered a temporary connection issue reaching Mayo AI. Please tap Retry or send your message again.",
        quickReplies: const ["Please assess my symptoms now"],
      );
    } finally {
      if (mounted) {
        setState(() => _isBotTyping = false);
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    }
  }

  Future<String> _generateUniqueDispenseCode() async {
    final rnd = Random();
    while (true) {
      final code = (100000 + rnd.nextInt(900000)).toString();
      try {
        final query = await FirebaseFirestore.instance
            .collection('prescriptions')
            .where('code', isEqualTo: code)
            .where('status', isEqualTo: 'pending')
            .limit(1)
            .get()
            .timeout(const Duration(seconds: 4));

        if (query.docs.isEmpty) {
          return code;
        }
      } catch (_) {
        return code;
      }
    }
  }

  Future<void> _generateAtmPickupFromAssessment(
    String msgKey,
    String patientId,
    ClinicalAiResponse assessment,
  ) async {
    if (_generatingCodeKeys.contains(msgKey)) return;

    setState(() => _generatingCodeKeys.add(msgKey));
    try {
      final rx = assessment.prescription;
      final rawItemName = rx.hasPrescription
          ? rx.medicationName
          : (assessment.recommendedTest.isNotEmpty &&
                  assessment.recommendedTest.toLowerCase() != 'none'
              ? assessment.recommendedTest
              : 'Paracetamol 500mg Tablet');

      final piForName = Provider.of<AtmPiService>(context, listen: false);
      final itemName = piForName.resolveItemName(rawItemName);
      final isKit = rx.pickupType == 'test_kit' ||
          itemName.toLowerCase().contains('kit') ||
          itemName.toLowerCase().contains('test');
      final prescriptionType = isKit ? 'test_kit' : 'medication';

      final code = await _generateUniqueDispenseCode();

      try {
        await FirebaseFirestore.instance.collection('prescriptions').add({
          'patientId': patientId,
          'nurseId': 'mayo_ai_${assessment.modelUsed.isNotEmpty ? assessment.modelUsed : "gemini-4-carbon"}',
          'type': prescriptionType,
          'itemName': itemName,
          'predictedDisease': assessment.predictedDisease,
          'dosage': rx.dosage,
          'frequency': rx.frequency,
          'duration': rx.duration,
          'instructions': rx.instructions,
          'code': code,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
          'dispensedAt': null,
        }).timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('Firestore AI prescription write fallback (local record saved): $e');
      }

      if (!mounted) return;
      final clinicalProvider = Provider.of<ClinicalProvider>(context, listen: false);
      final piService = Provider.of<AtmPiService>(context, listen: false);
      final patientName = _resolvePatientName(context, patientId);

      clinicalProvider.createAiPrescriptionTicket(
        patientId: patientId,
        assessment: assessment,
        code: code,
      );

      final dosageSummary = [
        if (rx.dosage.isNotEmpty) rx.dosage,
        if (rx.frequency.isNotEmpty) rx.frequency,
        if (rx.duration.isNotEmpty) 'for ${rx.duration}',
      ].join(' • ');

      final piSync = await piService.pushPickupCode(
        code: code,
        type: prescriptionType,
        itemName: itemName,
        patientId: patientId,
        patientName: patientName,
        dosage: dosageSummary.isNotEmpty ? dosageSummary : rx.instructions,
        instructions: [
          if (rx.instructions.isNotEmpty) rx.instructions,
          if (rx.safetyWarnings.isNotEmpty) 'Safety: ${rx.safetyWarnings}',
          'Collect item from the dispensing chute below.',
        ],
        predictedDisease: assessment.predictedDisease,
        prescriber: 'Mayo AI (${assessment.modelUsed.isNotEmpty ? assessment.modelUsed : "Gemini 4"})',
      );

      if (!mounted) return;
      setState(() {
        _generatedCodesByMsgKey[msgKey] = code;
      });

      _showAtmCodeDialog(code, prescriptionType, itemName, assessment, piSync);
    } finally {
      if (mounted) {
        setState(() => _generatingCodeKeys.remove(msgKey));
      }
    }
  }

  void _showAtmCodeDialog(
    String code,
    String type,
    String itemName,
    ClinicalAiResponse assessment,
    PiCodeSyncResult piSync,
  ) {
    final typeLabel = type == 'test_kit' ? 'Test Kit' : 'Medication';
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: AppTheme.success, size: 28),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  "ATM Pickup Code Ready",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Predicted Condition: ${assessment.predictedDisease}",
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.primary, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  code,
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 6,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _buildSummaryRow("Category", typeLabel),
              _buildSummaryRow("Prescribed Item", itemName),
              if (assessment.prescription.dosage.isNotEmpty)
                _buildSummaryRow("Dosage", assessment.prescription.dosage),
              if (assessment.prescription.frequency.isNotEmpty)
                _buildSummaryRow("Frequency", assessment.prescription.frequency),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (piSync.synced ? AppTheme.success : AppTheme.warning)
                      .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: piSync.synced ? AppTheme.success : AppTheme.warning,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      piSync.synced ? Icons.wifi_tethering : Icons.wifi_off,
                      size: 16,
                      color: piSync.synced ? AppTheme.success : AppTheme.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        piSync.synced
                            ? "Synced to Raspberry Pi ATM! Enter $code on the ATM machine."
                            : "Saved locally (ATM Pi not reached). Connect Pi Wi-Fi to sync.",
                        style: const TextStyle(fontSize: 11, color: AppTheme.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "Select '$typeLabel' at any ATM Mayo machine and enter this 6-digit PIN.",
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
          actions: [
            if (!piSync.synced)
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  showAtmPiConnectionSheet(context);
                },
                child: const Text(
                  "Connect ATM Pi",
                  style: TextStyle(color: AppTheme.warning, fontWeight: FontWeight.bold),
                ),
              ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogCtx);
                Navigator.pushNamed(context, '/atm-kiosk');
              },
              child: const Text(
                "Open ATM Kiosk",
                style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text("Done"),
            ),
          ],
        );
      },
    );
  }

  void _showImageDialog(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 30),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      height: 250,
                      color: Colors.black26,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(color: Colors.white),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) => Container(
                    height: 200,
                    width: 300,
                    color: Colors.white,
                    alignment: Alignment.center,
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.broken_image, color: Colors.grey, size: 48),
                        SizedBox(height: 8),
                        Text("Unable to load attachment", style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final roleProvider = Provider.of<RoleProvider>(context);
    final onboardingProvider = Provider.of<OnboardingProvider>(context);
    final currentUser = roleProvider.currentUser;
    final isNurse = currentUser?.role == 'nurse';
    final currentUserId = currentUser?.username ?? (isNurse ? 'nurse1' : 'patient1');
    final currentRole = isNurse ? 'nurse' : 'patient';

    final patientId = _resolvePatientId(context);
    final patientName = _resolvePatientName(context, patientId);

    if (!isNurse && !_hasHandledInitialFlow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _ensureInitialConsultStarted(patientId, patientName);
        }
      });
    }

    final messagesStream = FirebaseFirestore.instance
        .collection('chats')
        .doc(patientId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots();

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        titleSpacing: 0,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 8),
              Icon(Icons.keyboard_arrow_left, color: AppTheme.primary, size: 28),
              Text(
                "Back",
                style: TextStyle(
                  color: AppTheme.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        leadingWidth: 80,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isNurse ? Colors.indigo.shade600 : AppTheme.primary,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                isNurse ? Icons.person_outline : Icons.auto_awesome,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isNurse ? "Chat with $patientName" : "Mayo AI Clinician",
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.circle, color: AppTheme.success, size: 6),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          isNurse ? "Live Patient Thread" : "Gemini 4 Carbon • Clinical Triage",
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.success,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          const AtmPiStatusAction(),
          if (!isNurse) ...[
            IconButton(
              icon: const Icon(Icons.refresh, color: AppTheme.primary),
              tooltip: "New AI Consultation",
              onPressed: _isBotTyping ? null : () => _startFreshConsultation(patientId, patientName),
            ),
            IconButton(
              icon: const Icon(Icons.description_outlined, color: AppTheme.primary),
              tooltip: "Onboarding Summary",
              onPressed: () => _showOnboardingSummary(context, onboardingProvider),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: _useLocalFallback
                ? _buildChatBody(
                    messages: _localMessages,
                    patientId: patientId,
                    patientName: patientName,
                    currentUserId: currentUserId,
                    currentRole: currentRole,
                    isNurse: isNurse,
                    onboardingProvider: onboardingProvider,
                  )
                : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: messagesStream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _buildChatBody(
                          messages: _localMessages,
                          patientId: patientId,
                          patientName: patientName,
                          currentUserId: currentUserId,
                          currentRole: currentRole,
                          isNurse: isNurse,
                          onboardingProvider: onboardingProvider,
                        );
                      }

                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: AppTheme.primary),
                        );
                      }

                      final docs = snapshot.data?.docs ?? [];
                      final firestoreMessages = docs.map((d) {
                        final data = Map<String, dynamic>.from(d.data());
                        data['id'] = d.id;
                        return data;
                      }).toList();

                      return _buildChatBody(
                        messages: firestoreMessages,
                        patientId: patientId,
                        patientName: patientName,
                        currentUserId: currentUserId,
                        currentRole: currentRole,
                        isNurse: isNurse,
                        onboardingProvider: onboardingProvider,
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildChatBody({
    required List<Map<String, dynamic>> messages,
    required String patientId,
    required String patientName,
    required String currentUserId,
    required String currentRole,
    required bool isNurse,
    required OnboardingProvider onboardingProvider,
  }) {
    final showDiagnoseNowBar = !isNurse &&
        !_isBotTyping &&
        messages.any((m) => m['senderRole'] == 'patient') &&
        !messages.any((m) => m['assessment'] != null);

    return Column(
      children: [
        if (_aiErrorBanner != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: AppTheme.warning.withValues(alpha: 0.12),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: AppTheme.warning, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _aiErrorBanner!,
                    style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => setState(() => _aiErrorBanner = null),
                ),
              ],
            ),
          ),
        Expanded(
          child: _buildMessageListView(
            messages: messages,
            patientId: patientId,
            patientName: patientName,
            currentUserId: currentUserId,
            currentRole: currentRole,
            isNurse: isNurse,
            onboardingProvider: onboardingProvider,
          ),
        ),
        if (showDiagnoseNowBar)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: Colors.white,
            child: Row(
              children: [
                const Icon(Icons.medical_information_outlined, size: 16, color: AppTheme.primary),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    "Ready for AI disease prediction & prescription?",
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ),
                TextButton(
                  onPressed: () => _sendMessage(
                    patientId,
                    patientName,
                    currentUserId,
                    currentRole,
                    "Please analyze all my details so far, predict my condition, and prescribe the appropriate medication or test.",
                    messages,
                  ),
                  child: const Text(
                    "Diagnose Now",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.all(AppTheme.space12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: TextField(
                    controller: _messageController,
                    enabled: !(_isBotTyping && !isNurse),
                    onSubmitted: (val) => _sendMessage(
                      patientId,
                      patientName,
                      currentUserId,
                      currentRole,
                      val,
                      messages,
                    ),
                    decoration: InputDecoration(
                      hintText: isNurse
                          ? "Type clinical reply to patient..."
                          : (_isBotTyping
                              ? "Mayo AI is analyzing..."
                              : "Describe symptoms or answer Mayo AI..."),
                      hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 15),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.space8),
              GestureDetector(
                onTap: () => _sendMessage(
                  patientId,
                  patientName,
                  currentUserId,
                  currentRole,
                  _messageController.text,
                  messages,
                ),
                child: Container(
                  height: 44,
                  width: 44,
                  decoration: BoxDecoration(
                    color: isNurse
                        ? Colors.indigo.shade600
                        : (_isBotTyping ? AppTheme.textSecondary : AppTheme.primary),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.send, color: Colors.white, size: 18),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMessageListView({
    required List<Map<String, dynamic>> messages,
    required String patientId,
    required String patientName,
    required String currentUserId,
    required String currentRole,
    required bool isNurse,
    required OnboardingProvider onboardingProvider,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

    if (messages.isEmpty && !_isBotTyping) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.auto_awesome, size: 48, color: AppTheme.primary),
            const SizedBox(height: 12),
            Text(
              isNurse ? "No messages yet with $patientName." : "Starting Mayo AI Consultation...",
              style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.space16, vertical: AppTheme.space24),
      itemCount: messages.length + (_isBotTyping ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == messages.length && _isBotTyping) {
          return _buildTypingIndicator();
        }

        final data = messages[index];
        final isLastMessage = index == messages.length - 1;

        return _buildMessageRow(
          data,
          index,
          isLastMessage,
          messages,
          patientId,
          patientName,
          currentUserId,
          currentRole,
          onboardingProvider,
        );
      },
    );
  }

  Widget _buildMessageRow(
    Map<String, dynamic> data,
    int index,
    bool isLastMessage,
    List<Map<String, dynamic>> allMessages,
    String patientId,
    String patientName,
    String currentUserId,
    String currentRole,
    OnboardingProvider onboardingProvider,
  ) {
    final senderRole = data['senderRole'] as String? ?? 'patient';
    final text = data['text'] as String? ?? '';
    final attachmentUrl = data['attachmentUrl'] as String?;
    final timestamp = data['timestamp'];
    final msgKey = (data['id'] ?? 'idx_$index').toString();

    final isMe = (currentRole == senderRole);
    final isNurseSender = senderRole == 'nurse';

    String timeStr = '';
    if (timestamp is Timestamp) {
      timeStr = DateFormat('hh:mm a').format(timestamp.toDate());
    } else if (timestamp is DateTime) {
      timeStr = DateFormat('hh:mm a').format(timestamp);
    }

    final rawQuickReplies = data['quickReplies'];
    final quickOptions = (!isMe && isLastMessage && currentRole == 'patient' && !_isBotTyping)
        ? (rawQuickReplies is List
            ? rawQuickReplies.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList()
            : <String>[])
        : <String>[];

    ClinicalAiResponse? assessment;
    final rawAssessment = data['assessment'];
    if (rawAssessment is Map) {
      assessment = ClinicalAiResponse.fromJson(
        Map<String, dynamic>.from(rawAssessment),
        modelUsed: (rawAssessment['model_used'] ?? data['modelUsed'] ?? 'gemini-4-carbon').toString(),
      );
    }

    return Column(
      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMe) ...[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isNurseSender ? AppTheme.primary : Colors.teal.shade600,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  isNurseSender ? Icons.auto_awesome : Icons.person_outline,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isMe
                      ? (currentRole == 'nurse' ? Colors.indigo.shade600 : AppTheme.primary)
                      : Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: !isMe ? const Radius.circular(4) : const Radius.circular(16),
                    bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(16),
                  ),
                  border: !isMe ? Border.all(color: AppTheme.border) : null,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    if (!isMe)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          isNurseSender
                              ? (data['senderId'] == 'mayo_bot'
                                  ? "Mayo AI (${data['modelUsed'] ?? 'Gemini 4'})"
                                  : "Clinical Care Team")
                              : "Patient",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isNurseSender ? AppTheme.primary : Colors.teal.shade700,
                          ),
                        ),
                      ),
                    if (text.isNotEmpty)
                      Text(
                        text,
                        style: TextStyle(
                          color: isMe ? Colors.white : AppTheme.textPrimary,
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                    if (attachmentUrl != null && attachmentUrl.isNotEmpty) ...[
                      if (text.isNotEmpty) const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _showImageDialog(context, attachmentUrl),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                attachmentUrl,
                                width: 180,
                                height: 130,
                                fit: BoxFit.cover,
                                errorBuilder: (context, err, stack) => Container(
                                  width: 180,
                                  height: 100,
                                  color: Colors.grey.shade200,
                                  child: const Center(
                                    child: Icon(Icons.image_not_supported, color: Colors.grey),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.zoom_in, color: Colors.white, size: 14),
                                    SizedBox(width: 2),
                                    Text("View",
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (timeStr.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMe ? Colors.white70 : AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (isMe) ...[
              const SizedBox(width: 8),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isNurseSender ? Colors.indigo.shade100 : Colors.blue.shade100,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  isNurseSender ? Icons.local_hospital : Icons.person,
                  color: isNurseSender ? Colors.indigo.shade700 : AppTheme.primary,
                  size: 16,
                ),
              ),
            ],
          ],
        ),

        // Inline AI Disease Prediction & Prescription Card
        if (assessment != null)
          Padding(
            padding: const EdgeInsets.only(left: 40, top: 12, right: 8),
            child: _buildClinicalAssessmentCard(
              msgKey: msgKey,
              patientId: patientId,
              assessment: assessment,
              isPatientView: currentRole == 'patient',
            ),
          ),

        // Dynamic AI Quick Reply suggestions directly below latest AI bubble
        if (quickOptions.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(left: 40, top: 12, bottom: 4),
            child: Text(
              "Suggested replies:",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 40, top: 4, bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickOptions.map((opt) {
                return ChoiceChip(
                  label: Text(opt),
                  selected: false,
                  onSelected: (_) {
                    _sendMessage(
                      patientId,
                      patientName,
                      currentUserId,
                      currentRole,
                      opt,
                      allMessages,
                    );
                  },
                  backgroundColor: Colors.white,
                  labelStyle: const TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: const BorderSide(color: AppTheme.primary, width: 1.2),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                );
              }).toList(),
            ),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildClinicalAssessmentCard({
    required String msgKey,
    required String patientId,
    required ClinicalAiResponse assessment,
    required bool isPatientView,
  }) {
    final isEmergency = assessment.isEmergency;
    final generatedCode = _generatedCodesByMsgKey[msgKey];
    final isGenerating = _generatingCodeKeys.contains(msgKey);
    final rx = assessment.prescription;

    final accentColor = isEmergency ? AppTheme.error : AppTheme.primary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor, width: 1.5),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isEmergency ? Icons.emergency : Icons.biotech_outlined,
                  color: accentColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEmergency ? "URGENT EMERGENCY ALERT" : "AI Clinical Prediction",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      assessment.predictedDisease.isNotEmpty
                          ? assessment.predictedDisease
                          : (isEmergency ? "Immediate Emergency Evaluation Required" : "Clinical Assessment"),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (assessment.confidence.isNotEmpty &&
                  assessment.confidence.toLowerCase() != 'pending')
                _buildBadge("Confidence: ${assessment.confidence}", AppTheme.primary),
              _buildBadge(
                "Urgency: ${assessment.urgency.toUpperCase()}",
                isEmergency
                    ? AppTheme.error
                    : (assessment.urgency == 'urgent' ? AppTheme.warning : AppTheme.success),
              ),
              if (assessment.modelUsed.isNotEmpty)
                _buildBadge(assessment.modelUsed, Colors.indigo),
            ],
          ),
          if (assessment.clinicalReasoning.isNotEmpty) ...[
            const Divider(color: AppTheme.border, height: 20),
            const Text(
              "Clinical Reasoning",
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              assessment.clinicalReasoning,
              style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
            ),
          ],
          if (assessment.differentialDiagnoses.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              "Differential Considerations",
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              assessment.differentialDiagnoses.map((d) => "• $d").join("\n"),
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.4),
            ),
          ],
          if (assessment.recommendedTest.isNotEmpty &&
              assessment.recommendedTest.toLowerCase() != 'none') ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.teal.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.teal.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.science_outlined, size: 16, color: Colors.teal),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Recommended Diagnostic Test: ${assessment.recommendedTest}",
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (!isEmergency && rx.hasPrescription) ...[
            const Divider(color: AppTheme.border, height: 22),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.primary.withValues(alpha: 0.18)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.medication_outlined, size: 18, color: AppTheme.primary),
                      SizedBox(width: 6),
                      Text(
                        "Prescribed Care Plan",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    rx.medicationName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (rx.dosage.isNotEmpty) _buildSummaryRow("Dosage", rx.dosage),
                  if (rx.frequency.isNotEmpty) _buildSummaryRow("Frequency", rx.frequency),
                  if (rx.duration.isNotEmpty) _buildSummaryRow("Duration", rx.duration),
                  if (rx.instructions.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      rx.instructions,
                      style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary, height: 1.4),
                    ),
                  ],
                  if (rx.safetyWarnings.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.warning.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.shield_outlined, size: 15, color: AppTheme.warning),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              "Safety Check: ${rx.safetyWarnings}",
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textPrimary,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (isPatientView) ...[
              const SizedBox(height: 12),
              if (generatedCode != null) ...[
                Builder(
                  builder: (ctx) {
                    final piService = Provider.of<AtmPiService>(ctx);
                    final isSynced = piService.isCodeSynced(generatedCode);
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.success.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.success),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            "ATM DISPENSING TICKET GENERATED",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.success,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            generatedCode,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 4,
                              color: AppTheme.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Use this PIN at ATM Mayo to collect ${rx.medicationName}.",
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                          ),
                          const SizedBox(height: 8),
                          if (isSynced)
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.wifi_tethering, size: 14, color: AppTheme.success),
                                SizedBox(width: 4),
                                Text(
                                  "Synced to ATM Raspberry Pi",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.success,
                                  ),
                                ),
                              ],
                            )
                          else
                            TextButton.icon(
                              onPressed: () => showAtmPiConnectionSheet(ctx),
                              icon: const Icon(Icons.router_outlined, size: 15, color: AppTheme.warning),
                              label: const Text(
                                "Pi offline — Tap to connect & sync code",
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.warning),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ]
              else
                PillButton(
                  text: "Generate ATM Pickup Code",
                  isLoading: isGenerating,
                  onPressed: () =>
                      _generateAtmPickupFromAssessment(msgKey, patientId, assessment),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
              color: AppTheme.primary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Mayo AI is analyzing symptoms",
                  style: TextStyle(
                      color: AppTheme.textSecondary, fontSize: 14, fontStyle: FontStyle.italic),
                ),
                SizedBox(width: 8),
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(AppTheme.primary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showOnboardingSummary(BuildContext context, OnboardingProvider provider) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.9,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 48,
                      height: 5,
                      decoration: BoxDecoration(
                        color: AppTheme.textSecondary.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    "Profile Onboarding Summary",
                    style: TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  _buildSummarySection("Personal Information", [
                    _buildSummaryRow("Name", provider.fullName),
                    _buildSummaryRow(
                      "DOB",
                      provider.dob != null
                          ? DateFormat('dd-MM-yyyy').format(provider.dob!)
                          : 'Not provided',
                    ),
                    _buildSummaryRow("Gender", provider.gender),
                    _buildSummaryRow("Phone", provider.phone),
                    _buildSummaryRow("Email", provider.email),
                  ]),
                  const SizedBox(height: 16),
                  _buildSummarySection("Medical & Surgical History", [
                    _buildSummaryRow(
                      "Diagnoses",
                      provider.diagnoses.isEmpty ? "None" : provider.diagnoses.join(", "),
                    ),
                    _buildSummaryRow(
                      "Surgeries",
                      provider.surgeries.isEmpty
                          ? "None"
                          : provider.surgeries
                              .map((s) => "${s.name} (${s.side}, ${s.year})")
                              .join("\n"),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _buildSummarySection("Medications & Consent", [
                    _buildSummaryRow(
                      "Medications",
                      provider.medications.isEmpty
                          ? "None"
                          : provider.medications
                              .map((m) => "${m.name} (${m.dosage}, ${m.frequency})")
                              .join("\n"),
                    ),
                    _buildSummaryRow(
                        "Accuracy Consent", provider.dataConsent ? "Accepted" : "Declined"),
                    _buildSummaryRow(
                        "Privacy Consent", provider.privacyConsent ? "Accepted" : "Declined"),
                  ]),
                  const SizedBox(height: 16),
                  _buildSummarySection("Symptom Check Results", [
                    _buildSummaryRow("Main Complaint", provider.mainComplaint),
                    _buildSummaryRow("Duration", provider.duration),
                    _buildSummaryRow(
                      "Other Symptoms",
                      provider.additionalSymptoms.isEmpty
                          ? "None"
                          : provider.additionalSymptoms.join(", "),
                    ),
                    _buildSummaryRow(
                      "What makes it better",
                      provider.betterTriggers.isEmpty ? "None" : provider.betterTriggers.join(", "),
                    ),
                    _buildSummaryRow(
                      "What makes it worse",
                      provider.worseTriggers.isEmpty ? "None" : provider.worseTriggers.join(", "),
                    ),
                  ]),
                  const SizedBox(height: 24),
                  PillButton(
                    text: "Done",
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSummarySection(String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.primary),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                  fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                  fontSize: 13, color: AppTheme.textPrimary, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
