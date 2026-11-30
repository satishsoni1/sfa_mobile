import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../data/services/api_service.dart';
import '../../providers/auth_provider.dart';
import 'create_tour_plan_screen.dart';
import 'tour_plan_campaign_summary_screen.dart';
import 'tour_plan_review_screen.dart';

class RouteTourPlanScreen extends StatefulWidget {
  final int? initialSubordinateId;
  final bool autoOpenReviewMonth;
  final String? initialMonth; // e.g., '2026-04'

  const RouteTourPlanScreen({
    super.key, 
    this.initialSubordinateId, 
    this.autoOpenReviewMonth = false,
    this.initialMonth,
  });

  @override
  State<RouteTourPlanScreen> createState() => _RouteTourPlanScreenState();
}

class _RouteTourPlanScreenState extends State<RouteTourPlanScreen> {
  DateTime _selectedDate = DateTime.now();
  List<dynamic> _subordinates = [];
  dynamic _selectedSubordinate; // Null = Myself
  bool _isLoading = false;

  Map<String, dynamic> _monthlyPlans = {};
  String _monthStatus = 'Draft'; // NEW: Tracks the status of the entire month
  bool _isCampaignTpEligible = true;
  Map<String, dynamic>? _campaignValidationSummary;
  bool _isLoadingSummary = false;

  final Color _primaryColor = const Color(0xFF2E3192);
  final Color _bgColor = const Color(0xFFF4F6F9);
  final ApiService _api = ApiService();

  final Color _pendingColor = const Color(0xFFFFA726);
  final Color _approvedColor = const Color(0xFF66BB6A);
  final Color _rejectedColor = const Color(0xFFEF5350);

