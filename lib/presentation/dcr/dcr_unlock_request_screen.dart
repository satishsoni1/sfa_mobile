import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:zforce/core/constants/app_colors.dart';
import 'package:zforce/data/services/api_service.dart';
import 'package:zforce/providers/auth_provider.dart';

class DcrUnlockRequestScreen extends StatefulWidget {
  const DcrUnlockRequestScreen({super.key});

  @override
  State<DcrUnlockRequestScreen> createState() => _DcrUnlockRequestScreenState();
}

class _DcrUnlockRequestScreenState extends State<DcrUnlockRequestScreen> {
  // ── Toggle: 'TAB' or 'WEB' ────────────────────────────────────────────────
  String _requestType = 'TAB';

  final _reasonController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final ApiService _api = ApiService();

  // Status loading
  bool _isLoadingStatus = true;
  Map<String, dynamic>? _tabStatus;  // data.tab
  Map<String, dynamic>? _webStatus;  // data.web
  Map<String, dynamic>? _capabilities; // data.capabilities
  Map<String, dynamic>? _previewWindow; // data.preview_window
  Map<String, dynamic>? _monthlyTracker; // data.monthly_tracker
  bool _anyPendingRequest = false;
  bool _isNewJoineeGrace = false;
  String? _graceEndDate;

  // Submission
  bool _isSubmitting = false;

  // ── Derived helpers ────────────────────────────────────────────────────────
  bool _flag(dynamic raw) =>
      raw == true || raw == 1 || raw?.toString().trim() == '1';

  bool get _canRequestTab {
    final val = _capabilities?['can_request_tab'];
    return val != null ? _flag(val) : true;
  }

  bool get _canRequestWeb {
    final val = _capabilities?['can_request_web'];
    return val != null ? _flag(val) : false;
  }

  bool get _isMiddleCadre =>
      (_capabilities?['dcr_cadre']?.toString().toUpperCase() == 'MIDDLE') ||
      (_canRequestTab && _canRequestWeb);

  bool get _isTabLocked    => _tabStatus?['locked'] == true;
  bool get _isTabRequested => _tabStatus?['requested'] == true;
  bool get _isWebEnabled   => _webStatus?['enabled'] == true;
  bool get _isWebRequested => _webStatus?['requested'] == true;

  /// Returns true when the current toggle type is already unlocked/enabled
  /// — in that case the submit button should be faded & disabled.
  bool get _isAlreadyActive =>
      (_requestType == 'TAB' && !_isTabLocked) ||
      (_requestType == 'WEB' && _isWebEnabled);

  bool get _isPending =>
      _anyPendingRequest ||
      (_requestType == 'TAB' && _isTabRequested) ||
      (_requestType == 'WEB' && _isWebRequested);

