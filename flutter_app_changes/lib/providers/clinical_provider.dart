import 'dart:math';
import 'package:flutter/material.dart';
import '../services/gemini_clinical_service.dart';

class PatientProfile {
  final String id;
  final String name;
  final int age;
  final String medicalHistory;
  final String surgicalHistory;
  final String medications;
  String lastSymptomReport;

  PatientProfile({
    required this.id,
    required this.name,
    required this.age,
    required this.medicalHistory,
    required this.surgicalHistory,
    required this.medications,
    required this.lastSymptomReport,
  });
}

class AiAssessmentRecord {
  final String id;
  final String patientId;
  final ClinicalAiResponse response;
  final DateTime createdAt;
  String? atmCode;
  String? linkedTestId;

  AiAssessmentRecord({
    required this.id,
    required this.patientId,
    required this.response,
    required this.createdAt,
    this.atmCode,
    this.linkedTestId,
  });
}

class TestSuggestion {
  final String id;
  final String patientId;
  final String testType; // COVID-19 Test, Influenza Test, Strep Test, etc.
  final DateTime dateSuggested;
  final String notes;
  String status; // pending, submitted, approved
  String? photoPath;
  String? prescription;
  String? atmCode;
  String? approvalNotes;
  String? kitCode; // ATM code for the TEST KIT itself (issued before the patient takes the test)
  String? kitItem;

  TestSuggestion({
    required this.id,
    required this.patientId,
    required this.testType,
    required this.dateSuggested,
    required this.notes,
    this.status = 'pending',
    this.photoPath,
    this.prescription,
    this.atmCode,
    this.approvalNotes,
    this.kitCode,
    this.kitItem,
  });
}

class InventoryItem {
  final String name;
  int quantity;

  InventoryItem({required this.name, required this.quantity});
}

class DispensingLog {
  final String id;
  final String patientName;
  final String medication;
  final String atmCode;
  final DateTime timestamp;

  DispensingLog({
    required this.id,
    required this.patientName,
    required this.medication,
    required this.atmCode,
    required this.timestamp,
  });
}

class ClinicalProvider extends ChangeNotifier {
  // Patient registry
  final List<PatientProfile> _patients = [
    PatientProfile(
      id: 'patient1',
      name: 'John Doe',
      age: 34,
      medicalHistory: 'Asthma (mild)',
      surgicalHistory: 'Appendix removed (1999)',
      medications: 'Lisinopril 10mg once daily',
      lastSymptomReport: 'Sore throat, mild fever, sneezing for 3 days',
    ),
    PatientProfile(
      id: 'patient2',
      name: 'Mary Jane',
      age: 29,
      medicalHistory: 'None reported',
      surgicalHistory: 'Wisdom teeth extraction (2018)',
      medications: 'None',
      lastSymptomReport: 'Fever, cough, runny nose for 1 day',
    ),
  ];

  // Suggested tests queue
  final List<TestSuggestion> _testSuggestions = [];

  // ATM Inventory
  final List<InventoryItem> _inventory = [
    InventoryItem(name: 'COVID-19 Rapid Test Kit', quantity: 15),
    InventoryItem(name: 'Influenza Test Kit', quantity: 8),
    InventoryItem(name: 'Strep Throat Test Kit', quantity: 12),
    InventoryItem(name: 'Amoxicillin 250mg Capsule', quantity: 30),
    InventoryItem(name: 'Paracetamol 500mg Tablet', quantity: 50),
    InventoryItem(name: 'Cough Syrup (Guaifenesin)', quantity: 20),
  ];

  // Dispensing logs
  final List<DispensingLog> _dispensingLogs = [
    DispensingLog(
      id: 'log1',
      patientName: 'Mary Jane',
      medication: 'Influenza Test Kit',
      atmCode: 'ATM-7F89X',
      timestamp: DateTime.now().subtract(const Duration(hours: 2)),
    ),
    DispensingLog(
      id: 'log2',
      patientName: 'John Doe',
      medication: 'Paracetamol 500mg Tablet',
      atmCode: 'ATM-2A39L',
      timestamp: DateTime.now().subtract(const Duration(days: 1)),
    ),
  ];

  // AI clinical assessments keyed by patientId (latest first)
  final List<AiAssessmentRecord> _aiAssessments = [];

  List<AiAssessmentRecord> getAiAssessmentsForPatient(String patientId) {
    return _aiAssessments.where((a) => a.patientId == patientId).toList();
  }

  AiAssessmentRecord? getLatestAiAssessment(String patientId) {
    final matches = _aiAssessments.where((a) => a.patientId == patientId);
    return matches.isEmpty ? null : matches.first;
  }

