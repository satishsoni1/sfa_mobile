import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:universal_html/html.dart'
    as html; // Safe cross-platform HTML handler

// --- SCREENS ---
import 'package:zforce/presentation/chat/chat_screen.dart';
import 'package:zforce/presentation/doctor_list/chemist_list_screen.dart';
import 'package:zforce/presentation/doctor_list/doctor_selection_screen.dart';
import 'package:zforce/presentation/expense/ExpenseScreen.dart';
import 'package:zforce/presentation/expense/ExpenseSummaryScreen.dart';
import 'package:zforce/presentation/expense/ExpenseManagerScreen.dart';
import 'package:zforce/presentation/doctor_brand/doctor_brand_screen.dart';
import 'package:zforce/presentation/doctor_brand/brand_dr_mapping_screen.dart';
import 'package:zforce/presentation/doctor_brand/doctor_brand_priority_screen.dart';
import 'package:zforce/presentation/leave/leave_list_screen.dart';
import 'package:zforce/presentation/master/data_upload_screen.dart';
import 'package:zforce/presentation/master/attendance_report_screen.dart';
import 'package:zforce/presentation/master/reports_dashboard_screen.dart';
import 'package:zforce/presentation/route_wise_plan/tour_plan_screen.dart';
import 'package:zforce/presentation/sample/SampleDistributionScreen.dart';
import 'package:zforce/presentation/support/support_screen.dart';
import 'package:zforce/presentation/login/change_password_screen.dart';
import 'package:zforce/presentation/login/login_screen.dart';
import '../bba/bba_main_screen.dart';
import '../chemist/chemist_main_screen.dart';

import '../campaign/campaign_list_screen.dart';
import '../doctor_list/doctor_list_screen.dart';
import '../doctor_list/add_doctor_screen.dart';
import '../doctor_list/doctor_master_screen.dart';
import '../new_dr_master/new_dr_master_screen.dart';
import '../reporting/ManagerJointWorkScreen.dart';
import '../reporting/TeamTerritoryScreen.dart';
import 'external_links_screen.dart';
import '../reporting/daily_report_screen.dart';
import '../reporting/nfw_report_screen.dart';
import '../dcr/dcr_unlock_request_screen.dart';

// NEW IMPORT FOR CHEMIST REPORTING
import '../reporting/chemist_reporting_screen.dart';
// (Make sure to adjust the import path above to wherever you saved the new file)

// --- CLM MODULE ---
import '../clm/clm_home_screen.dart';
import '../../providers/clm_provider.dart';

// --- AI HUB MODULE ---
import '../ai_hub/ai_hub_screen.dart';
import '../ai_hub/ai_sales_assistant_screen.dart';
import '../ai_hub/ai_product_performance_screen.dart';
import '../ai_hub/ai_doctor_review_screen.dart';

