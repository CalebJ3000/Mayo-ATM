import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../providers/clinical_provider.dart';
import '../providers/role_provider.dart';
import '../services/gemini_clinical_service.dart';
import '../services/atm_pi_service.dart';
import '../widgets/atm_pi_connection_sheet.dart';
import '../widgets/pill_button.dart';
import '../theme/app_theme.dart';

class NursePatientDetailScreen extends StatefulWidget {
  const NursePatientDetailScreen({super.key});

  @override
  State<NursePatientDetailScreen> createState() => _NursePatientDetailScreenState();
}

class _NursePatientDetailScreenState extends State<NursePatientDetailScreen> {
  final _suggestFormKey = GlobalKey<FormState>();
  final _prescribeFormKey = GlobalKey<FormState>();
  
  String _selectedTestType = 'COVID-19 Test';
  final TextEditingController _notesController = TextEditingController();

  final TextEditingController _prescriptionController = TextEditingController();
  final TextEditingController _approvalNotesController = TextEditingController();
  final GeminiClinicalService _geminiService = GeminiClinicalService();
  bool _isGeneratingPrescription = false;
  bool _isRunningAiAnalysis = false;
  ClinicalAiResponse? _nurseAiResult;
  String? _nurseAiError;

  @override
  void dispose() {
    _notesController.dispose();
    _prescriptionController.dispose();
    _approvalNotesController.dispose();
    super.dispose();
  }