  bool get _isFormDisabled =>
      _isAlreadyActive || _isPending || (!_canRequestTab && !_canRequestWeb);

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadStatus());
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  // ── API: fetch status ──────────────────────────────────────────────────────
  Future<void> _loadStatus() async {
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    if (user == null) {
      setState(() => _isLoadingStatus = false);
      return;
    }
    setState(() => _isLoadingStatus = true);
    try {
      final result = await _api.fetchDcrStatus(employeeId: user.employeeId);
      final data = result['data'];
      if (!mounted) return;
      final Map<String, dynamic>? dataMap =
          data is Map ? Map<String, dynamic>.from(data) : null;
      final Map<String, dynamic>? capsMap =
          (dataMap?['capabilities'] is Map)
              ? Map<String, dynamic>.from(dataMap!['capabilities'] as Map)
              : dataMap;
      setState(() {
        _tabStatus = dataMap?['tab'] is Map
            ? Map<String, dynamic>.from(dataMap!['tab'] as Map)
            : null;
        _webStatus = dataMap?['web'] is Map
            ? Map<String, dynamic>.from(dataMap!['web'] as Map)
            : null;
        _capabilities = capsMap;
        _previewWindow = dataMap?['preview_window'] is Map
            ? Map<String, dynamic>.from(dataMap!['preview_window'] as Map)
            : null;
        _monthlyTracker = dataMap?['monthly_tracker'] is Map
            ? Map<String, dynamic>.from(dataMap!['monthly_tracker'] as Map)
            : null;
        _anyPendingRequest = _flag(dataMap?['any_pending_request']);
        _isNewJoineeGrace = _flag(
          capsMap?['is_new_joinee_grace'] ?? dataMap?['is_new_joinee_grace'],
        );
        _graceEndDate = dataMap?['grace_end_date']?.toString();

        // Keep selected request type aligned with user's role capabilities
        if (_canRequestTab && !_canRequestWeb) {
          _requestType = 'TAB';
        } else if (!_canRequestTab && _canRequestWeb) {
          _requestType = 'WEB';
        }
        _isLoadingStatus = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingStatus = false);
    }
  }

  // ── Submit ─────────────────────────────────────────────────────────────────
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final user = Provider.of<AuthProvider>(context, listen: false).user;
    if (user == null) {
      _showSnack('User not found. Please log in again.', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final result = await _api.requestDcrUnlock(
        requestType: _requestType,
        employeeId: user.employeeId,
        reason: _reasonController.text.trim(),
      );

      final message = result['message']?.toString() ?? 'Request submitted.';
      final success = result['success'] == true;
      final resData = result['data'];
      final bool escalated =
          resData is Map && _flag(resData['escalated_to_admin']);

      if (!mounted) return;
      final displayMsg = escalated && success
          ? '$message (Escalated to Admin)'
          : message;
      _showSnack(displayMsg, isError: !success);

      if (success) {
        _reasonController.clear();
        // Refresh status to reflect new pending request
        await _loadStatus();
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '').trim();
        _showSnack(msg, isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F9),
      appBar: AppBar(
        title: Text(
          'DCR Unlock Request',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: AppColors.primary,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Refresh Status',
            onPressed: _isLoadingStatus ? null : _loadStatus,
          ),
        ],
      ),
      body: _isLoadingStatus
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Status Banner ─────────────────────────────────────────
                    _buildStatusBanner(),
                    if (_monthlyTracker != null) ...[
                      const SizedBox(height: 12),
                      _buildMonthlyTrackerBanner(),
                    ],
                    if (_previewWindow != null && _isTabLocked) ...[
                      const SizedBox(height: 12),
                      _buildPreviewWindowCard(),
                    ],
                    const SizedBox(height: 20),

                    // ── Request Type Toggle ───────────────────────────────────
                    if (_canRequestTab || _canRequestWeb) ...[
                      _sectionLabel('Request Type'),
                      const SizedBox(height: 8),
                      _buildTypeToggle(),
                      const SizedBox(height: 24),
                    ],

                    // ── Web expiry info note (no manual date picker required) ─
                    if (_requestType == 'WEB' &&
                        _webStatus?['expiry_after'] != null) ...[
                      Row(
                        children: [
                          Icon(Icons.info_outline,
                              size: 14, color: Colors.red.shade700),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Once approved, Web DCR will be unlocked for ${_webStatus!['expiry_after']} hours (dates are auto-computed for next 3 working days).',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Colors.red.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],

                    // ── Reason ────────────────────────────────────────────────
                    _sectionLabel('Reason*'),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _reasonController,
                      maxLines: 5,
                      maxLength: 500,
                      enabled: !_isFormDisabled,
                      style: GoogleFonts.poppins(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Enter your reason for unlocking DCR...',
                        hintStyle: TextStyle(
                            color: Colors.grey.shade400, fontSize: 13),
                        filled: true,
                        fillColor: _isFormDisabled
                            ? Colors.grey.shade100
                            : Colors.white,
                        contentPadding: const EdgeInsets.all(16),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: AppColors.primary, width: 2),
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.red),
                        ),
                        focusedErrorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Colors.red, width: 2),
                        ),
                        counterStyle: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 11,
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Reason is required.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 32),

                    // ── Submit Button ─────────────────────────────────────────
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed:
                            (_isSubmitting || _isFormDisabled) ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          disabledBackgroundColor:
                              AppColors.primary.withOpacity(0.35),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: _isFormDisabled ? 0 : 2,
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Text(
                                'SUBMIT REQUEST',
                                style: GoogleFonts.poppins(
                                  color: Colors.white
                                      .withOpacity(_isFormDisabled ? 0.55 : 1),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.8,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }

  // ── Status Banner ──────────────────────────────────────────────────────────
  Widget _buildStatusBanner() {
    if (_isNewJoineeGrace) {
      final endInfo = _graceEndDate != null && _graceEndDate!.isNotEmpty
          ? ' Valid until $_graceEndDate.'
          : '';
      return _StatusCard(
        icon: Icons.verified_outlined,
        color: Colors.green,
        title: 'New Joinee (15-day grace active)',
        subtitle:
            'Your DCR access is unlocked during the onboarding grace period.$endInfo',
      );
    }

    if (_anyPendingRequest && _isMiddleCadre) {
      final requestInfo =
          (_tabStatus?['request'] ?? _webStatus?['request']) as Map<String, dynamic>?;
      final requestedAt = requestInfo?['requested_at'] as String?;
      final approver = requestInfo?['approver']?.toString() ?? 'the manager';
      final formatted = _formatDateTime(requestedAt);
      return _StatusCard(
        icon: Icons.hourglass_top_rounded,
        color: Colors.orange,
        title: 'Pending approval (unlocks both TAB & WEB)',
        subtitleWidget: RichText(
          text: TextSpan(
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Colors.black87,
              height: 1.5,
            ),
            children: [
              const TextSpan(text: 'Your request made on '),
              TextSpan(
                  text: formatted,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const TextSpan(text: ' is awaiting approval from '),
              TextSpan(
                  text: approver,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const TextSpan(text: '.'),
            ],
          ),
        ),
      );
    }

    if (_requestType == 'TAB') {
      return _buildTabStatusBanner();
    } else {
      return _buildWebStatusBanner();
    }
  }

  Widget _buildMonthlyTrackerBanner() {
    final limit = _monthlyTracker?['limit'] ?? 2;
    final sent = _monthlyTracker?['sent'] ?? 0;
    final pending = _monthlyTracker?['pending'] ?? 0;
    final approved = _monthlyTracker?['approved'] ?? 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Monthly Requests: $sent / $limit',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          Text(
            'Pending: $pending · Approved: $approved',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewWindowCard() {
    final fromDate = _previewWindow?['from_date']?.toString() ?? '';
    final toDate = _previewWindow?['to_date']?.toString() ?? '';
    final days = _previewWindow?['days']?.toString() ?? '3';
    final bool hasMoreMissed = _flag(_previewWindow?['has_more_missed']);
    return _StatusCard(
      icon: Icons.date_range_outlined,
      color: Colors.blue,
      title: 'Auto-Unlock Window: $fromDate to $toDate ($days working day(s))',
      subtitle: hasMoreMissed
          ? 'You have more than 3 missed working days. After submitting these $days days, raise another unlock request for remaining days.'
          : 'This working-day window will unlock automatically upon approval.',
    );
  }

  Widget _buildTabStatusBanner() {
    // locked = false  →  already unlocked
    if (!_isTabLocked) {
      return _StatusCard(
        icon: Icons.lock_open,
        color: Colors.green,
        title: 'Tab DCR is Already Unlocked',
        subtitle: 'Your Tab DCR is currently active. No request needed.',
      );
    }

    // locked = true & requested = true  →  pending
    if (_isTabRequested || _anyPendingRequest) {
      final requestInfo = _tabStatus?['request'] as Map<String, dynamic>?;
      final requestedAt = requestInfo?['requested_at'] as String?;
      final approver = requestInfo?['approver']?.toString() ?? 'the manager';
      final formatted = _formatDateTime(requestedAt);
      return _StatusCard(
        icon: Icons.hourglass_top_rounded,
        color: Colors.orange,
        title: 'Request Pending',
        subtitleWidget: RichText(
          text: TextSpan(
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Colors.black87,
              height: 1.5,
            ),
            children: [
              const TextSpan(text: "Your last request, made on "),
              TextSpan(text: formatted, style: const TextStyle(fontWeight: FontWeight.bold)),
              const TextSpan(text: ", is still pending approval from "),
              TextSpan(text: approver, style: const TextStyle(fontWeight: FontWeight.bold)),
              const TextSpan(text: "."),
            ],
          ),
        ),
      );
    }

    // locked = true & not requested  →  no banner, user can request
    return const SizedBox.shrink();
  }

  Widget _buildWebStatusBanner() {
    // enabled = true  →  already enabled
    if (_isWebEnabled) {
      final fromDate = _webStatus?['from_date']?.toString();
      final toDate = _webStatus?['to_date']?.toString();
      final expiresAt = _webStatus?['expires_at']?.toString();
      final isSpecial = _flag(_webStatus?['is_special']);
      final windowText = (fromDate != null &&
              fromDate.isNotEmpty &&
              toDate != null &&
              toDate.isNotEmpty)
          ? ' Active window: $fromDate to $toDate.'
          : '';
      final expiryText = (expiresAt != null && expiresAt.isNotEmpty)
          ? ' Expires at: $expiresAt.'
          : '';
      final prefix = isSpecial ? 'Special Web Access (Admin). ' : '';
      return _StatusCard(
        icon: Icons.language,
        color: Colors.green,
        title: 'Web DCR is Already Enabled',
        subtitle:
            '${prefix}Your Web DCR is currently active.$windowText$expiryText',
      );
    }

    // enabled = false & requested = true  →  pending
    if (_isWebRequested || _anyPendingRequest) {
      final requestInfo = _webStatus?['request'] as Map<String, dynamic>?;
      final requestedAt = requestInfo?['requested_at'] as String?;
      final approver = requestInfo?['approver']?.toString() ?? 'the manager';
      final formatted = _formatDateTime(requestedAt);
      return _StatusCard(
        icon: Icons.hourglass_top_rounded,
        color: Colors.orange,
        title: 'Request Pending',
        subtitleWidget: RichText(
          text: TextSpan(
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Colors.black87,
              height: 1.5,
            ),
            children: [
              const TextSpan(text: "Your last request, made on "),
              TextSpan(text: formatted, style: const TextStyle(fontWeight: FontWeight.bold)),
              const TextSpan(text: ", is still pending approval from "),
              TextSpan(text: approver, style: const TextStyle(fontWeight: FontWeight.bold)),
              const TextSpan(text: "."),
            ],
          ),
        ),
      );
    }

    // enabled = false & not requested  →  no banner
    return const SizedBox.shrink();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _formatDateTime(String? iso) {
    if (iso == null) return '—';
    try {
      final dt = DateTime.parse(iso);
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return iso;
    }
  }

  // ── Sub-Widgets ────────────────────────────────────────────────────────────
  Widget _buildTypeToggle() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          if (_canRequestTab)
            _toggleOption('TAB', Icons.tablet_android_outlined),
          if (_canRequestWeb) _toggleOption('WEB', Icons.language_outlined),
        ],
      ),
    );
  }

  Widget _toggleOption(String type, IconData icon) {
    final isSelected = _requestType == type;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _requestType = type;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 18,
                  color: isSelected ? Colors.white : Colors.grey.shade500),
              const SizedBox(width: 8),
              Text(
                type == 'TAB' ? 'Tab DCR' : 'Web DCR',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: isSelected ? Colors.white : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(
        text,
        style: GoogleFonts.poppins(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: Colors.black87,
        ),
      );
}

// ── Reusable Status Card ───────────────────────────────────────────────────────
class _StatusCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;

  const _StatusCard({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: color.withOpacity(0.9),
                  ),
                ),
                const SizedBox(height: 4),
                if (subtitle != null)
                Text(
                  subtitle!,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.black87,
                    height: 1.5,
                  ),
                ),
                if (subtitleWidget != null) subtitleWidget!,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