  void updatePatientSymptomReport(String patientId, String summary) {
    final patient = getPatientById(patientId);
    if (patient != null && summary.trim().isNotEmpty) {
      patient.lastSymptomReport = summary.trim();
      notifyListeners();
    }
  }

  AiAssessmentRecord recordAiAssessment(String patientId, ClinicalAiResponse response) {
    final record = AiAssessmentRecord(
      id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
      patientId: patientId,
      response: response,
      createdAt: DateTime.now(),
    );
    _aiAssessments.insert(0, record);

    final patient = getPatientById(patientId);
    if (patient != null) {
      final summaryParts = <String>[
        if (response.collectedSummary.isNotEmpty) response.collectedSummary,
        if (response.predictedDisease.isNotEmpty)
          'AI Prediction: ${response.predictedDisease} (${response.confidence.isEmpty ? "Moderate" : response.confidence} confidence)',
      ];
      if (summaryParts.isNotEmpty) {
        patient.lastSymptomReport = summaryParts.join(' | ');
      }
    }
    notifyListeners();
    return record;
  }

  /// Creates an approved ATM dispensing ticket from an AI diagnosis & prescription.
  TestSuggestion createAiPrescriptionTicket({
    required String patientId,
    required ClinicalAiResponse assessment,
    required String code,
    String? recordId,
  }) {
    final rx = assessment.prescription;
    final itemName = rx.hasPrescription
        ? rx.medicationName
        : (assessment.recommendedTest.isNotEmpty && assessment.recommendedTest.toLowerCase() != 'none'
            ? assessment.recommendedTest
            : 'Paracetamol 500mg Tablet');

    final instructionsBuffer = StringBuffer();
    if (rx.dosage.isNotEmpty) instructionsBuffer.write(rx.dosage);
    if (rx.frequency.isNotEmpty) instructionsBuffer.write(' • ${rx.frequency}');
    if (rx.duration.isNotEmpty) instructionsBuffer.write(' for ${rx.duration}');
    if (rx.instructions.isNotEmpty) {
      if (instructionsBuffer.isNotEmpty) instructionsBuffer.write('\n');
      instructionsBuffer.write(rx.instructions);
    }

    final testId = 'ai_rx_${DateTime.now().millisecondsSinceEpoch}';
    final ticket = TestSuggestion(
      id: testId,
      patientId: patientId,
      testType: assessment.predictedDisease.isNotEmpty
          ? 'AI Consult: ${assessment.predictedDisease}'
          : 'AI Clinical Assessment',
      dateSuggested: DateTime.now(),
      notes: assessment.clinicalReasoning.isNotEmpty
          ? assessment.clinicalReasoning
          : 'Generated via Mayo AI Clinical Assessment.',
      status: 'approved',
      prescription: itemName,
      atmCode: code,
      approvalNotes: instructionsBuffer.toString().trim(),
    );

    _testSuggestions.insert(0, ticket);

    final patient = getPatientById(patientId);
    _dispensingLogs.insert(
      0,
      DispensingLog(
        id: 'log_${DateTime.now().millisecondsSinceEpoch}',
        patientName: patient?.name ?? 'Patient ($patientId)',
        medication: itemName,
        atmCode: code,
        timestamp: DateTime.now(),
      ),
    );
    _decrementInventory(itemName);

    if (recordId != null) {
      final idx = _aiAssessments.indexWhere((r) => r.id == recordId);
      if (idx != -1) {
        _aiAssessments[idx].atmCode = code;
        _aiAssessments[idx].linkedTestId = testId;
      }
    }

    notifyListeners();
    return ticket;
  }

  // Dynamic patient profile registration
  void registerPatientProfile({
    required String id,
    required String name,
    required int age,
    required String medicalHistory,
    required String surgicalHistory,
    required String medications,
  }) {
    _patients.add(
      PatientProfile(
        id: id,
        name: name,
        age: age,
        medicalHistory: medicalHistory.isEmpty ? 'None' : medicalHistory,
        surgicalHistory: surgicalHistory.isEmpty ? 'None' : surgicalHistory,
        medications: medications.isEmpty ? 'None' : medications,
        lastSymptomReport: 'Onboarding registration completed successfully.',
      ),
    );
    notifyListeners();
  }

  // Getters
  List<PatientProfile> get patients => List.unmodifiable(_patients);
  List<TestSuggestion> get testSuggestions => _testSuggestions;
  List<InventoryItem> get inventory => _inventory;
  List<DispensingLog> get dispensingLogs => List.unmodifiable(_dispensingLogs);