  void _handleSuggestTest(ClinicalProvider provider, String patientId) {
    if (_suggestFormKey.currentState!.validate()) {
      provider.suggestTest(
        patientId,
        _selectedTestType,
        _notesController.text,
      );
      _notesController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Test suggested to patient!'),
          backgroundColor: AppTheme.success,
        ),
      );
    }
  }

  Future<String> _generateUniqueDispenseCode() async {
    final rnd = Random();
    while (true) {
      // 6-digit numeric string
      final code = (100000 + rnd.nextInt(900000)).toString();
      try {
        final query = await FirebaseFirestore.instance
            .collection('prescriptions')
            .where('code', isEqualTo: code)
            .where('status', isEqualTo: 'pending')
            .limit(1)
            .get();

        if (query.docs.isEmpty) {
          return code;
        }
      } catch (e) {
        debugPrint('Prescription collision query error (offline fallback): $e');
        return code;
      }
    }
  }

  static const List<String> _standardAtmItems = [
    'COVID-19 Rapid Test Kit',
    'Influenza Test Kit',
    'Strep Throat Test Kit',
    'Amoxicillin 250mg Capsule',
    'Paracetamol 500mg Tablet',
    'Cough Syrup (Guaifenesin)',
  ];

  String _matchAtmItem(String suggested) {
    final lower = suggested.toLowerCase();
    for (final item in _standardAtmItems) {
      if (item.toLowerCase() == lower ||
          lower.contains(item.toLowerCase()) ||
          item.toLowerCase().contains(lower)) {
        return item;
      }
    }
    return suggested.trim().isNotEmpty ? suggested.trim() : _standardAtmItems.first;
  }

  Future<void> _runNurseAiAnalysis(
    ClinicalProvider provider,
    PatientProfile patient,
    List<TestSuggestion> testHistory,
  ) async {
    if (_isRunningAiAnalysis) return;
    setState(() {
      _isRunningAiAnalysis = true;
      _nurseAiError = null;
    });

    try {
      final piInventory = Provider.of<AtmPiService>(context, listen: false);
      await piInventory.refreshInventory();
      if (!mounted) return;
      final uploadedTests = testHistory
          .map((t) =>
              '${t.testType} [status: ${t.status}${t.photoPath != null ? ", uploaded file: ${t.photoPath!.split('/').last}" : ""}]')
          .join('; ');

      final ctx = PatientClinicalContext(
        patientId: patient.id,
        name: patient.name,
        age: '${patient.age} years',
        medicalHistory: patient.medicalHistory,
        surgicalHistory: patient.surgicalHistory,
        currentMedications: patient.medications,
        mainComplaint: patient.lastSymptomReport,
        uploadedTestInfo: uploadedTests,
        availableAtmInventory: piInventory.inventoryLoaded
            ? piInventory.inventoryPromptList
            : provider.inventory
                .where((i) => i.quantity > 0)
                .map((i) => '${i.name} (${i.quantity} in stock)')
                .toList(),
      );

      final result = await _geminiService.analyzePatientForNurse(context: ctx);
      if (!mounted) return;
      provider.recordAiAssessment(patient.id, result);
      setState(() {
        _nurseAiResult = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _nurseAiError = 'AI Analysis failed: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isRunningAiAnalysis = false);
      }
    }
  }

  void _showPrescribeModal(
    BuildContext context,
    ClinicalProvider provider,
    TestSuggestion test, {
    String? prefillItem,
    String? prefillNotes,
    bool kitMode = false, // true = approving the test KIT (before the patient takes the test)
  }) {
    // Prefer what the ATM says is actually loaded (set in kiosk service mode).
    final piInv = Provider.of<AtmPiService>(context, listen: false);
    final piItems = piInv.inventory
        .where((i) => i.type == (kitMode ? 'test_kit' : 'medication'))
        .map((i) => i.name)
        .toList();
    final defaultItem = piItems.isNotEmpty
        ? piItems.first
        : kitMode
            ? 'COVID-19 Rapid Test Kit'
            : test.testType.contains('COVID')
        ? 'COVID-19 Rapid Test Kit'
        : (test.testType.contains('Influenza') ? 'Influenza Test Kit' : 'Paracetamol 500mg Tablet');
    _prescriptionController.text =
        prefillItem != null && prefillItem.trim().isNotEmpty ? _matchAtmItem(prefillItem) : defaultItem;
    if (prefillNotes != null && prefillNotes.trim().isNotEmpty) {
      _approvalNotesController.text = prefillNotes.trim();
    }

    final dropdownItems = <String>{
      ...(piItems.isNotEmpty ? piItems : _standardAtmItems),
      _prescriptionController.text,
    }.toList();

    showDialog(
      context: context,
      barrierDismissible: !_isGeneratingPrescription,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogContext, setModalState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Text(
                kitMode ? "Approve Test Kit & Issue Code" : "Approve & Prescribe Code",
                style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: Form(
                key: _prescribeFormKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        "Select Dispensing Item",
                        style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _prescriptionController.text,
                        items: dropdownItems.map((item) {
                          return DropdownMenuItem(value: item, child: Text(item, style: const TextStyle(fontSize: 14)));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() {
                              _prescriptionController.text = val;
                            });
                          }
                        },
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppTheme.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Instructions
                      const Text(
                        "Approval Instructions",
                        style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _approvalNotesController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: "Take 1 tablet every 8 hours as needed.",
                          hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppTheme.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                          ),
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return "Please enter notes";
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: _isGeneratingPrescription ? null : () => Navigator.pop(dialogContext),
                  child: const Text("Cancel", style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  onPressed: _isGeneratingPrescription ? null : () async {
                    if (_prescribeFormKey.currentState!.validate()) {
                      setModalState(() => _isGeneratingPrescription = true);

                      final itemName = Provider.of<AtmPiService>(context, listen: false).resolveItemName(_prescriptionController.text);
                      final isKit = itemName.toLowerCase().contains('kit') || itemName.toLowerCase().contains('test');
                      final String prescriptionType = (kitMode || isKit) ? 'test_kit' : 'medication';
                      final nurseId = Provider.of<RoleProvider>(context, listen: false).currentUser?.username ?? 'nurse1';

                      // Generate 6-digit numeric code unique among pending
                      final code = await _generateUniqueDispenseCode();

                      // Write to Firestore prescriptions
                      try {
                        await FirebaseFirestore.instance.collection('prescriptions').add({
                          'patientId': test.patientId,
                          'nurseId': nurseId,
                          'type': prescriptionType,
                          'itemName': itemName,
                          'code': code,
                          'status': 'pending',
                          'createdAt': FieldValue.serverTimestamp(),
                          'dispensedAt': null,
                        });
                      } catch (e) {
                        debugPrint('Firestore prescription write error: $e');
                      }

                      if (kitMode) {
                        provider.approveTestKit(test.id, itemName, code);
                      } else {
                        provider.approveTestAndPrescribe(
                          test.id,
                          itemName,
                          _approvalNotesController.text,
                          code: code,
                        );
                      }

                      // Also push code to the local Raspberry Pi ATM server if connected
                      final piService = Provider.of<AtmPiService>(context, listen: false);
                      final patientProfile = provider.getPatientById(test.patientId);
                      final nurseDisplayName =
                          Provider.of<RoleProvider>(context, listen: false).currentUser?.displayName ??
                              'Nurse Sarah';
                      final piSync = await piService.pushPickupCode(
                        code: code,
                        type: prescriptionType,
                        itemName: itemName,
                        patientId: test.patientId,
                        patientName: patientProfile?.name ?? 'Verified Patient',
                        dosage: _approvalNotesController.text.trim(),
                        instructions: [_approvalNotesController.text.trim()],
                        prescriber: nurseDisplayName,
                      );

                      if (!mounted) return;
                      setModalState(() => _isGeneratingPrescription = false);
                      Navigator.pop(dialogContext);

                      // Show generated code back to nurse
                      _showCodeConfirmationDialog(
                        context,
                        code,
                        prescriptionType,
                        itemName,
                        test.patientId,
                        piSynced: piSync.synced,
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _isGeneratingPrescription
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text("Approve & Generate"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showCodeConfirmationDialog(
    BuildContext context,
    String code,
    String type,
    String itemName,
    String patientId, {
    bool piSynced = false,
  }) {
    final typeLabel = type == 'test_kit' ? 'Test Kit' : 'Medication';

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: AppTheme.success, size: 28),
              SizedBox(width: 8),
              Text("Prescription Generated", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                piSynced
                    ? "6-digit pickup code synced to the local Raspberry Pi ATM & Firestore:"
                    : "6-digit pickup code registered (connect ATM Pi Wi-Fi to sync locally):",
                style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
              _buildDetailRow("Pickup Category", typeLabel, isHighlighted: true),
              _buildDetailRow("Dispensing Item", itemName),
              _buildDetailRow("Initial Status", "pending"),
              const SizedBox(height: 8),
              Text(
                "Instruct patient to select '$typeLabel' on the kiosk before entering this PIN.",
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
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

  @override
  Widget build(BuildContext context) {
    final String patientId = ModalRoute.of(context)!.settings.arguments as String;
    final provider = Provider.of<ClinicalProvider>(context);
    final patient = provider.getPatientById(patientId);

    if (patient == null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Patient Details")),
        body: const Center(child: Text("Patient not found")),
      );
    }

    final testHistory = provider.getTestSuggestionsForPatient(patientId);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(patient.name),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        actions: const [AtmPiStatusAction()],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTheme.space24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Live Patient Chat action button
                  Container(
                    margin: const EdgeInsets.only(bottom: AppTheme.space16),
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(
                          context,
                          '/chat',
                          arguments: {
                            'patientId': patient.id,
                            'patientName': patient.name,
                          },
                        );
                      },
                      icon: const Icon(Icons.chat_outlined, size: 20),
                      label: Text("Live Chat with ${patient.name}"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo.shade600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                    ),
                  ),

                  // Patient Summary card
                  Container(
                    padding: const EdgeInsets.all(AppTheme.space24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppTheme.border),
                      boxShadow: AppTheme.cardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Clinical Profile Summary",
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary),
                        ),
                        const SizedBox(height: AppTheme.space16),
                        _buildProfileRow("Age", "${patient.age} years"),
                        _buildProfileRow("Medical History", patient.medicalHistory),
                        _buildProfileRow("Surgical History", patient.surgicalHistory),
                        _buildProfileRow("Current Medications", patient.medications),
                        _buildProfileRow("Reported Symptoms", patient.lastSymptomReport),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTheme.space24),

                  // Mayo AI Clinical Copilot Card
                  _buildNurseAiCopilotCard(provider, patient, testHistory),
                  const SizedBox(height: AppTheme.space24),

                  // Test reviews section
                  const Text(
                    "Test Approvals & Logs",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                  const SizedBox(height: AppTheme.space12),
                  if (testHistory.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.border),
                        boxShadow: AppTheme.cardShadow,
                      ),
                      child: const Text("No suggested tests on record for this patient.", style: TextStyle(color: AppTheme.textSecondary)),
                    )
                  else
                    ...testHistory.map((test) {
                      return _buildTestHistoryCard(provider, test);
                    }),
                  
                  const SizedBox(height: AppTheme.space24),
                  // Suggest Test form
                  Container(
                    padding: const EdgeInsets.all(AppTheme.space24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppTheme.border),
                      boxShadow: AppTheme.cardShadow,
                    ),
                    child: Form(
                      key: _suggestFormKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            "Suggest Test",
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary),
                          ),
                          const SizedBox(height: AppTheme.space16),
                          DropdownButtonFormField<String>(
                            value: _selectedTestType,
                            items: [
                              'COVID-19 Test',
                              'Influenza Test',
                              'Strep Throat Test',
                              'Blood Work Screen'
                            ].map((type) {
                              return DropdownMenuItem(value: type, child: Text(type));
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedTestType = val;
                                });
                              }
                            },
                            decoration: InputDecoration(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: AppTheme.border),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTheme.space16),
                          TextFormField(
                            controller: _notesController,
                            maxLines: 2,
                            decoration: InputDecoration(
                              hintText: "Add specific instructions for the patient...",
                              hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: AppTheme.border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                              ),
                            ),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) return "Please enter instructions";
                              return null;
                            },
                          ),
                          const SizedBox(height: AppTheme.space24),
                          PillButton(
                            text: "Suggest Test Alert",
                            onPressed: () => _handleSuggestTest(provider, patientId),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNurseAiCopilotCard(
    ClinicalProvider provider,
    PatientProfile patient,
    List<TestSuggestion> testHistory,
  ) {
    final latestAi = _nurseAiResult ?? provider.getLatestAiAssessment(patient.id)?.response;
    final pendingOrSubmitted = testHistory.where((t) => t.status != 'approved').toList();

    return Container(
      padding: const EdgeInsets.all(AppTheme.space24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35), width: 1.4),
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
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.auto_awesome, color: AppTheme.primary, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Mayo AI Clinical Copilot",
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primary),
                    ),
                    Text(
                      "Powered by Google Gemini 4 Carbon",
                      style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_nurseAiError != null) ...[
            Text(
              _nurseAiError!,
              style: const TextStyle(color: AppTheme.error, fontSize: 12),
            ),
            const SizedBox(height: 10),
          ],
          if (latestAi != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDetailRow("Predicted Condition", latestAi.predictedDisease, isHighlighted: true),
                  if (latestAi.confidence.isNotEmpty)
                    _buildDetailRow("Confidence", "${latestAi.confidence} • ${latestAi.urgency.toUpperCase()}"),
                  if (latestAi.prescription.hasPrescription)
                    _buildDetailRow("Suggested Rx", latestAi.prescription.medicationName),
                  if (latestAi.prescription.dosage.isNotEmpty)
                    _buildDetailRow(
                      "Regimen",
                      "${latestAi.prescription.dosage} • ${latestAi.prescription.frequency}",
                    ),
                  if (latestAi.clinicalReasoning.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      latestAi.clinicalReasoning,
                      style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.4),
                    ),
                  ],
                  if (latestAi.prescription.safetyWarnings.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      "Safety Note: ${latestAi.prescription.safetyWarnings}",
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (pendingOrSubmitted.isNotEmpty && latestAi.prescription.hasPrescription) ...[
              OutlinedButton.icon(
                onPressed: () {
                  final rx = latestAi.prescription;
                  final notes = [
                    if (rx.dosage.isNotEmpty) rx.dosage,
                    if (rx.frequency.isNotEmpty) rx.frequency,
                    if (rx.duration.isNotEmpty) 'for ${rx.duration}',
                    if (rx.instructions.isNotEmpty) rx.instructions,
                  ].join('. ');
                  _showPrescribeModal(
                    context,
                    provider,
                    pendingOrSubmitted.first,
                    prefillItem: rx.medicationName,
                    prefillNotes: notes,
                  );
                },
                icon: const Icon(Icons.medication_outlined, size: 18),
                label: const Text("Apply AI Rx to Active Review"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  side: const BorderSide(color: AppTheme.primary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ] else
            const Text(
              "Run AI analysis on this patient's history, symptoms, medications, and test uploads to get a disease prediction and ATM prescription recommendation.",
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
            ),
          const SizedBox(height: 8),
          PillButton(
            text: latestAi == null ? "Run AI Diagnosis & Rx" : "Re-run AI Analysis",
            isLoading: _isRunningAiAnalysis,
            onPressed: () => _runNurseAiAnalysis(provider, patient, testHistory),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14, color: AppTheme.textPrimary, fontWeight: FontWeight.w500, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _buildTestHistoryCard(ClinicalProvider provider, TestSuggestion test) {
    Color badgeColor = AppTheme.warning;
    if (test.status == 'submitted') badgeColor = AppTheme.primary;
    if (test.status == 'approved') badgeColor = AppTheme.success;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                test.testType,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.textPrimary),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  test.status.toUpperCase(),
                  style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            "Suggested: ${DateFormat('MM/dd/yyyy hh:mm a').format(test.dateSuggested)}",
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Text(
            "Instructions: ${test.notes}",
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
          ),
          
          // Allow approving directly from pending state
          if (test.status == 'pending') ...[
            const Divider(color: AppTheme.border, height: 24),
            if (test.kitCode != null) ...[
              _buildDetailRow("Test Kit", test.kitItem ?? ''),
              _buildDetailRow("Test Kit ATM Code", test.kitCode!, isHighlighted: true),
              const Text(
                "Waiting for the patient to collect the kit, take the test and upload the result.",
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ] else ...[
              PillButton(
                text: "Approve Test Kit & Issue Code",
                onPressed: () => _showPrescribeModal(context, provider, test, kitMode: true),
              ),
              const SizedBox(height: 10),
              PillButton(
                text: "Approve & Prescribe",
                onPressed: () => _showPrescribeModal(context, provider, test),
              ),
            ],
          ],

          // Review user uploaded photo
          if (test.status == 'submitted' && test.photoPath != null) ...[
            const Divider(color: AppTheme.border, height: 24),
            Row(
              children: [
                const Icon(Icons.image, color: AppTheme.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Result uploaded: ${test.photoPath!.split('/').last}",
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Approve & Prescribe trigger button
            PillButton(
              text: "Review & Prescribe",
              onPressed: () => _showPrescribeModal(context, provider, test),
            ),
          ],

          // Approved code details
          if (test.status == 'approved') ...[
            const Divider(color: AppTheme.border, height: 24),
            _buildDetailRow("Approved Prescription", test.prescription ?? ''),
            _buildDetailRow("Instructions Sent", test.approvalNotes ?? ''),
            _buildDetailRow("Generated ATM Code", test.atmCode ?? '', isHighlighted: true),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isHighlighted = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: isHighlighted ? AppTheme.primary : AppTheme.textPrimary,
                fontWeight: isHighlighted ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