  @override
  void initState() {
    super.initState();
    if (widget.initialMonth != null) {
      try {
        final parts = widget.initialMonth!.split('-');
        if (parts.length >= 2) {
          _selectedDate = DateTime(int.parse(parts[0]), int.parse(parts[1]));
        }
      } catch (_) {}
    }
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      _subordinates = await _api.getSubordinates(
        month: _selectedDate.month,
        year: _selectedDate.year,
      );
      
      if (widget.initialSubordinateId != null) {
        try {
          _selectedSubordinate = _subordinates.firstWhere((sub) => sub['id'] == widget.initialSubordinateId);
        } catch (_) {}
      }

      await _fetchMonthlyPlans();
      
      if (widget.autoOpenReviewMonth && mounted) {
        _openReviewMonth();
      }
    } catch (e) {
      debugPrint("Error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadSubordinatesForMonth(DateTime monthDate) async {
    try {
      final subs = await _api.getSubordinates(
        month: monthDate.month,
        year: monthDate.year,
      );
      if (mounted) {
        setState(() {
          _subordinates = subs;
          if (_selectedSubordinate != null) {
            final stillPresent = _subordinates.any((sub) => sub['id'] == _selectedSubordinate['id']);
            if (!stillPresent) {
              _selectedSubordinate = null;
            }
          }
        });
      }
    } catch (e) {
      debugPrint("Error loading subordinates for month: $e");
    }
  }

  Future<void> _openReviewMonth() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TourPlanReviewScreen(
          currentMonth: _selectedDate,
          monthlyPlans: _monthlyPlans,
          monthStatus: _monthStatus, 
          userId: _selectedSubordinate?['id'],
          isCampaignTpEligible: _isCampaignTpEligible,
          subordinates: _subordinates,
        ),
      ),
    );
    if (result == true) _fetchMonthlyPlans();
  }

  // --- API CALL ---
  Future<void> _fetchMonthlyPlans() async {
    setState(() => _isLoading = true);
    try {
      final response = await _api.getMonthlyAreaPlans(
        _selectedDate,
        userId: _selectedSubordinate?['id'],
        employeeId: _currentEmployeeId,
      );
      if (mounted) {
        setState(() {
          _monthStatus = response['month_status'] ?? 'Draft';
          
          // Parse is_campaign_tp_eligible (default true, but false if explicitly false)
          bool isEligible = true;
          if (response.containsKey('is_campaign_tp_eligible')) {
            final val = response['is_campaign_tp_eligible'];
            if (val is bool) {
              isEligible = val;
            } else if (val is int) {
              isEligible = val == 1;
            } else if (val is String) {
              isEligible = val.toLowerCase() == 'true' || val == '1';
            }
          } else if (response.containsKey('campaign_tp_enabled')) {
            final val = response['campaign_tp_enabled'];
            if (val is bool) {
              isEligible = val;
            } else if (val is int) {
              isEligible = val == 1;
            } else if (val is String) {
              isEligible = val.toLowerCase() == 'true' || val == '1';
            }
          }
          _isCampaignTpEligible = isEligible;

          var plansData = response['plans'];
          
          if (plansData == null) {
            _monthlyPlans = {}; 
          } else if (plansData is Map) {
            _monthlyPlans = Map<String, dynamic>.from(plansData);
          } else if (plansData is List) {
            _monthlyPlans = {};
            for (var item in plansData) {
              if (item is Map) {
                final d = item['plan_date']?.toString() ?? item['date']?.toString();
                if (d != null && d.isNotEmpty) {
                  _monthlyPlans[d] = item;
                }
              }
            }
          }
        });
      }
    } catch (e) {
      debugPrint("Failed to fetch plans: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
    // Fetch campaign validation summary in parallel only if eligible
    if (_isCampaignTpEligible) {
      _fetchCampaignSummary();
    } else {
      if (mounted) {
        setState(() {
          _campaignValidationSummary = null;
          _isLoadingSummary = false;
        });
      }
    }
  }

  int? get _currentEmployeeId {
    if (_selectedSubordinate != null && _selectedSubordinate['id'] != null) {
      return int.tryParse(_selectedSubordinate['id'].toString());
    }
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    return user?.employeeId;
  }

  Future<void> _fetchCampaignSummary() async {
    if (!_isCampaignTpEligible) return;
    final empId = _currentEmployeeId;
    if (empId == null) return;
    setState(() => _isLoadingSummary = true);
    try {
      final monthStr = DateFormat('yyyy-MM').format(_selectedDate);
      final res = await _api.fetchTourPlanCampaignValidation(
        employeeId: empId,
        month: monthStr,
      );
      if (mounted) {
        setState(() {
          if (res['success'] == true && res['data'] != null) {
            _campaignValidationSummary = res;
          } else {
            _campaignValidationSummary = null;
          }
          _isLoadingSummary = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching campaign summary: $e");
      if (mounted) setState(() => _isLoadingSummary = false);
    }
  }

  void _openCampaignSummary() async {
    if (!_isCampaignTpEligible) return;
    final empId = _currentEmployeeId;
    if (empId == null) return;
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    final String myName = user != null ? "${user.firstName} ${user.lastName ?? ''}".trim() : "My Territory";
    final empName = _selectedSubordinate?['name']?.toString() ??
        (myName.isNotEmpty ? myName : "My Territory");

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TourPlanCampaignSummaryScreen(
          employeeId: empId,
          employeeName: empName,
          month: _selectedDate,
          initialData: _campaignValidationSummary,
        ),
      ),
    );
    _fetchMonthlyPlans();
  }

  @override
  Widget build(BuildContext context) {
    String dateKey = DateFormat('yyyy-MM-dd').format(_selectedDate);
    var todaysPlan = _monthlyPlans[dateKey];
    bool isManagerView = _selectedSubordinate != null;

    // The month is locked if it's pending approval or already approved.
    bool isMonthLocked = _monthStatus == 'Pending' || _monthStatus == 'Approved';

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _primaryColor,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Monthly Tour Plan",
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            Text(
              _selectedSubordinate?['name'] ?? "My Territory",
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (_isCampaignTpEligible)
            IconButton(
              icon: const Icon(Icons.analytics_outlined, color: Colors.white),
              onPressed: _openCampaignSummary,
              tooltip: "Campaign & Call Summary",
            ),
          if (_subordinates.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.people_alt, color: Colors.white),
              onPressed: _showSubordinatePicker,
              tooltip: "Select Team Member",
            ),
        ],
      ),
      body: Column(
        children: [
          _buildMonthHeaderAndReviewBtn(),
          
          // Month Status Banner
          if (_monthStatus != 'Draft')
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              color: _monthStatus == 'Approved' 
                  ? Colors.green.shade50 
                  : (_monthStatus == 'Pending' ? Colors.orange.shade50 : Colors.red.shade50),
              child: Center(
                child: Text(
                  "Month Plan Status: ${_monthStatus.toUpperCase()}",
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    color: _monthStatus == 'Approved' 
                        ? Colors.green.shade800 
                        : (_monthStatus == 'Pending' ? Colors.orange.shade800 : Colors.red.shade800),
                  ),
                ),
              ),
            ),

          // Quick Pill Banner for Campaign & Call Summary
          if (_isCampaignTpEligible)
            _buildCampaignSummaryQuickPill(),

          _buildDateStrip(),

          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: _primaryColor))
                : _buildDailyPlanView(todaysPlan),
          ),
        ],
      ),
      
      floatingActionButton: (isManagerView || (isMonthLocked && (todaysPlan == null || (todaysPlan['is_day_unlocked'] != true && todaysPlan['is_editable'] != true))))
          ? null 
          : FloatingActionButton.extended(
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CreateRouteTourPlanScreen(
                      date: _selectedDate,
                      userId: _selectedSubordinate?['id'],
                      userName: _selectedSubordinate?['name'] ?? "Myself",
                      existingData: todaysPlan,
                      isCampaignTpEligible: _isCampaignTpEligible,
                    ),
                  ),
                );
                if (result == true) _fetchMonthlyPlans();
              },
              backgroundColor: (isMonthLocked && todaysPlan?['is_day_unlocked'] == true)
                  ? Colors.green.shade700
                  : _primaryColor,
              icon: Icon(
                (isMonthLocked && todaysPlan?['is_day_unlocked'] == true)
                    ? Icons.lock_open
                    : Icons.map,
                color: Colors.white,
              ),
              label: Text(
                todaysPlan != null ? "Edit Plan" : "Plan Day",
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
    );
  }

  Widget _buildMonthHeaderAndReviewBtn() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<DateTime>(
              value: DateTime(_selectedDate.year, _selectedDate.month, 1),
              icon: const Icon(Icons.arrow_drop_down, color: Colors.black87),
              isDense: true,
              items: [
                // Generate a list of months: 3 months ago up to 1 month in advance
                for (int i = -3; i <= 1; i++)
                  DateTime(DateTime.now().year, DateTime.now().month + i, 1)
              ].map((date) {
                return DropdownMenuItem<DateTime>(
                  value: date,
                  child: Text(
                    DateFormat('MMMM yyyy').format(date),
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                );
              }).toList(),
              onChanged: (newMonth) async {
                if (newMonth != null) {
                  setState(() {
                    // Switch to the 1st of the selected month
                    _selectedDate = newMonth;
                  });
                  await _loadSubordinatesForMonth(newMonth);
                  _fetchMonthlyPlans();
                }
              },
            ),
          ),
          ElevatedButton.icon(
            onPressed: _openReviewMonth,
            icon: const Icon(Icons.fact_check_outlined, size: 20),
            label: Text(
              "Review Month",
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCampaignSummaryQuickPill() {
    if (_isLoadingSummary && _campaignValidationSummary == null) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF4A148C)),
            ),
            SizedBox(width: 8),
            Text(
              "Validating campaign targets...",
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    if (_campaignValidationSummary == null) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        child: InkWell(
          onTap: _openCampaignSummary,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF4A148C).withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 18),
                const SizedBox(width: 8),
                Text(
                  "Campaign & Call Summary",
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF4A148C),
                  ),
                ),
                const Spacer(),
                Text(
                  "Tap to view ›",
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF4A148C),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final data = _campaignValidationSummary!['data'] as Map<String, dynamic>? ?? {};
    final summary = data['summary'] as Map<String, dynamic>? ?? {};
    final bool isValid = summary['is_valid'] == true || _campaignValidationSummary!['is_valid'] == true;
    final int plannedCalls = int.tryParse(summary['planned_calls']?.toString() ?? '0') ?? 0;
    final int expectedCalls = int.tryParse(summary['expected_calls']?.toString() ?? '0') ?? 0;
    final int targetDrs = int.tryParse(summary['target_doctors_count']?.toString() ?? '0') ?? 0;
    final int uniqueDrs = int.tryParse(summary['unique_doctors_planned']?.toString() ?? '0') ?? 0;
    final int campCount = int.tryParse(summary['campaigns_count']?.toString() ?? '0') ?? 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _openCampaignSummary,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isValid ? const Color(0xFFFAF5FC) : const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isValid ? const Color(0xFFBA68C8).withValues(alpha: 0.4) : Colors.orange.shade300,
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: isValid ? Colors.green.shade50 : Colors.orange.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isValid ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                    size: 16,
                    color: isValid ? Colors.green.shade700 : Colors.orange.shade900,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: isValid ? Colors.green.shade100 : Colors.orange.shade200,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              isValid ? "VALID" : "ISSUES",
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: isValid ? Colors.green.shade900 : Colors.orange.shade900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              "Calls: $plannedCalls/$expectedCalls • $uniqueDrs/$targetDrs Drs • $campCount Campaigns",
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade900,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Tap to view detailed campaign & call breakdown ›",
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF4A148C),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: Color(0xFF4A148C),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDateStrip() {
    int daysInMonth = DateTime(_selectedDate.year, _selectedDate.month + 1, 0).day;
    return SizedBox(
      height: 90,
      child: Stack(
        children: [
          Container(
      height: 90,
      color: Colors.white,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: daysInMonth,
        itemBuilder: (context, index) {
          final date = DateTime(_selectedDate.year, _selectedDate.month, index + 1);
          final isSelected = DateUtils.isSameDay(date, _selectedDate);

          String dKey = DateFormat('yyyy-MM-dd').format(date);
          final planData = _monthlyPlans[dKey];
          bool hasPlan = planData != null;
          bool hasCampaign = _isCampaignTpEligible && planData != null &&
              (planData['has_campaign'] == true ||
                  (planData['campaigns'] is List && (planData['campaigns'] as List).isNotEmpty) ||
                  planData['campaign_id'] != null);
          bool isDayUnlocked = planData != null && planData['is_day_unlocked'] == true;
          
          Color dotColor = Colors.transparent;
          if (hasPlan) {
             // If month is approved, all dots are green. Otherwise grey for draft.
             dotColor = _monthStatus == 'Approved' ? Colors.green : (_monthStatus == 'Pending' ? Colors.orange : Colors.grey);
          }

          return GestureDetector(
            onTap: () => setState(() => _selectedDate = date),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 55,
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? _primaryColor : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? _primaryColor : Colors.grey.shade200,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    DateFormat('EEE').format(date).toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      color: isSelected ? Colors.white70 : Colors.grey,
                    ),
                  ),
                  Text(
                    DateFormat('dd').format(date),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (hasCampaign) ...[
                        const SizedBox(width: 2),
                        Icon(Icons.campaign, size: 9, color: isSelected ? Colors.amberAccent : const Color(0xFF7B1FA2)),
                      ],
                      if (isDayUnlocked) ...[
                        const SizedBox(width: 2),
                        Icon(Icons.lock_open, size: 9, color: isSelected ? Colors.greenAccent : Colors.green),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
            ),
          ),

          // ── Scroll hint arrow on the right edge ───────────────────────────
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                width: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.white.withOpacity(0.0),
                      Colors.white.withOpacity(0.85),
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: _primaryColor.withOpacity(0.7),
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyPlanView(dynamic plan) {
    if (plan == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.event_busy, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              "No Activity planned for this day.",
              style: GoogleFonts.poppins(color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    bool isActivity = plan['type'] == 'activity';
    bool hasCampaign = _isCampaignTpEligible && (plan['has_campaign'] == true ||
        (plan['campaigns'] is List && (plan['campaigns'] as List).isNotEmpty) ||
        plan['campaign_id'] != null);
    bool isDayUnlocked = plan['is_day_unlocked'] == true;
    final List<String> workedWithNames = extractWorkedWithTerritoryNames(
      plan,
      _subordinates,
      selfLabel: "My Territory (Self)",
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (isDayUnlocked)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_open, color: Colors.green.shade800, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Date-Wise Unlock Active", style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: Colors.green.shade900, fontSize: 13)),
                      Text("This date is open for modifications.", style: TextStyle(color: Colors.green.shade800, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),

        if (hasCampaign) ...[
          if (plan['campaigns'] is List && (plan['campaigns'] as List).isNotEmpty)
            for (var c in (plan['campaigns'] as List))
              Builder(
                builder: (_) {
                  if (c is! Map) return const SizedBox.shrink();
                  final String cName = c['campaign_name']?.toString() ?? 'Campaign #${c['campaign_id'] ?? ''}';
                  final List docsList = c['doctors'] is List ? (c['doctors'] as List) : [];
                  final List<String> docNames = [];
                  for (var d in docsList) {
                    if (d is Map) {
                      final name = d['doctor_name']?.toString() ?? d['name']?.toString();
                      if (name != null && name.trim().isNotEmpty) {
                        docNames.add(name.trim());
                      }
                    } else if (d != null && d.toString().trim().isNotEmpty) {
                      docNames.add(d.toString().trim());
                    }
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3E5F5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF7B1FA2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 24),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                cName,
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF4A148C),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4A148C),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                docNames.isNotEmpty
                                    ? "${docNames.length} ${docNames.length == 1 ? 'Call' : 'Calls'}"
                                    : "Campaign Day",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (docNames.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: docNames.map((name) {
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFBA68C8)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.purple.withValues(alpha: 0.08),
                                      blurRadius: 2,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.person, size: 12, color: Color(0xFF4A148C)),
                                    const SizedBox(width: 4),
                                    Text(
                                      name,
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF4A148C),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              )
          else
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF3E5F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF7B1FA2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          plan['activity_name'] ?? (plan['campaign_name'] ?? "Campaign Field Work"),
                          style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: const Color(0xFF4A148C), fontSize: 13),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFF4A148C), borderRadius: BorderRadius.circular(12)),
                        child: const Text("Campaign Day", style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  if (plan['campaign_id'] != null) ...[
                    const SizedBox(height: 4),
                    Text("Campaign ID: #${plan['campaign_id']}", style: TextStyle(color: Colors.purple.shade900, fontSize: 11)),
                  ],
                ],
              ),
            ),
        ],

        if (isActivity)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.blue.shade100),
            ),
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.event_note, size: 40, color: Colors.blue),
                  const SizedBox(height: 12),
                  Text(
                    "Planned Activity",
                    style: GoogleFonts.poppins(color: Colors.blue.shade700),
                  ),
                  Text(
                    plan['activity_name'] ?? 'Unknown Activity',
                    style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...[
          if (workedWithNames.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.handshake, size: 17, color: _primaryColor),
                      const SizedBox(width: 6),
                      Text(
                        "Working With / Territories",
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _primaryColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: workedWithNames.map((name) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.person_outline, size: 13, color: _primaryColor),
                            const SizedBox(width: 4),
                            Text(
                              name,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _primaryColor,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
          Text(
            "Planned Areas",
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 12),
          if (plan['areas'] != null && (plan['areas'] as List).isNotEmpty)
            ...List.generate((plan['areas'] as List).length, (index) {
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.green.shade50,
                    child: const Icon(Icons.location_on, color: Colors.green),
                  ),
                  title: Text(
                    plan['areas'][index],
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                ),
              );
            })
          else
            Text(
              "No specific areas selected.",
              style: TextStyle(
                color: Colors.grey.shade500,
                fontStyle: FontStyle.italic,
              ),
            ),
        ],

        if (plan['remark'] != null && plan['remark'].toString().trim().isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.format_quote, size: 20, color: Colors.orange.shade800),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Daily Remark",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange.shade800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        plan['remark'],
                        style: TextStyle(color: Colors.orange.shade900, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _onSubordinateChanged(dynamic sub) {
    setState(() {
      _selectedSubordinate = sub;
      _monthlyPlans = {};
      _monthStatus = 'Draft';
    });
    _fetchMonthlyPlans();
  }

  void _showSubordinatePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _SubordinateSearchSheet(
        subordinates: _subordinates,
        selectedSubordinate: _selectedSubordinate,
        primaryColor: _primaryColor,
        approvedColor: _approvedColor,
        pendingColor: _pendingColor,
        rejectedColor: _rejectedColor,
        onSelect: (sub) {
          _onSubordinateChanged(sub);
        },
      ),
    );
  }
}

// =========================================================================
// CUSTOM SUBORDINATE SEARCH BOTTOM SHEET
// =========================================================================

class _SubordinateSearchSheet extends StatefulWidget {
  final List<dynamic> subordinates;
  final dynamic selectedSubordinate;
  final Function(dynamic) onSelect;
  final Color primaryColor;
  final Color approvedColor;
  final Color pendingColor;
  final Color rejectedColor;

  const _SubordinateSearchSheet({
    required this.subordinates,
    this.selectedSubordinate,
    required this.onSelect,
    required this.primaryColor,
    required this.approvedColor,
    required this.pendingColor,
    required this.rejectedColor,
  });

  @override
  State<_SubordinateSearchSheet> createState() =>
      _SubordinateSearchSheetState();
}

class _SubordinateSearchSheetState extends State<_SubordinateSearchSheet> {
  String _searchQuery = "";
  late List<dynamic> _filteredList;

  @override
  void initState() {
    super.initState();
    _filteredList = widget.subordinates;
  }

  void _filter(String query) {
    setState(() {
      _searchQuery = query;
      _filteredList = widget.subordinates.where((sub) {
        final name = sub['name']?.toString().toLowerCase() ?? '';
        return name.contains(query.toLowerCase());
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75, // 75% height for better search experience
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Header & Drag Handle
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Column(
              children: [
                Container(
                  height: 4,
                  width: 40,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Select Team Member",
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Search TextField
                TextField(
                  onChanged: _filter,
                  decoration: InputDecoration(
                    hintText: "Search name...",
                    prefixIcon: Icon(Icons.search, color: widget.primaryColor),
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // List View
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _filteredList.length + 1, // +1 for "Myself"
              itemBuilder: (context, index) {
                if (index == 0) {
                  // "Myself" Option at the top
                  if (_searchQuery.isNotEmpty && !"myself".contains(_searchQuery.toLowerCase())) {
                    return const SizedBox.shrink();
                  }
                  bool isSelected = widget.selectedSubordinate == null;
                  return _buildSubordinateTile(
                    name: "Myself",
                    subtitle: "My Territory",
                    isSelected: isSelected,
                    hasPlan: false,
                    onTap: () {
                      Navigator.pop(context);
                      widget.onSelect(null);
                    },
                  );
                }

                var sub = _filteredList[index - 1];
                bool isSelected = widget.selectedSubordinate?['id'] == sub['id'];

                return _buildSubordinateTile(
                  name: sub['name']?.toString() ?? 'Unknown',
                  subtitle: sub['designation']?.toString() ?? 'Team Member',
                  imageUrl: sub['photo']?.toString(),
                  isSelected: isSelected,
                  hasPlan: sub['has_plan'] == true,
                  statusLabel: sub['plan_status']?.toString() ?? '',
                  onTap: () {
                    Navigator.pop(context);
                    widget.onSelect(sub);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubordinateTile({
    required String name,
    required String subtitle,
    String? imageUrl,
    required bool isSelected,
    required bool hasPlan,
    String statusLabel = '',
    required VoidCallback onTap,
  }) {
    Color statusColor = Colors.grey;
    if (statusLabel.toLowerCase() == 'approved') statusColor = widget.approvedColor;
    if (statusLabel.toLowerCase() == 'pending') statusColor = widget.pendingColor;
    if (statusLabel.toLowerCase() == 'rejected') statusColor = widget.rejectedColor;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected ? widget.primaryColor.withOpacity(0.05) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? widget.primaryColor : Colors.grey.shade200,
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Stack(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: Colors.grey.shade100,
              backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
              child: imageUrl == null
                  ? Icon(Icons.person, color: Colors.grey.shade400)
                  : null,
            ),
            if (hasPlan)
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check_circle, size: 16, color: statusColor),
                ),
              ),
          ],
        ),
        title: Text(
          name,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            color: isSelected ? widget.primaryColor : Colors.black87,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade600),
        ),
        trailing: hasPlan && statusLabel.isNotEmpty
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor.withOpacity(0.3)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}