  ClinicalProvider() {
    // Populate an initial pending test to demonstrate patient dashboard alerts
    _testSuggestions.add(
      TestSuggestion(
        id: 'test_init',
        patientId: 'patient1',
        testType: 'COVID-19 Test',
        dateSuggested: DateTime.now().subtract(const Duration(hours: 4)),
        notes: 'Nurse Sarah suggested this based on your sore throat symptoms. Please run a rapid swab at home.',
      ),
    );
  }

  // Find patient by ID
  PatientProfile? getPatientById(String id) {
    try {
      return _patients.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  // Get test suggestions for a specific patient
  List<TestSuggestion> getTestSuggestionsForPatient(String patientId) {
    return _testSuggestions.where((t) => t.patientId == patientId).toList();
  }

  // 1. Suggest a test (Nurse action)
  void suggestTest(String patientId, String testType, String notes) {
    final String newId = 'test_${DateTime.now().millisecondsSinceEpoch}';
    _testSuggestions.add(
      TestSuggestion(
        id: newId,
        patientId: patientId,
        testType: testType,
        dateSuggested: DateTime.now(),
        notes: notes,
      ),
    );
    notifyListeners();
  }

  // 2. Upload test result photo (Patient action)
  void uploadTestResult(String testId, String photoPath) {
    final testIndex = _testSuggestions.indexWhere((t) => t.id == testId);
    if (testIndex != -1) {
      _testSuggestions[testIndex].photoPath = photoPath;
      _testSuggestions[testIndex].status = 'submitted';
      notifyListeners();
    }
  }

  // 2b. Approve the test KIT (Nurse action) -> ATM code to collect the kit BEFORE the test is taken
  void approveTestKit(String testId, String kitItem, String code) {
    final i = _testSuggestions.indexWhere((t) => t.id == testId);
    if (i == -1) return;
    final test = _testSuggestions[i];
    test.kitItem = kitItem;
    test.kitCode = code;
    final patient = getPatientById(test.patientId);
    _dispensingLogs.insert(
      0,
      DispensingLog(
        id: 'log_${DateTime.now().millisecondsSinceEpoch}',
        patientName: patient?.name ?? 'Unknown Patient',
        medication: kitItem,
        atmCode: code,
        timestamp: DateTime.now(),
      ),
    );
    _decrementInventory(kitItem);
    notifyListeners();
  }

  // 3. Approve and prescribe (Nurse action) -> Generates ATM dispensing code
  void approveTestAndPrescribe(String testId, String prescription, String notes, {String? code}) {
    final testIndex = _testSuggestions.indexWhere((t) => t.id == testId);
    if (testIndex != -1) {
      final test = _testSuggestions[testIndex];
      final patient = getPatientById(test.patientId);

      // Use provided 6-digit code or generate fallback
      final String finalCode = code ?? _generateRandomAtmCode();

      test.status = 'approved';
      test.prescription = prescription;
      test.approvalNotes = notes;
      test.atmCode = finalCode;

      // Add to dispensing logs
      _dispensingLogs.insert(
        0,
        DispensingLog(
          id: 'log_${DateTime.now().millisecondsSinceEpoch}',
          patientName: patient?.name ?? 'Unknown Patient',
          medication: prescription,
          atmCode: finalCode,
          timestamp: DateTime.now(),
        ),
      );

      // Try to decrement inventory for the prescribed medicine/kit
      _decrementInventory(prescription);
      _decrementInventory(test.testType); // Decrement testing kit too

      notifyListeners();
    }
  }

  // 4. Restock an item (Pharma action)
  void restockItem(String name, int quantity) {
    final index = _inventory.indexWhere((i) => i.name.toLowerCase() == name.toLowerCase());
    if (index != -1) {
      _inventory[index].quantity += quantity;
    } else {
      _inventory.add(InventoryItem(name: name, quantity: quantity));
    }
    notifyListeners();
  }

  // Helpers
  String _generateRandomAtmCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // Avoid confusing characters like O, 0, I, 1
    final rnd = Random();
    final buffer = StringBuffer('ATM-');
    for (var i = 0; i < 5; i++) {
      buffer.write(chars[rnd.nextInt(chars.length)]);
    }
    return buffer.toString();
  }

  void _decrementInventory(String name) {
    // Look for loose matches (e.g. if prescription includes "COVID", decrement "COVID-19 Rapid Test Kit")
    final index = _inventory.indexWhere((item) =>
        name.toLowerCase().contains(item.name.toLowerCase()) ||
        item.name.toLowerCase().contains(name.toLowerCase()) ||
        (name.toLowerCase().contains('covid') && item.name.contains('COVID-19')));

    if (index != -1 && _inventory[index].quantity > 0) {
      _inventory[index].quantity--;
    }
  }
}
