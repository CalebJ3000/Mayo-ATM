import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/role_provider.dart';
import '../providers/clinical_provider.dart';
import '../services/atm_pi_service.dart';
import '../widgets/atm_pi_connection_sheet.dart';
import '../theme/app_theme.dart';
import '../widgets/data_state_view.dart';

class PatientDashboard extends StatelessWidget {
  const PatientDashboard({super.key});

  void _handleLogout(BuildContext context) {
    Provider.of<RoleProvider>(context, listen: false).logout();
    Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final roleProvider = Provider.of<RoleProvider>(context);
    final clinicalProvider = Provider.of<ClinicalProvider>(context);
    
    final patientId = roleProvider.currentUser?.username ?? 'patient1';
    final patientName = roleProvider.currentUser?.displayName ?? 'John Doe';
    
    // Fetch test suggestions for this patient
    final myTests = clinicalProvider.getTestSuggestionsForPatient(patientId);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: AppTheme.primary.withOpacity(0.1),
              radius: 18,
              child: const Icon(Icons.person, color: AppTheme.primary, size: 20),
            ),
            const SizedBox(width: AppTheme.space12),
            Text(
              "Hello, $patientName",
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        actions: [
          const AtmPiStatusAction(),
          IconButton(
            icon: const Icon(Icons.logout, color: AppTheme.textSecondary),
            tooltip: "Logout",
            onPressed: () => _handleLogout(context),
          ),
        ],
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
                  // Dashboard Intro Card
                  Container(
                    padding: const EdgeInsets.all(AppTheme.space24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.primary, Color(0xFF0052CC)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: AppTheme.buttonShadow,
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Mayo Clinic Platform",
                          style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: AppTheme.space8),
                        Text(
                          "Report Symptoms & Dispense Medical Kits from ATM Mayo",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTheme.space32),
                  const Text(
                    "Quick Actions",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                  const SizedBox(height: AppTheme.space16),
                  // Grid of buttons
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    crossAxisSpacing: AppTheme.space16,
                    mainAxisSpacing: AppTheme.space16,
                    childAspectRatio: 1.3,
                    children: [
                      _buildQuickAction(
                        context,
                        title: "Report Symptoms",
                        icon: Icons.assignment_outlined,
                        color: AppTheme.primary,
                        onTap: () => Navigator.pushNamed(context, '/symptoms'),
                      ),
                      _buildQuickAction(
                        context,
                        title: "Upload Results",
                        icon: Icons.camera_alt_outlined,
                        color: Colors.teal,
                        onTap: () {
                          // Find a pending/submitted test to upload, or show general info
                          if (myTests.isNotEmpty) {
                            Navigator.pushNamed(
                              context,
                              '/patient-test',
                              arguments: myTests.first.id,
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("No suggested tests active currently.")),
                            );
                          }
                        },
                      ),
                      _buildQuickAction(
                        context,
                        title: "View History",
                        icon: Icons.history_outlined,
                        color: Colors.purple,
                        onTap: () => _showHistoryDialog(context, myTests),
                      ),
                      _buildQuickAction(
                        context,
                        title: "Nearby ATMs",
                        icon: Icons.map_outlined,
                        color: Colors.orange,
                        onTap: () => Navigator.pushNamed(context, '/atm-locator'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.space32),
                  // List of active test suggestions & codes
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Clinical Alerts & Tests",
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      if (myTests.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            "${myTests.length} Active",
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.space16),
                  if (myTests.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: AppTheme.space16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.border),
                        boxShadow: AppTheme.cardShadow,
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.check_circle_outline, size: 48, color: AppTheme.textSecondary),
                          SizedBox(height: AppTheme.space12),
                          Text(
                            "You are all set!",
                            style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textSecondary),
                          ),
                          SizedBox(height: AppTheme.space4),
                          Text(
                            "No test suggestions or active prescriptions.",
                            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: myTests.length,
                      itemBuilder: (context, index) {
                        final test = myTests[index];
                        return _buildTestAlertCard(context, test);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomNavBar(context),
    );
  }

  Widget _buildQuickAction(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppTheme.space16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.border),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestAlertCard(BuildContext context, TestSuggestion test) {
    Color statusColor = Colors.orange;
    String statusText = "Action Required: Upload Result";
    IconData statusIcon = Icons.pending_actions;

    if (test.status == 'pending' && test.kitCode != null) {
      statusText = "Collect your test kit at the ATM, then upload the result";
    }
    if (test.status == 'submitted') {
      statusColor = AppTheme.primary;
      statusText = "Submitted: Awaiting review";
      statusIcon = Icons.hourglass_empty;
    } else if (test.status == 'approved') {
      statusColor = AppTheme.success;
      statusText = "Approved & Prescribed";
      statusIcon = Icons.check_circle_outline;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AppTheme.space16),
      padding: const EdgeInsets.all(AppTheme.space16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: test.status == 'approved' ? AppTheme.primary : AppTheme.border,
          width: test.status == 'approved' ? 1.5 : 1.0,
        ),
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
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(statusIcon, color: statusColor, size: 20),
              ),
              const SizedBox(width: AppTheme.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      test.testType,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios, size: 16, color: AppTheme.textSecondary),
                onPressed: () {
                  Navigator.pushNamed(
                    context,
                    '/patient-test',
                    arguments: test.id,
                  );
                },
              ),
            ],
          ),
          const Divider(color: AppTheme.border, height: 24),
          Text(
            "Notes: ${test.notes}",
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.4),
          ),
          // Test KIT ticket (nurse approved the kit; patient has not uploaded a result yet)
          if (test.status == 'pending' && test.kitCode != null) ...[
            const SizedBox(height: AppTheme.space16),
            Container(
              padding: const EdgeInsets.all(AppTheme.space16),
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primary.withOpacity(0.15)),
              ),
              child: Column(
                children: [
                  const Text(
                    "TEST KIT TICKET",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primary, letterSpacing: 0.8),
                  ),
                  const SizedBox(height: AppTheme.space8),
                  Text(
                    test.kitCode!,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.primary, letterSpacing: 2.0),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Kit: ${test.kitItem ?? ''}",
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    "At the ATM choose Test kit and enter this code. Then take the test and tap this card to upload the result.",
                    style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
          // Approved dispenser card -> ATM Code directly shown to the Patient
          if (test.status == 'approved' && test.atmCode != null) ...[
            const SizedBox(height: AppTheme.space16),
            Container(
              padding: const EdgeInsets.all(AppTheme.space16),
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primary.withOpacity(0.15)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.medication, color: AppTheme.primary, size: 20),
                      SizedBox(width: 8),
                      Text(
                        "ATM DISPENSING TICKET",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primary,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.space12),
                  Text(
                    test.atmCode!,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.primary,
                      letterSpacing: 2.0,
                    ),
                  ),
                  const SizedBox(height: AppTheme.space8),
                  Text(
                    "Prescription: ${test.prescription}",
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    "Enter this code at any ATM Mayo machine to dispense your items.",
                    style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Consumer<AtmPiService>(
                    builder: (ctx, piService, _) {
                      final synced = piService.isCodeSynced(test.atmCode);
                      return synced
                          ? const Row(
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
                          : TextButton.icon(
                              onPressed: () => showAtmPiConnectionSheet(ctx),
                              icon: const Icon(Icons.router_outlined, size: 15, color: AppTheme.primary),
                              label: const Text(
                                "Send Code to ATM Pi",
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            );
                    },
                  ),
                ],
              ),
            ),
          ]
        ],
      ),
    );
  }

  void _showHistoryDialog(BuildContext context, List<TestSuggestion> tests) {
    showDialog(
      context: context,
      builder: (context) {
        ScreenDataState dialogState = ScreenDataState.success;
        bool isFirstLoad = true;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            if (isFirstLoad) {
              isFirstLoad = false;
              // Simulate loading on dialog entry
              Future.delayed(const Duration(milliseconds: 650), () {
                if (context.mounted) {
                  setDialogState(() {
                    dialogState = ScreenDataState.success;
                  });
                }
              });
              dialogState = ScreenDataState.loading;
            }

            void simulateReload() {
              setDialogState(() => dialogState = ScreenDataState.loading);
              Future.delayed(const Duration(milliseconds: 650), () {
                if (context.mounted) {
                  setDialogState(() => dialogState = ScreenDataState.success);
                }
              });
            }

            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "Consultation History",
                    style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary, fontSize: 16),
                  ),
                  IconButton(
                    icon: const Icon(Icons.tune, color: AppTheme.primary, size: 20),
                    tooltip: "Debug State",
                    onPressed: () {
                      setDialogState(() {
                        final nextIdx = (dialogState.index + 1) % ScreenDataState.values.length;
                        dialogState = ScreenDataState.values[nextIdx];
                      });
                    },
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: 320,
                child: DataStateView(
                  state: dialogState,
                  onRetry: simulateReload,
                  skeletonWidget: _buildDialogSkeleton(),
                  emptyWidget: _buildDialogEmptyState(),
                  successWidget: tests.isEmpty
                      ? _buildDialogEmptyState()
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: tests.length,
                          separatorBuilder: (context, index) => const Divider(color: AppTheme.border, height: 1),
                          itemBuilder: (context, index) {
                            final test = tests[index];
                            IconData trailingIcon = Icons.pending_actions;
                            Color statusColor = Colors.orange;
                            if (test.status == 'approved') {
                              trailingIcon = Icons.check_circle_outline;
                              statusColor = AppTheme.success;
                            } else if (test.status == 'submitted') {
                              trailingIcon = Icons.hourglass_empty;
                              statusColor = AppTheme.primary;
                            }

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Container(
                                padding: const EdgeInsets.all(AppTheme.space8),
                                decoration: BoxDecoration(
                                  color: statusColor.withOpacity(0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(trailingIcon, color: statusColor, size: 18),
                              ),
                              title: Text(
                                test.testType,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              subtitle: Text(
                                "Status: ${test.status.toUpperCase()}\nPrescription: ${test.prescription ?? 'None'}",
                                style: const TextStyle(fontSize: 12, height: 1.3),
                              ),
                              isThreeLine: true,
                            );
                          },
                        ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Close", style: TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.bold)),
                )
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildDialogSkeleton() {
    return ListView.builder(
      itemCount: 3,
      padding: EdgeInsets.zero,
      itemBuilder: (context, index) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8.0),
          child: Row(
            children: [
              SkeletonCard(height: 36, width: 36, borderRadius: 18),
              SizedBox(width: AppTheme.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonCard(height: 14, width: 120),
                    SizedBox(height: 6),
                    SkeletonCard(height: 10, width: 180),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDialogEmptyState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history, size: 48, color: AppTheme.textSecondary),
          SizedBox(height: AppTheme.space12),
          Text(
            "No Consultation History",
            style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          SizedBox(height: 4),
          Text(
            "Complete symptoms reports and consults to populate log history.",
            style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavBar(BuildContext context) {
    final roleProvider = Provider.of<RoleProvider>(context, listen: false);
    final clinicalProvider = Provider.of<ClinicalProvider>(context, listen: false);
    final patientId = roleProvider.currentUser?.username ?? 'patient1';
    final patientName = roleProvider.currentUser?.displayName ?? 'John Doe';

    return BottomNavigationBar(
      backgroundColor: Colors.white,
      selectedItemColor: AppTheme.primary,
      unselectedItemColor: AppTheme.textSecondary,
      showUnselectedLabels: true,
      currentIndex: 0, // Home active
      type: BottomNavigationBarType.fixed,
      onTap: (index) {
        if (index == 1) {
          Navigator.pushNamed(context, '/chat'); // Mayo Bot chat screen
        } else if (index == 2) {
          _showHistoryDialog(context, clinicalProvider.getTestSuggestionsForPatient(patientId));
        } else if (index == 3) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Profile details: $patientName (Patient). Use Logout in header.")),
          );
        }
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
        BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: "Mayo Bot"),
        BottomNavigationBarItem(icon: Icon(Icons.history), label: "History"),
        BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: "Profile"),
      ],
    );
  }
}