// --- PROVIDERS & SERVICES ---
import '../../providers/report_provider.dart';
import '../../providers/auth_provider.dart';
import '../../data/services/api_service.dart';
import '../../data/models/user_model.dart';
import '../webview/internal_webview_screen.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:url_launcher/url_launcher.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // --- APP VERSION (Update this manually before every new build) ---
  static const String CURRENT_APP_VERSION = "1.0.79";

  // --- STATE ---
  bool _isCheckedIn = false;
  DateTime? _checkInTime;
  String _statusText = "Loading...";
  bool _isLoadingAction = false;
  bool _isRefreshing = false;
  bool? _attendanceWebDcrAllowed;
  Map<String, dynamic>? _dcrAccess;

  // Expense Data
  String _expClaimed = "0";
  String _expPending = "0";

  // DCR Requests (notification inbox)
  List<Map<String, dynamic>> _dcrRequests = [];
  bool _isFetchingDcrSheet = false;
  bool _toShowSobixo = false;
  bool _toShowDcrApproval = false;

  Timer? _timer;
  String _elapsedTime = "00:00";

  // --- COLORS ---
  final Color primaryColor = const Color(0xFF4A148C);
  final Color accentColor = const Color(0xFF7B1FA2);
  final Color bgColor = const Color(0xFFF4F6F9);

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInitialData();
      _checkInitialDeepLink();
      if (kIsWeb) {
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        authProvider.onForegroundMessage = _showFcmForegroundSnackbar;
      }
    });
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (timer) => _updateElapsed(),
    );
  }

  void _checkInitialDeepLink() {
    if (kIsWeb) {
      final uri = Uri.base;
      if (uri.queryParameters.containsKey('request_type')) {
        final reqType = uri.queryParameters['request_type']?.toUpperCase();
        final empIdStr = uri.queryParameters['employee_id'];
        
        if (reqType != null && empIdStr != null) {
          int? empId = int.tryParse(empIdStr);
          if (empId != null) {
            final mockRequest = {
              'request_type': reqType,
              'employee_id': empId
               };
            _handleRequestClick(mockRequest);
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _showFcmForegroundSnackbar(RemoteMessage message) {
    if (!mounted) return;
    final title = message.notification?.title ?? 'New Notification';
    final body = message.notification?.body ?? '';
    
    final String? imageUrl = message.notification?.android?.imageUrl ??
        message.notification?.apple?.imageUrl ??
        message.notification?.web?.image ??
        message.data['image'] ??
        message.data['image_url'];

    final String? actionUrl = message.data['url'] ?? message.data['link'];

    final overlay = Overlay.of(context);
    late OverlayEntry overlayEntry;
    bool isDismissed = false;

    void dismiss() {
      if (!isDismissed) {
        isDismissed = true;
        overlayEntry.remove();
      }
    }

    overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 10,
        left: 16,
        right: 16,
        child: Material(
          color: Colors.transparent,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: -100.0, end: 0.0),
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutBack,
            builder: (context, value, child) {
              return Transform.translate(
                offset: Offset(0, value),
                child: child,
              );
            },
            child: GestureDetector(
              onTap: () async {
                dismiss();
                if (actionUrl != null && actionUrl.isNotEmpty) {
                  final uri = Uri.parse(actionUrl);
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                }
              },
              onVerticalDragUpdate: (details) {
                if (details.primaryDelta! < -5) dismiss();
              },
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(
                    color: const Color(0xFF4A148C).withOpacity(0.2),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: 4, color: const Color(0xFF4A148C)),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.notifications_active,
                                      color: Color(0xFF4A148C),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: Colors.black87,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: dismiss,
                                      child: const Icon(
                                        Icons.close,
                                        size: 18,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                                if (body.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    body,
                                    style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 13,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                if (imageUrl != null &&
                                    imageUrl.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      imageUrl,
                                      height: 120,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(overlayEntry);
    Future.delayed(const Duration(seconds: 6), dismiss);
  }


  Future<void> _loadInitialData() async {
    if (!mounted) return;
    setState(() => _isRefreshing = true);

    final reportProvider = Provider.of<ReportProvider>(context, listen: false);
    final apiService = ApiService();

    try {
      // 1. Parallel Data Fetching
      await Future.wait([
        reportProvider.fetchTodayData(),
        _fetchAttendance(apiService),
        _fetchExpenseSummary(apiService),
        _fetchDcrRequests(apiService),
      ]);
    } catch (e) {
      if (mounted) setState(() => _statusText = "Offline");
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  // --- VERSION CONTROL LOGIC ---
  Future<void> _checkAppVersion(ApiService api) async {
    if (!kIsWeb) return;

    try {
      final serverVersion = await api.getServerAppVersion();

      if (serverVersion != null && serverVersion != CURRENT_APP_VERSION) {
        if (mounted) _showUpdatePopup();
      }
    } catch (e) {
      debugPrint("Version check failed: $e");
    }
  }

  void _showUpdatePopup() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => WillPopScope(
        onWillPop: () async => false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(Icons.system_update, color: Colors.blue, size: 28),
              const SizedBox(width: 10),
              const Text(
                "Update Available",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: const Text(
            "A new version of the system has been released. Please refresh the app to clear your cache and apply the latest features.",
            style: TextStyle(color: Colors.black87, height: 1.5),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  if (kIsWeb) {
                    html.window.location.reload();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text(
                  "Refresh App Now",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _fetchAttendance(ApiService api) async {
    try {
      final statusData = await api.getAttendanceStatus();
      if (!mounted) return;
      final status = statusData['status'];
      final data = statusData['data'];
      final employee = statusData['employee'];
      final webDcrAllowed =
          data is Map<String, dynamic> && data.containsKey('is_web_dcr_allowed')
          ? _flagEnabled(data['is_web_dcr_allowed'])
          : (employee is Map<String, dynamic>
                ? _flagEnabled(employee['is_web_dcr_allowed'])
                : null);

      setState(() {
        if (webDcrAllowed != null) {
          _attendanceWebDcrAllowed = webDcrAllowed;
        }
        if (status == 'Working' || status == 'On Break') {
          _isCheckedIn = true;
          _checkInTime = data != null && data['check_in_time'] != null
              ? DateTime.tryParse(data['check_in_time'].toString())
              : DateTime.now();
          _statusText = "On Duty";
        } else if (status == 'Checked Out') {
          _isCheckedIn = false;
          _checkInTime = null;
          _statusText = "Day Ended";
        } else {
          _isCheckedIn = false;
          _checkInTime = null;
          _statusText = "Not Started";
        }
        _updateElapsed();
      });
    } catch (e) {
      // Handle silently
    }
  }

  bool _flagEnabled(dynamic value) {
    return value == 1 || value == true || value?.toString() == '1';
  }

  Future<void> _fetchDcrRequests(ApiService api) async {
    try {
      final user = Provider.of<AuthProvider>(context, listen: false).user;
      if (user == null) return;

      final enriched = await api.fetchDcrRequestsEnriched(
        employeeId: user.employeeId,
      );
      if (!mounted) return;

      // 1. Extract the requests list for the notification badge 
      final data = enriched['data'];
      List<Map<String, dynamic>> requests = [];
      if (data is Map<String, dynamic>) {
        final raw = data['requests'];
        if (raw is List) {
          requests = raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }

        // 2. Extract dcr_access permission flags merged by the server 
        final dcrAccess = data['dcr_access'];
        if (dcrAccess is Map) {
          final dcrMap = Map<String, dynamic>.from(dcrAccess);
          final webAllowed = _flagEnabled(dcrMap['is_web_dcr_allowed']);
          if (mounted) {
            setState(() {
              _dcrAccess = dcrMap;
              _attendanceWebDcrAllowed = webAllowed;
            });
          }
        }

        // 3. Extract version bundled into this response and check for update 
        final serverVersion = data['vesion']?.toString()             ??
            data['version']?.toString();   
        if (kIsWeb &&
            serverVersion != null &&
            serverVersion != CURRENT_APP_VERSION) {
          if (mounted) _showUpdatePopup();
        }
      }

      // 4. Extract to_show_sobixo campaign eligibility flag
      final dynamic sobixoFlag = (data is Map ? data['to_show_sobixo'] : null) ??
          enriched['to_show_sobixo'];
      final bool toShowSobixo = _flagEnabled(sobixoFlag);

      // 5. Extract to_show_dcr_approval visibility flag
      final dynamic dcrAccessObj = data is Map ? data['dcr_access'] : null;
      final dynamic dcrApprovalFlag =
          (data is Map ? data['to_show_dcr_approval'] : null) ??
              (dcrAccessObj is Map ? dcrAccessObj['to_show_dcr_approval'] : null) ??
              enriched['to_show_dcr_approval'];
      final bool toShowDcrApproval = _flagEnabled(dcrApprovalFlag);

      setState(() {
        _dcrRequests = requests;
        _toShowSobixo = toShowSobixo;
        _toShowDcrApproval = toShowDcrApproval;
      });
    } catch (_) {
    }
  }

  Future<void> _fetchExpenseSummary(ApiService api) async {
    try {
      final data = await api.getMonthlyExpenses(DateTime.now());
      if (!mounted) return;

      final summary = data['summary'];
      setState(() {
        final fmt = NumberFormat("#,##0");
        _expClaimed = fmt.format(summary['total_claimed'] ?? 0);
        _expPending = fmt.format(summary['total_pending'] ?? 0);
      });
    } catch (e) {
    }
  }

  void _updateElapsed() {
    if (_isCheckedIn && _checkInTime != null) {
      final duration = DateTime.now().difference(_checkInTime!);
      final hours = duration.inHours;
      final minutes = duration.inMinutes.remainder(60);
      setState(() {
        _elapsedTime = "${hours}h ${minutes}m";
      });
    } else {
      setState(() => _elapsedTime = "00:00");
    }
  }

  Future<void> _handleMainAction() async {
    if (_isLoadingAction) return;
    setState(() => _isLoadingAction = true);
    final apiService = ApiService();
    try {
      if (!_isCheckedIn) {
        await apiService.checkIn();
      } else {
        await apiService.checkOut();
      }
      await Future.delayed(const Duration(milliseconds: 500));
      await _loadInitialData(); // Reload all data
    } catch (e) {
      if (mounted) _showSnack("Action failed: $e");
    } finally {
      if (mounted) setState(() => _isLoadingAction = false);
    }
  }

  Future<void> _handleLogout() async {
    await Provider.of<AuthProvider>(context, listen: false).logout();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (Route<dynamic> route) => false,
      );
    }
  }

  void _openTabJointWork() async {
    final employeeCode =
        Provider.of<AuthProvider>(context, listen: false,
    ).user?.employeeCode.trim();

    if (employeeCode == null || employeeCode.isEmpty) {
      _showSnack("Employee code not available.");
      return;
    }

    final url = 'https://zorvia.globalspace.in/dcrapproval/$employeeCode';

    await Navigator.pushNamed(
      context,
      InternalWebViewScreen.routeName,
      arguments: InternalWebViewArgs(
        url: url,
         title: 'Joint Work'),
    );
    
    if (mounted) _fetchDcrRequests(ApiService());
  }

  void _openActionCenter() async {
    final employeeCode = Provider.of<AuthProvider>(
      context,
      listen: false,
    ).user?.employeeCode.trim();

    if (employeeCode == null || employeeCode.isEmpty) {
      _showSnack("Employee code not available.");
      return;
    }

    final url =
        'https://zorvia.globalspace.in/api/approval-links?employee_code=${Uri.encodeComponent(employeeCode)}';

    await Navigator.pushNamed(
      context,
      InternalWebViewScreen.routeName,
      arguments: InternalWebViewArgs(url: url, title: 'Action Center'),
    );

    if (mounted) _fetchDcrRequests(ApiService());
  }

  void _openWebLinks() {
    final employeeCode = Provider.of<AuthProvider>(
      context,
      listen: false,
    ).user?.employeeCode.trim();

    if (employeeCode == null || employeeCode.isEmpty) {
      _showSnack("Employee code not available.");
      return;
    }

    _navigateTo(ExternalLinksScreen(employeeCode: employeeCode));
  }

  void _openPolicies() {
    const String policiesUrl = 'https://zorvia.globalspace.in/policies/';
    if (policiesUrl.isEmpty) {
      _showSnack('Policies URL is not configured yet.');
      return;
    }
    Navigator.pushNamed(
      context,
      InternalWebViewScreen.routeName,
      arguments: const InternalWebViewArgs(
        url: policiesUrl,
        title: 'Policies',
      ),
    );
  }

  void _openDoctorMerging() {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    final employeeId = (user?.employeeId != null && user!.employeeId != 0)
        ? user.employeeId.toString()
        : (user?.employeeCode.trim() ?? '');

    if (employeeId.isEmpty) {
      _showSnack("Employee details not available.");
      return;
    }

    final url =
        'https://zorvia.globalspace.in/doctor-merging?employee_id=${Uri.encodeComponent(employeeId)}';

    Navigator.pushNamed(
      context,
      InternalWebViewScreen.routeName,
      arguments: InternalWebViewArgs(
        url: url,
        title: 'Doctor Merging',
      ),
    );
  }

  String _getZoneLogo(String? division) {
    final zone = division?.toLowerCase() ?? "";
    if (zone.contains("1")) return "assets/images/3.png";
    if (zone.contains("2")) return "assets/images/4.png";
    return "assets/images/5.png";
  }

  // --- UI BUILDER ---

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<AuthProvider>(context).user;
    // Attendance card removed — header now shows welcome text + logo only
    const double headerHeight = 260;
    // const double cardOverlap = 60; // unused while attendance card is hidden

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: bgColor,
      drawer: _buildDrawer(user),
      body: RefreshIndicator(
        onRefresh: _loadInitialData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              // HEADER
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  _buildHeaderBackground(user, headerHeight),
                  // ── Check-In Card hidden (commented out) ────────────────────
                  // Container(
                  //   margin: EdgeInsets.only(
                  //     top: headerHeight - cardOverlap,
                  //     left: 20,
                  //     right: 20,
                  //   ),
                  //   child: _buildAttendanceCard(),
                  // ),
                ],
              ),
              const SizedBox(height: 20),

              // BODY
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildVisitsOverview(),
                    const SizedBox(height: 24),
                    _buildQuickActions(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- WIDGETS ---

  Widget _buildHeaderBackground(User? user, double height) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [primaryColor, const Color(0xFF6A1B9A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.menu, color: Colors.white),
                    onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  ),
                  InkWell(
                    onTap: _loadInitialData,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.refresh,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                "Welcome back,",
                style: GoogleFonts.poppins(color: Colors.white70, fontSize: 13),
              ),
              Text(
                user?.firstName ?? "Employee",
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                height: 70,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6,),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      _getZoneLogo(user?.division),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Text(
                        user?.division ?? "ZONE",
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAttendanceCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _isCheckedIn
                      ? Colors.green.shade50
                      : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 10,
                      color: _isCheckedIn ? Colors.green : Colors.red,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _statusText.toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _isCheckedIn
                            ? Colors.green.shade700
                            : Colors.red.shade700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            _isCheckedIn && _checkInTime != null
                ? DateFormat('h:mm a').format(_checkInTime!)
                : "--:--",
            style: GoogleFonts.poppins(
              fontSize: 40,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          Text(
            _isCheckedIn ? "Checked In Time" : "Ready to Start?",
            style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 55,
            child: ElevatedButton(
              onPressed: _isLoadingAction ? null : _handleMainAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isCheckedIn
                    ? const Color(0xFFEF5350)
                    : const Color(0xFF66BB6A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: _isLoadingAction
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      _isCheckedIn ? "CHECK OUT" : "CHECK IN",
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 1,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisitsOverview() {
    final visitCount = Provider.of<ReportProvider>(context).visitCount;
    final notifCount = _dcrRequests.length;
    final dcr = _dcrAccess;
    final bool isTabLocked = dcr != null &&
        (dcr['is_tab_dcr_locked'] == 1 || dcr['is_tab_dcr_locked']?.toString() == '1');
    final bool isWebAllowed = _flagEnabled(dcr?['is_web_dcr_allowed'] ?? _attendanceWebDcrAllowed);
    final bool isAllGood = !isTabLocked && isWebAllowed;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Visits card ─────────────────────────────
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.shade100,
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.people_outline, color: Colors.blue, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    '$visitCount',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Visits',
                    style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // ── DCR Status card (between Visits and Notifications) ─────────────────────
          Expanded(
            child: GestureDetector(
              onTap: _showDcrAccessDetailsSheet,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.shade100,
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isAllGood ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                      color: Colors.orange,
                      size: 22,
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: "Web: ",
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.black87,
                              ),
                            ),
                            TextSpan(
                              text: isWebAllowed ? "Unlocked" : "Locked",
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: isWebAllowed ? Colors.green.shade700 : Colors.red.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: "Tab: ",
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.black87,
                              ),
                            ),
                            TextSpan(
                              text: isTabLocked ? "Locked" : "Unlocked",
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: isTabLocked ? Colors.red.shade700 : Colors.green.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "Tap to view details",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // ── Notification bell card ────────────────────
          Expanded(
            child: GestureDetector(
              onTap: _showDcrRequestsSheet,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.shade100,
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Bell with red count badge on top-right
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.notifications_outlined,
                          color: primaryColor,
                          size: 24,
                        ),
                        if (notifCount > 0)
                          Positioned(
                            top: -6,
                            right: -8,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 16,
                                minHeight: 16,
                              ),
                              child: Text(
                                '$notifCount',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Notifications',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey),
                    ),
                    const SizedBox(height: 4),
                    if (_isFetchingDcrSheet)
                      SizedBox(
                        width: 40,
                        height: 2,
                        child: LinearProgressIndicator(
                          backgroundColor: primaryColor.withValues(alpha: 0.2),
                          valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                        ),
                      )
                    else
                      const SizedBox(height: 2),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateStr(dynamic dateStr) {
    if (dateStr == null || dateStr.toString().trim().isEmpty) return '--';
    try {
      final parsed = DateTime.parse(dateStr.toString().trim());
      return DateFormat('dd MMM yyyy').format(parsed);
    } catch (_) {
      return dateStr.toString();
    }
  }

  void _showDcrAccessDetailsSheet() {
    final dcr = _dcrAccess;
    final bool isTabLocked = dcr != null &&
        (dcr['is_tab_dcr_locked'] == 1 || dcr['is_tab_dcr_locked']?.toString() == '1');
    final bool isWebAllowed = _flagEnabled(dcr?['is_web_dcr_allowed'] ?? _attendanceWebDcrAllowed);
    final String fromDate = _formatDateStr(dcr?['web_dcr_allowed_from_date']);
    final String toDate = _formatDateStr(dcr?['web_dcr_allowed_to_date']);
    final String expiryHours = (dcr?['dcr_expiry_after'] ?? '48').toString();
    final String pendingReqs = (dcr?['pending_dcr_access_requests'] ?? '0').toString();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Header row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.verified_user_outlined, color: primaryColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "DCR Access Details",
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      Text(
                        "Permission & validity rules",
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Quick Status Row (Web & Tab)
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      color: isWebAllowed ? Colors.green.shade50 : Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isWebAllowed ? Colors.green.shade200 : Colors.red.shade200,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isWebAllowed ? Icons.check_circle : Icons.cancel,
                          size: 16,
                          color: isWebAllowed ? Colors.green.shade700 : Colors.red.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Web DCR",
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                isWebAllowed ? "Unlocked" : "Locked",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isWebAllowed ? Colors.green.shade800 : Colors.red.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      color: !isTabLocked ? Colors.green.shade50 : Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: !isTabLocked ? Colors.green.shade200 : Colors.red.shade200,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          !isTabLocked ? Icons.check_circle : Icons.lock,
                          size: 16,
                          color: !isTabLocked ? Colors.green.shade700 : Colors.red.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Tab DCR",
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                !isTabLocked ? "Unlocked" : "Locked",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: !isTabLocked ? Colors.green.shade800 : Colors.red.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            // Remaining Details List
            _buildDcrDetailTile(
              icon: Icons.calendar_month_outlined,
              iconColor: primaryColor,
              title: "Allowed Window (Web DCR)",
              subtitle: "$fromDate to $toDate",
            ),
            const SizedBox(height: 10),
            _buildDcrDetailTile(
              icon: Icons.timer_outlined,
              iconColor: Colors.orange.shade700,
              title: "DCR Expiry Window",
              subtitle: "$expiryHours Hours to submit after visit",
            ),
            const SizedBox(height: 10),
            _buildDcrDetailTile(
              icon: Icons.hourglass_top_outlined,
              iconColor: pendingReqs != '0' ? Colors.amber.shade800 : Colors.blue.shade700,
              title: "Pending Access Requests",
              subtitle: "$pendingReqs Requests pending approval",
            ),
            const SizedBox(height: 20),
            // Unlock Request Shortcut button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _navigateTo(const DcrUnlockRequestScreen());
                },
                icon: const Icon(Icons.lock_open, size: 18),
                label: Text(
                  "Request DCR Unlock / Access",
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDcrDetailTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildSummaryItem(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.shade100,
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              label,
              style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  // ── DCR Requests bottom sheet ─────────────────────────────────────────────
  Future<void> _showDcrRequestsSheet() async {
    if (_isFetchingDcrSheet) return;
    setState(() => _isFetchingDcrSheet = true);

    // Fetch fresh data every time the bell is tapped
    await _fetchDcrRequests(ApiService());
    
    if (!mounted) return;
    setState(() => _isFetchingDcrSheet = false);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DcrRequestsSheet(
        requests: _dcrRequests,
        primaryColor: primaryColor,
        onActionTap: (request) {
          Navigator.pop(context); 
          _handleRequestClick(request);    
        },
      ),
    );
  }

  void _handleRequestClick(Map<String, dynamic> request) {
    final reqType = request['request_type']?.toString().toUpperCase() ?? '';
    final empId = request['employee_id'];
    
    // Convert to int properly if it came back as a string from API
    int? parsedEmpId;
    if (empId is int) {
      parsedEmpId = empId;
    } else if (empId != null) {
      parsedEmpId = int.tryParse(empId.toString());
    }

    if (reqType == 'TP' || reqType == 'TOUR_PLAN') {
      final planMonth = request['plan_month']?.toString();
      _navigateTo(RouteTourPlanScreen(
        initialSubordinateId: parsedEmpId,
        autoOpenReviewMonth: true,
        initialMonth: planMonth,
      ),
      );
    } else if (reqType == 'EXP' || reqType == 'EXPENSE') {
      final planMonth = request['plan_month']?.toString();
      _navigateTo(ExpenseManagerScreen(
        initialEmployeeId: parsedEmpId,
        initialMonth: planMonth,
      ),
      );
    } else if (reqType == 'MCL') {
      _navigateTo(NewDrMasterScreen(initialEmployeeId: parsedEmpId));
    } else if (reqType == 'BRAND' || reqType == 'BRAND_PATHFINDER') {
      _navigateTo(DoctorBrandScreen(initialEmployeeId: parsedEmpId));
    } else if (reqType == 'DOC_SEL') {
      _navigateTo(BbaMainScreen(initialEmployeeId: parsedEmpId));
    } else if (reqType == 'CHEMIST_APPROVAL') {
      _navigateTo(ChemistMainScreen(initialEmployeeId: parsedEmpId));
    } else if (reqType == 'BRAND_DR') {
      _navigateTo(BrandDrMappingScreen(initialEmployeeId: parsedEmpId));
    } else if (reqType == 'ACTION' || reqType == 'WEB' || reqType == 'TAB') {
      _openActionCenter();
    } else {
    }
  }

  Widget _buildQuickActions() {
    final user = Provider.of<AuthProvider>(context).user;
    final canUseWebDcr =
        _attendanceWebDcrAllowed ?? user?.isWebDcrAllowed ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("Field Operations"),
        _buildMenuGrid([
          // _MenuAction(
          //   Icons.map,
          //   "Tour Plan",
          //   Colors.teal,
          //   () => _navigateTo(const TourPlanScreen()),
          // ),
          _MenuAction(
            Icons.map,
            "Route wise Tour Plan",
            Colors.teal,
            () => _navigateTo(const RouteTourPlanScreen()),
          ),
          // _MenuAction(
          //   Icons.slideshow_outlined,
          //   "VODOCLM",
          //   const Color(0xFF4A148C),
          //   () => Navigator.push(
          //     context,
          //     MaterialPageRoute(
          //       builder: (_) => ChangeNotifierProvider(
          //         create: (_) => ClmProvider(),
          //         child: const ClmHomeScreen(),
          //       ),
          //     ),
          //   ),
          // ),
          if (canUseWebDcr)
            _MenuAction(Icons.medical_services, "Dr. Call", Colors.purple, () {
              // ── Check-In guard removed — navigates directly ──────────────
              // if (_isCheckedIn) {
                _navigateTo(const DoctorListScreen());
              // } else {
              //   _showSnack("Please Check In first!");
              // }
            }),
          _MenuAction(Icons.medical_services, "Expense", Colors.purple, () {
            _navigateTo(ExpenseSummaryScreen());
          }),

          // --- NEW ACTION FOR CHEMIST CALL ---
          _MenuAction(Icons.storefront, "Daily POBS campaign", Colors.green, () {
            // ── Check-In guard removed — navigates directly ──────────────
            // if (_isCheckedIn) {
              _navigateTo(const ChemistListScreen());
            // } else {
            //   _showSnack("Please Check In first!");
            // }
            },
          ),

          _MenuAction(
            Icons.local_pharmacy_outlined,
            "Chemist Master List",
            Colors.teal,
            () => _navigateTo(const ChemistMainScreen()),
          ),

          if (canUseWebDcr)
            _MenuAction(
              Icons.assignment_turned_in,
              "Daily Report",
              Colors.orange,
              () => _navigateTo(const DailyReportScreen()),
            ),
          _MenuAction(
            Icons.business_center,
            "NFW Report",
            Colors.brown,
            () => _navigateTo(const NfwReportScreen()),
          ),
          _MenuAction(
            Icons.lock_open,
            "DCR Unlock\nRequest",
            Colors.redAccent,
            () => _navigateTo(const DcrUnlockRequestScreen()),
          ),
          _MenuAction(
            Icons.analytics_outlined,
            "Edetailing\nReport",
            Colors.indigo,
            () {
              final employeeCode = user?.employeeCode.trim();
              if (employeeCode == null || employeeCode.isEmpty) {
                _showSnack("Employee code not available.");
                return;
              }
              final url =
                  'https://zorvia.globalspace.in/reports/edetailing/shared-analytics?employee_code=${Uri.encodeComponent(employeeCode)}';
              Navigator.pushNamed(
                context,
                InternalWebViewScreen.routeName,
                arguments: InternalWebViewArgs(
                  url: url,
                  title: 'Edetailing Report',
                ),
              );
            },
          ),
        ]),
        const SizedBox(height: 24),

        // _buildSectionTitle("AI Intelligence"),
        // _buildMenuGrid([
        //   _MenuAction(
        //     Icons.auto_awesome,
        //     "AI Insights Hub",
        //     const Color(0xFF4A148C),
        //     () => _navigateTo(const AiHubScreen()),
        //   ),
        //   _MenuAction(
        //     Icons.support_agent,
        //     "Sales Assistant",
        //     const Color(0xFF1565C0),
        //     () => _navigateTo(const AiSalesAssistantScreen()),
        //   ),
        //   _MenuAction(
        //     Icons.trending_up,
        //     "Product Perf.",
        //     const Color(0xFF2E7D32),
        //     () => _navigateTo(const AiProductPerformanceScreen()),
        //   ),
        //   _MenuAction(
        //     Icons.person_search,
        //     "Doctor Review",
        //     const Color(0xFF6A1B9A),
        //     () => _navigateTo(const AiDoctorReviewScreen()),
        //   ),
        // ]),
        // const SizedBox(height: 24),
        _buildSectionTitle("Manager Reporting"),
        _buildMenuGrid([
          _MenuAction(
            Icons.groups,
            "Team View",
            Colors.blue,
            () => _navigateTo(const TeamTerritoryScreen()),
          ),
          _MenuAction(
            Icons.bar_chart,
            "Reports",
            Colors.green,
            () => _navigateTo(const ReportsDashboardScreen()),
          ),
          // _MenuAction(
          //   Icons.approval,
          //   "DCR Approvals (web)",
          //   Colors.green,
          //   () => _navigateTo(const ManagerJointWorkScreen()),
          // ),
          if (_toShowDcrApproval)
            _MenuAction(
              Icons.handshake_outlined,
              "DCR Approvals \n(Tab + Web)",
              Colors.blue,
              _openTabJointWork,
            ),
          _MenuAction(
            Icons.checklist,
            "Action Center",
            Colors.orange,
            _openActionCenter,
          ),
          _MenuAction(
            Icons.receipt_long,
            "Team Expenses",
            Colors.teal,
            () => _navigateTo(const ExpenseManagerScreen()),
          ),
          _MenuAction(
            Icons.event_available_outlined,
            "Attendance",
            Colors.deepOrange,
            () => _navigateTo(const AttendanceReportScreen()),
          ),
          _MenuAction(Icons.link, "Other Links", Colors.indigo, _openWebLinks),
        ]),
        const SizedBox(height: 24),

        _buildSectionTitle("Utilities"),
        _buildMenuGrid([
          _MenuAction(
            Icons.person_search,
            "MCL Updation",
            Colors.deepPurple,
            () => _navigateTo(const NewDrMasterScreen()),
          ),
          _MenuAction(
            Icons.folder_shared,
            "Dr. Master",
            Colors.deepPurple,
            () => _navigateTo(const DoctorMasterScreen()),
          ),
          _MenuAction(
            Icons.merge_type,
            "Doctor Merging",
            Colors.indigo,
            _openDoctorMerging,
          ),
          _MenuAction(
            Icons.medication_outlined,
            "Brand Pathfinder",
            Colors.pink,
            () => _navigateTo(const DoctorBrandScreen()),
          ),
          _MenuAction(
            Icons.format_list_numbered_rounded,
            "Dr Brand Prioritisation",
            Colors.deepPurple,
            () => _navigateTo(const DoctorBrandPriorityScreen()),
          ),
          _MenuAction(
            Icons.medical_information_outlined,
            "Zorberry Tab Daily Rxn List",
            Colors.deepOrange,
            () => _navigateTo(const BrandDrMappingScreen()),
          ),
          if (_toShowSobixo)
            _MenuAction(
              Icons.stars_rounded,
              "SOBIXO SPECIAL 3 CAMPAIGN",
              Colors.teal,
              () => _navigateTo(const BrandDrMappingScreen(
                initialBrandFilter: 'SOBIXO',
                customTitle: 'SOBIXO SPECIAL 3 CAMPAIGN',
              )),
            ),
          _MenuAction(
            Icons.medication_outlined,
            "Campaign Doctor Selection",
            Colors.purple,
            () => _navigateTo(const BbaMainScreen()),
          ),

          // _MenuAction(
          //   Icons.business_center,
          //   "Data Upload",
          //   Colors.cyan,
          //   () => _navigateTo(const DataUploadScreen(isManager: true)),
          // ),
          // _MenuAction(
          //   Icons.business_center,
          //   "Doctor Selection",
          //   Colors.cyan,
          //   () => _navigateTo(DoctorSelectionScreen(isManager: true,division: user?.division ?? "",)),
          // ),
          // _MenuAction(
          //   Icons.person_add_alt_1,
          //   "Add Doctor",
          //   Colors.pinkAccent,
          //   () => _navigateTo(const AddDoctorScreen()),
          // ),
          _MenuAction(
            Icons.policy_outlined,
            "Policies",
            Colors.teal,
            _openPolicies,
          ),
          _MenuAction(
            Icons.support_agent,
            "Help & Support",
            Colors.cyan,
            () => _navigateTo(const SupportScreen()),
          ),
          _MenuAction(
            Icons.settings,
            "Settings",
            Colors.blueGrey,
            _showSettingsSheet,
          ),
        ]),
        const SizedBox(height: 40),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _buildMenuGrid(List<_MenuAction> actions) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        // Slightly taller cards prevent bottom overflow for longer labels.
        childAspectRatio: 0.68,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: actions.length,
      itemBuilder: (context, index) {
        final action = actions[index];
        return Column(
          children: [
            InkWell(
              onTap: action.onTap,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 56,
                width: 56,
                decoration: BoxDecoration(
                  color: action.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(action.icon, color: action.color, size: 26),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 42,
              child: Text(
                action.label,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87,
                  height: 1.15,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDrawer(User? user) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [primaryColor, accentColor]),
            ),
            child: SizedBox(
              width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 26,
              backgroundColor: Colors.white,
              child: Text(
                (user?.firstName ?? "U")[0].toUpperCase(),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: primaryColor,
                ),
              ),
                ),
                const SizedBox(height: 10),
                Text(
                  user?.firstName ?? "User",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  "${user?.employeeCode ?? '-'} · ${(user?.division ?? '-').toUpperCase()}",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                    color: Colors.white.withOpacity(0.85),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  user?.designation ?? '-',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                    color: Colors.white.withOpacity(0.85),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Material(
              elevation: 4,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(8),
              child: ListTile(
              leading: const Icon(Icons.install_mobile),
              title: const Text("Install App"),
              onTap: _showInstallInstructions,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Material(
              elevation: 4,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(8),
              child: ListTile(
                leading: const Icon(Icons.support_agent),
                title: const Text("Help & Support"),
                onTap: () => _navigateTo(const SupportScreen()),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Material(
              elevation: 4,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(8),
              child: ListTile(
                leading: const Icon(Icons.lock_reset),
                title: const Text("Change Password"),
                onTap: () => _navigateTo(const ChangePasswordScreen(isForced: false)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Material(
              elevation: 4,
              shadowColor: Colors.black26,
              borderRadius: BorderRadius.circular(8),
              child: ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text("Logout", style: TextStyle(color: Colors.red),
                ),
                onTap: _handleLogout,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _navigateTo(Widget screen) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      if (mounted) _fetchDcrRequests(ApiService());
  }

  void _showSnack(String msg) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
  );

  void _showSettingsSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.lock_reset),
            title: const Text("Change Password"),
            onTap: () {
              Navigator.pop(ctx);
              _navigateTo(const ChangePasswordScreen(isForced: false));
            },
          ),
        ],
      ),
    );
  }

  void _showInstallInstructions() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Install App"),
        content: const Text(
          "1. Tap Share/Menu.\n2. Select 'Add to Home Screen'.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }
}

class _MenuAction {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  _MenuAction(this.icon, this.label, this.color, this.onTap);
}

// ─────────────────────────────────────────────────────────────────────────────
// DCR Requests Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _DcrRequestsSheet extends StatelessWidget {
  final List<Map<String, dynamic>> requests;
  final Color primaryColor;
  final void Function(Map<String, dynamic>) onActionTap;

  const _DcrRequestsSheet({
    required this.requests,
    required this.primaryColor,
    required this.onActionTap,
  });

  String _formatDateTime(String? iso) {
    if (iso == null) return '—';
    try {
      final dt = DateTime.parse(iso);
      const months = [
        '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      return '${dt.day} ${months[dt.month]} ${dt.year}';
    } catch (_) {
      return iso;
    }
  }

  Widget _buildGroupedList(BuildContext context) {
    final dcrReqs = <Map<String, dynamic>>[];
    final tpReqs = <Map<String, dynamic>>[];
    final expReqs = <Map<String, dynamic>>[];
    final mclReqs = <Map<String, dynamic>>[];
    final brandReqs = <Map<String, dynamic>>[];
    final generalReqs = <Map<String, dynamic>>[];

    for (final req in requests) {
      final cat = req['category']?.toString().toUpperCase() ?? '';
      final reqType = req['request_type']?.toString().toUpperCase() ?? '';

      if (cat == 'DCR' || ['ACTION', 'WEB', 'TAB'].contains(reqType)) {
        dcrReqs.add(req);
      } else if (cat == 'TP' || ['TP', 'TOUR_PLAN'].contains(reqType)) {
        tpReqs.add(req);
      } else if (cat == 'EXP' || ['EXP', 'EXPENSE'].contains(reqType)) {
        expReqs.add(req);
      } else if (cat == 'MCL' || reqType == 'MCL') {
        mclReqs.add(req);
      } else if (cat == 'BRAND' ||
          cat == 'BRAND_PATHFINDER' ||
          ['BRAND', 'BRAND_PATHFINDER', 'BRAND_DR', 'DOC_SEL'].contains(reqType)) {
        brandReqs.add(req);
      } else {
        generalReqs.add(req);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        if (dcrReqs.isNotEmpty) _buildSection('DCR Unlocks', dcrReqs),
        if (tpReqs.isNotEmpty) _buildSection('Tour Plans', tpReqs),
        if (expReqs.isNotEmpty) _buildSection('Expenses', expReqs),
        if (mclReqs.isNotEmpty) _buildSection('MCL Updation', mclReqs),
        if (brandReqs.isNotEmpty) _buildSection('Brand & Campaign', brandReqs),
        if (generalReqs.isNotEmpty) _buildSection('General', generalReqs),
      ],
    );
  }

  Widget _buildSection(
    String title,
    List<Map<String, dynamic>> sectionRequests,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Row(
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: primaryColor,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${sectionRequests.length} user${sectionRequests.length == 1 ? '' : 's'}',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: sectionRequests.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final req = sectionRequests[index];
            return _DcrRequestCard(
              request: req,
              primaryColor: primaryColor,
              formatDateTime: _formatDateTime,
              onTap: () => onActionTap(req),
            );
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.82,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF4F6F9),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Handle bar ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // ── Header ──────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4A148C).withOpacity(0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    color: primaryColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notifications',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.black87,
                      ),
                    ),
                    Text(
                      '${requests.length} total ${requests.length == 1 ? 'notification' : 'notifications'}',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),
          // ── List ──────────────────────────────────────────────────────────
          Flexible(
            child: requests.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Icon(Icons.notifications_none,
                          size: 52, color: Colors.grey.shade300,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No pending notifications',
                          style: GoogleFonts.poppins(
                            color: Colors.grey.shade500,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  )
                : _buildGroupedList(context),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Single DCR Request Card
// ─────────────────────────────────────────────────────────────────────────────
class _DcrRequestCard extends StatelessWidget {
  final Map<String, dynamic> request;
  final Color primaryColor;
  final String Function(String?) formatDateTime;
  final VoidCallback onTap;

  const _DcrRequestCard({
    required this.request,
    required this.primaryColor,
    required this.formatDateTime,
    required this.onTap,
  });

  /// Safe string getter — never crashes on dart2js even if value is JS undefined
  String _str(String key, [String fallback = '']) {
    final v = request[key];
    if (v == null) return fallback;
    return v.toString();
  }

  @override
  Widget build(BuildContext context) {
    final rawName = _str('first_name');
    final rawId   = _str('employee_id');
    final employeeName = rawName.trim().isNotEmpty ? rawName.trim() : (rawId.trim().isNotEmpty ? rawId.trim() : 'Unknown');

    final requestType = _str('request_type', 'UNKNOWN').toUpperCase();
    final cat = _str('category').toUpperCase();
    
    String typeLabel = 'Notification';
    Color typeColor = Colors.grey.shade700;
    Color typeBg = Colors.grey.shade50;
    IconData typeIcon = Icons.notifications_outlined;

    if (cat == 'DCR' || ['ACTION', 'WEB', 'TAB'].contains(requestType)) {
      final isWeb = requestType == 'WEB';
      typeLabel = isWeb ? 'Web DCR Unlock' : 'Tab DCR Unlock';
      typeColor = isWeb ? Colors.orange.shade700 : Colors.blue.shade700;
      typeBg = isWeb ? Colors.orange.shade50 : Colors.blue.shade50;
      typeIcon = isWeb ? Icons.language_outlined : Icons.tablet_android_outlined;
    } else if (cat == 'TP' || ['TP', 'TOUR_PLAN'].contains(requestType)) {
      typeLabel = 'Tour Plan Approval';
      typeColor = Colors.teal.shade700;
      typeBg = Colors.teal.shade50;
      typeIcon = Icons.map_outlined;
    } else if (cat == 'EXP' || ['EXP', 'EXPENSE'].contains(requestType)) {
      typeLabel = 'Expense Claim';
      typeColor = Colors.green.shade700;
      typeBg = Colors.green.shade50;
      typeIcon = Icons.attach_money;
    } else if (cat == 'MCL' || requestType == 'MCL') {
      typeLabel = 'MCL Updation';
      typeColor = Colors.purple.shade700;
      typeBg = Colors.purple.shade50;
      typeIcon = Icons.medical_services_outlined;
    } else if (cat == 'BRAND' ||
        cat == 'BRAND_PATHFINDER' ||
        ['BRAND', 'BRAND_PATHFINDER', 'BRAND_DR', 'DOC_SEL'].contains(requestType)) {
      typeLabel = requestType == 'DOC_SEL'
          ? 'Campaign Selection'
          : requestType == 'BRAND_DR'
              ? 'Zorberry Rxn List'
              : 'Brand Pathfinder';
      typeColor = Colors.red.shade700;
      typeBg = Colors.red.shade50;
      typeIcon = Icons.campaign_outlined;
    } else {
      typeLabel = 'General Info';
    }

    final reason      = _str('request_reason', '—');
    final requestedAt = formatDateTime(_str('requested_at').isEmpty ? null : _str('requested_at'),
    );

    final rawFrom = _str('from_date');
    final rawTo   = _str('to_date');
    final fromDate = rawFrom.isNotEmpty ? formatDateTime(rawFrom) : null;
    final toDate   = rawTo.isNotEmpty   ? formatDateTime(rawTo)   : null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Card Header ──────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.04),
                borderRadius:
                   const BorderRadius.vertical(top: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: primaryColor.withOpacity(0.12),
                    child: Text(
                      employeeName.isNotEmpty
                          ? employeeName[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      employeeName,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: primaryColor,
                      ),
                    ),
                  ),
                  // Type badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: typeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(typeIcon, size: 12, color: typeColor),
                        const SizedBox(width: 4),
                        Text(
                          requestType,
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: typeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ── Chevron arrow ──────────────────────────────────────────
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.grey.shade400,
                    size: 22,
                  ),
                ],
              ),
            ),
            // ── Card Body ────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    typeLabel,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _infoRow(
                    Icons.comment_outlined,
                    'Requested Reason',
                    reason,
                    Colors.grey.shade700,
                  ),
                  if (fromDate != null) ...[
                    const SizedBox(height: 8),
                    _infoRow(
                      Icons.calendar_today_outlined,
                      'From Date',
                      fromDate,
                      Colors.grey.shade700,
                    ),
                  ],
                  if (toDate != null) ...[
                    const SizedBox(height: 8),
                    _infoRow(
                      Icons.event_outlined,
                      'To Date',
                      toDate,
                      Colors.grey.shade700,
                    ),
                  ],
                  const SizedBox(height: 8),
                  _infoRow(
                    Icons.access_time_outlined,
                    'Requested At',
                    requestedAt,
                    Colors.grey.shade500,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }


  Widget _infoRow(IconData icon, String label, String value, Color valueColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: Colors.grey.shade400),
        const SizedBox(width: 8),
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: Colors.grey.shade500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}
