import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/clinical_provider.dart';
import '../widgets/pill_button.dart';
import '../theme/app_theme.dart';

class PatientTestSuggestionScreen extends StatefulWidget {
  const PatientTestSuggestionScreen({super.key});

  @override
  State<PatientTestSuggestionScreen> createState() => _PatientTestSuggestionScreenState();
}

class _PatientTestSuggestionScreenState extends State<PatientTestSuggestionScreen> {
  String? _selectedMockPhoto;
  bool _isUploading = false;

  final List<Map<String, String>> _mockPhotoOptions = [
    {"name": "test_result_negative.png", "desc": "Simulate a negative swab kit result"},
    {"name": "test_result_positive.png", "desc": "Simulate a positive swab kit result"},
    {"name": "blood_work_receipt.png", "desc": "Simulate clinical lab screening sheet"},
  ];

  void _handleUpload(ClinicalProvider provider, String testId) {
    if (_selectedMockPhoto == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a simulated test result photo to upload.")),
      );
      return;
    }

    setState(() => _isUploading = true);

    // Simulate upload delay
    Future.delayed(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      
      provider.uploadTestResult(testId, "/mock/storage/$_selectedMockPhoto");
      
      setState(() => _isUploading = false);

      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text(
              "Upload Successful",
              style: TextStyle(color: AppTheme.success, fontWeight: FontWeight.bold, fontSize: 18),
            ),
            content: const Text(
              "Your test result photo has been submitted to your nurse for validation. You will receive an ATM code upon review and approval.",
              style: TextStyle(fontSize: 14, color: AppTheme.textSecondary, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context); // close dialog
                  Navigator.pop(context); // back to dashboard
                },
                child: const Text("Done", style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              )
            ],
          );
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final String testId = ModalRoute.of(context)!.settings.arguments as String;
    final provider = Provider.of<ClinicalProvider>(context);
    
    // Find the test
    final test = provider.testSuggestions.firstWhere(
      (t) => t.id == testId,
      orElse: () => TestSuggestion(
        id: 'null',
        patientId: '',
        testType: '',
        dateSuggested: DateTime.now(),
        notes: '',
      ),
    );

    if (test.id == 'null') {
      return Scaffold(
        appBar: AppBar(title: const Text("Test Suggestion")),
        body: const Center(child: Text("Test suggestion not found.")),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text("Test Suggestion"),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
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
                  // Main card showing suggested test details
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
                        Text(
                          test.testType,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Date: ${DateFormat('MM/dd/yyyy hh:mm a').format(test.dateSuggested)}",
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          "Instructions from Nurse:",
                          style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary, fontSize: 13),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          test.notes,
                          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTheme.space24),

                  // Status specific layouts
                  if (test.status == 'pending') ...[
                    if (test.kitCode != null) ...[
                      Container(
                        padding: const EdgeInsets.all(AppTheme.space16),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppTheme.primary.withOpacity(0.15)),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              "STEP 1: COLLECT YOUR TEST KIT",
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primary, letterSpacing: 0.8),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              test.kitCode!,
                              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppTheme.primary, letterSpacing: 2.0),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "${test.kitItem ?? ''} - choose Test kit at the ATM",
                              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppTheme.space24),
                    ],
                    // Simulation Photo picker card
                    Container(
                      padding: const EdgeInsets.all(AppTheme.space24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppTheme.border),
                        boxShadow: AppTheme.cardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            "Simulated Photo Picker",
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.primary),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            "Select a test result kit photo to simulate capturing from your phone's camera:",
                            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.3),
                          ),
                          const SizedBox(height: 16),
                          ..._mockPhotoOptions.map((opt) {
                            final isSelected = _selectedMockPhoto == opt["name"];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: BoxDecoration(
                                color: isSelected ? AppTheme.primary.withOpacity(0.04) : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected ? AppTheme.primary : AppTheme.border,
                                  width: isSelected ? 1.5 : 1.0,
                                ),
                              ),
                              child: ListTile(
                                dense: true,
                                leading: Icon(
                                  Icons.photo_library_outlined,
                                  color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                                ),
                                title: Text(
                                  opt["name"]!,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? AppTheme.primary : AppTheme.textPrimary,
                                  ),
                                ),
                                subtitle: Text(opt["desc"]!),
                                trailing: isSelected
                                    ? const Icon(Icons.check_circle, color: AppTheme.primary, size: 20)
                                    : null,
                                onTap: () {
                                  setState(() {
                                    _selectedMockPhoto = opt["name"];
                                  });
                                },
                              ),
                            );
                          }),
                          const SizedBox(height: 20),
                          PillButton(
                            text: "Submit Test Results",
                            isLoading: _isUploading,
                            onPressed: () => _handleUpload(provider, test.id),
                          ),
                        ],
                      ),
                    ),
                  ] else if (test.status == 'submitted') ...[
                    // Waiting review status
                    Container(
                      padding: const EdgeInsets.all(AppTheme.space24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppTheme.border),
                        boxShadow: AppTheme.cardShadow,
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.hourglass_empty, color: AppTheme.primary, size: 48),
                          const SizedBox(height: 16),
                          const Text(
                            "Waiting for Validation",
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            "Your result photo has been submitted. The clinical staff will review and approve the prescription shortly.",
                            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.background,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.attach_file, size: 16, color: AppTheme.textSecondary),
                                const SizedBox(width: 8),
                                Text(
                                  test.photoPath!.split('/').last,
                                  style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (test.status == 'approved') ...[
                    // Approved Dispense details
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppTheme.primary, width: 1.5),
                        boxShadow: AppTheme.cardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.check_circle_outline, color: AppTheme.success, size: 24),
                              SizedBox(width: 8),
                              Text(
                                "Dispensing Approved",
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.success),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            "Clinical Prescription:",
                            style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            test.prescription ?? '',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "Instructions: ${test.approvalNotes}",
                            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
                          ),
                          const Divider(color: AppTheme.border, height: 28),
                          // Dispensing ticket
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  "ATM CODE",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primary,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  test.atmCode ?? '',
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.primary,
                                    letterSpacing: 2.0,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  "Present this ticket at any ATM Mayo machine to dispense your prescribed item.",
                                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
