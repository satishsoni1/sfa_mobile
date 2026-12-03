import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:zforce/core/constants/app_colors.dart';
import 'package:zforce/data/models/unlock_request_models.dart';
import 'package:zforce/data/services/api_service.dart';
import 'package:zforce/presentation/dcr/unlock_request_sheets.dart';
import 'package:zforce/presentation/widgets/subordinate_search_sheet.dart';
import 'package:zforce/providers/auth_provider.dart';

class DcrUnlockRequestScreen extends StatefulWidget {
  final int initialTabIndex;
  final String? initialRequestType;
  final ApiService? apiService;

  const DcrUnlockRequestScreen({
    super.key,
    this.initialTabIndex = 0,
    this.initialRequestType,
    this.apiService,
  });

  @override
  State<DcrUnlockRequestScreen> createState() => _DcrUnlockRequestScreenState();
}

class _DcrUnlockRequestScreenState extends State<DcrUnlockRequestScreen>
    with TickerProviderStateMixin {
  static const List<String> _approvalStatuses = [
    'PENDING',
    'APPROVED',
    'REJECTED',
    'CANCELLED',
  ];

  late final ApiService _api;
  late TabController _tabController;

  final _reasonController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  // ── Backend-driven unlock types & selection ────────────────────────────────
  String? _selectedCode;
  List<UnlockRequestType> _dynamicTypes = [];
  bool _isLoadingTypes = true;
  String? _typesError;

  // ── Centralized status (/api/unlock-requests/status) ───────────────────────
  bool _isLoadingDynamicStatus = false;
  String? _dynamicStatusError;
  final Map<String, UnlockTypeStatus> _dynamicStatuses = {};

  // ── Raise request form state ───────────────────────────────────────────────
  bool _isSubmitting = false;
  DateTime _selectedPeriod =
      DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _dynamicFromDate;
  DateTime? _dynamicToDate;

  bool _isLoadingHistory = false;
  String? _historyError;
  String? _historyFilterType;
  List<UnlockHistoryEntry> _history = [];

  bool _isManager = false;
  List<dynamic> _subordinates = [];
  int? _selectedSubId;
  String _approvalStatusFilter = 'PENDING';
  String? _approvalTypeFilter;
  bool _isLoadingApprovals = false;
  String? _approvalsError;
  List<UnlockRequestItem> _approvalRequests = [];
  int _managerPendingCount = 0;
  int? _processingRequestId;

  // ── Derived helpers ────────────────────────────────────────────────────────
  UnlockRequestType? get _selectedOption {
    if (_dynamicTypes.isEmpty) return null;
    if (_selectedCode != null) {
      for (final t in _dynamicTypes) {
        if (t.code == _selectedCode) return t;
      }
    }
    return _dynamicTypes.first;
  }

  UnlockTypeStatus? get _currentDynamicStatus {
    final opt = _selectedOption;
    if (opt == null) return null;
    return _dynamicStatuses[opt.code];
  }

  bool get _isFormDisabled {
    if (_selectedOption == null || _isLoadingDynamicStatus) return true;
    final st = _currentDynamicStatus;
    if (st == null) return false;
    return !st.locked || st.hasPending;
  }

  int? get _currentEmployeeId =>
      Provider.of<AuthProvider>(context, listen: false).user?.employeeId;

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _api = widget.apiService ?? ApiService();
    if (widget.initialRequestType != null &&
        widget.initialRequestType!.trim().isNotEmpty) {
      _selectedCode = widget.initialRequestType!.trim().toUpperCase();
    }
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    _tabController.addListener(_onTabChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) => _initializeScreen());
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging && mounted) {
      setState(() {});
    }
  }

  void _enableManagerTabIfNeeded() {
    if (!_isManager || _tabController.length == 3 || !mounted) return;
    final oldController = _tabController;
    oldController.removeListener(_onTabChanged);
    final nextIndex = widget.initialTabIndex >= 2
        ? 2
        : oldController.index.clamp(0, 2);
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: nextIndex,
    );
    _tabController.addListener(_onTabChanged);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldController.dispose();
    });
  }

  Future<void> _initializeScreen() async {
    final empId = _currentEmployeeId;
    if (empId == null || empId == 0) {
      setState(() {
        _isLoadingTypes = false;
      });
      return;
    }

    await Future.wait([
      _loadUnlockTypesAndStatus(),
      _loadHistory(),
      // Hidden manager Approvals tab in Requests screen:
      // _loadManagerAccessAndInbox(),
    ]);
  }

  // ── Data loaders ───────────────────────────────────────────────────────────
  Future<void> _loadUnlockTypesAndStatus() async {
    if (mounted) {
      setState(() {
        _isLoadingTypes = true;
        _typesError = null;
      });
    }
    try {
      final types = await _api.fetchUnlockRequestTypes();
      if (!mounted) return;

      String? nextCode;
      if (_selectedCode != null && types.any((t) => t.code == _selectedCode)) {
        nextCode = _selectedCode;
      } else if (types.isNotEmpty) {
        nextCode = types.first.code;
      }

      setState(() {
        _dynamicTypes = types;
        _selectedCode = nextCode;
        _isLoadingTypes = false;
      });

      if (nextCode != null) {
        await _loadDynamicStatusForSelection();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingTypes = false;
        _typesError = e.toString();
      });
    }
  }

  Future<void> _loadDynamicStatusForSelection() async {
    final empId = _currentEmployeeId;
    final option = _selectedOption;
    if (empId == null || option == null) return;

    if (mounted) {
      setState(() {
        _isLoadingDynamicStatus = true;
        _dynamicStatusError = null;
      });
    }

    try {
      final statuses = await _api.fetchUnlockRequestStatus(
        employeeId: empId,
        requestType: option.code,
        month: option.requiresPeriod ? _selectedPeriod.month : null,
        year: option.requiresPeriod ? _selectedPeriod.year : null,
      );
      if (!mounted) return;
      setState(() {
        _dynamicStatuses.addAll(statuses);
        _isLoadingDynamicStatus = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingDynamicStatus = false;
        _dynamicStatusError = e.toString();
      });
    }
  }

  Future<void> _loadHistory() async {
    final empId = _currentEmployeeId;
    if (empId == null) return;
    if (mounted) {
      setState(() {
        _isLoadingHistory = true;
        _historyError = null;
      });
    }
    try {
      final result = await _api.fetchUnlockRequestHistory(
        employeeId: empId,
        requestType: _historyFilterType,
      );
      if (!mounted) return;
      setState(() {
        _history = result.history;
        _isLoadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyError = e.toString();
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _loadManagerAccessAndInbox() async {
    final empId = _currentEmployeeId;
    if (empId == null) return;

    List<dynamic> subs = const [];
    UnlockRequestsListResult? initialPending;

    await Future.wait([
      _api.getSubordinates().then((val) => subs = val).catchError((_) => <dynamic>[]),
      _api
          .fetchUnlockRequestsList(employeeId: empId, status: 'PENDING')
          .then((val) => initialPending = val)
          .catchError((_) => const UnlockRequestsListResult(requests: [], count: 0)),
    ]);

    if (!mounted) return;
    final hasManagerRole =
        subs.isNotEmpty || (initialPending?.requests.isNotEmpty ?? false);

    setState(() {
      _subordinates = subs;
      _isManager = hasManagerRole;
      if (initialPending != null) {
        _approvalRequests = initialPending!.requests;
        _managerPendingCount = initialPending!.count;
      }
    });

    if (hasManagerRole) {
      _enableManagerTabIfNeeded();
    }
  }

  Future<void> _loadApprovals() async {
    final empId = _currentEmployeeId;
    if (empId == null) return;
    if (mounted) {
      setState(() {
        _isLoadingApprovals = true;
        _approvalsError = null;
      });
    }
    try {
      final result = await _api.fetchUnlockRequestsList(
        employeeId: empId,
        requestType: _approvalTypeFilter,
        status: _approvalStatusFilter,
        targetEmployeeId: _selectedSubId,
      );
      if (!mounted) return;
      setState(() {
        _approvalRequests = result.requests;
        if (_approvalStatusFilter == 'PENDING' &&
            _approvalTypeFilter == null &&
            _selectedSubId == null) {
          _managerPendingCount = result.count;
        }
        _isLoadingApprovals = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _approvalsError = e.toString();
        _isLoadingApprovals = false;
      });
    }
  }

  // ── Actions ────────────────────────────────────────────────────────────────
  void _selectOption(UnlockRequestType option) {
    if (_selectedCode == option.code) return;
    setState(() {
      _selectedCode = option.code;
      _dynamicFromDate = null;
      _dynamicToDate = null;
      _dynamicStatusError = null;
      _formKey.currentState?.reset();
    });
    _loadDynamicStatusForSelection();
  }

  void _changePeriod(int offset) {
    final next = DateTime(_selectedPeriod.year, _selectedPeriod.month + offset);
    if (next.year < 2022 || next.year > DateTime.now().year + 1) return;
    setState(() {
      _selectedPeriod = next;
    });
    _loadDynamicStatusForSelection();
  }

  Future<void> _pickDate({
    required DateTime? current,
    DateTime? firstDate,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final now = DateTime.now();
    final initial = current ??
        (firstDate != null && firstDate.isAfter(now) ? firstDate : now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.primary,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      onPicked(picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final user = Provider.of<AuthProvider>(context, listen: false).user;
    if (user == null) {
      _showSnack('User not found. Please log in again.', isError: true);
      return;
    }

    final option = _selectedOption;
    if (option == null) return;

    if (option.requiresDateRange) {
      if (_dynamicFromDate == null || _dynamicToDate == null) {
        _showSnack(
          'Please select both From Date and To Date.',
          isError: true,
        );
        return;
      }
      if (_dynamicToDate!.isBefore(_dynamicFromDate!)) {
        _showSnack(
          'To Date must be on or after From Date.',
          isError: true,
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final result = await _api.raiseUnlockRequest(
        employeeId: user.employeeId,
        requestType: option.code,
        reason: _reasonController.text.trim(),
        month: option.requiresPeriod ? _selectedPeriod.month : null,
        year: option.requiresPeriod ? _selectedPeriod.year : null,
        fromDate: option.requiresDateRange && _dynamicFromDate != null
            ? DateFormat('yyyy-MM-dd').format(_dynamicFromDate!)
            : null,
        toDate: option.requiresDateRange && _dynamicToDate != null
            ? DateFormat('yyyy-MM-dd').format(_dynamicToDate!)
            : null,
      );

      if (!mounted) return;
      _showSnack(result.message, isError: !result.success);
      if (result.success) {
        _reasonController.clear();
        _dynamicFromDate = null;
        _dynamicToDate = null;
        await Future.wait([
          _loadDynamicStatusForSelection(),
          _loadHistory(),
        ]);
      }
    } on UnlockApiException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
      if (e.statusCode == 400 || e.statusCode == 409) {
        await _loadDynamicStatusForSelection();
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<bool> _handleManagerAction(
    UnlockRequestItem item,
    String action,
  ) async {
    final managerId = _currentEmployeeId;
    if (managerId == null) return false;

    final isReject = action.toUpperCase() == 'REJECTED';
    final remarksCtrl = TextEditingController();
    String? validationError;

    final remarks = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(
                isReject
                    ? Icons.cancel_outlined
                    : Icons.check_circle_outline,
                color: isReject ? Colors.red.shade600 : Colors.green.shade700,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isReject ? 'Reject Request' : 'Approve & Unlock',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${item.requestTypeName} for ${item.employeeName ?? 'Employee'}',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: remarksCtrl,
                maxLines: 3,
                maxLength: 300,
                autofocus: isReject,
                decoration: InputDecoration(
                  hintText: isReject
                      ? 'Enter rejection reason (required)...'
                      : 'Add approval remarks (optional)...',
                  errorText: validationError,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isReject ? Colors.red.shade600 : AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                final text = remarksCtrl.text.trim();
                if (isReject && text.isEmpty) {
                  setDialogState(() {
                    validationError = 'Please enter a rejection reason.';
                  });
                  return;
                }
                Navigator.pop(ctx, text);
              },
              child: Text(isReject ? 'Reject' : 'Approve'),
            ),
          ],
        ),
      ),
    );
    remarksCtrl.dispose();

    if (remarks == null) return false;

    setState(() => _processingRequestId = item.id);
    try {
      final result = await _api.actionUnlockRequest(
        requestId: item.id,
        action: action,
        remarks: remarks,
        managerId: managerId,
      );
      if (!mounted) return false;
      _showSnack(result.message, isError: !result.success);
      await _loadApprovals();
      if (_approvalStatusFilter != 'PENDING') {
        _api
            .fetchUnlockRequestsList(employeeId: managerId, status: 'PENDING')
            .then((res) {
          if (mounted) setState(() => _managerPendingCount = res.count);
        }).catchError((_) {});
      }
      return true;
    } catch (e) {
      if (mounted) _showSnack(e.toString(), isError: true);
      return false;
    } finally {
      if (mounted) setState(() => _processingRequestId = null);
    }
  }

  void _openDetailsSheet(int requestId, {required bool isManagerView}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => UnlockRequestDetailsSheet(
        requestId: requestId,
        api: _api,
        isManagerView: isManagerView,
        onAction: isManagerView ? _handleManagerAction : null,
      ),
    );
  }

  void _openSubordinateFilter() {
    final selectedSub = _subordinates.cast<dynamic>().firstWhere(
          (s) => s['id']?.toString() == _selectedSubId?.toString(),
          orElse: () => null,
        );
    SubordinateSearchSheet.show<dynamic>(
      context,
      items: _subordinates,
      nameOf: SubordinateSearchSheet.extractName,
      subtitleOf: SubordinateSearchSheet.extractSubtitle,
      searchTokensOf: SubordinateSearchSheet.extractSearchTokens,
      imageUrlOf: SubordinateSearchSheet.extractPhoto,
      isSelected: (s) =>
          selectedSub != null &&
          s['id']?.toString() == selectedSub['id']?.toString(),
      includeTopOption: true,
      topOptionTitle: 'All Team Members',
      topOptionSubtitle: 'Show requests from everyone',
      isTopOptionSelected: _selectedSubId == null,
      onSelectTopOption: () {
        setState(() => _selectedSubId = null);
        _loadApprovals();
      },
      topOptionExtraSearchTerms: const ['all', 'team', 'everyone'],
      primaryColor: AppColors.primary,
      title: 'Filter by Employee',
      onSelect: (s) {
        if (s == null) return;
        final id = int.tryParse(s['id']?.toString() ?? '');
        if (id == null) return;
        setState(() => _selectedSubId = id);
        _loadApprovals();
      },
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    // Hidden manager Approvals tab in Requests screen:
    // final approvalsLabel = _managerPendingCount > 0
    //     ? 'Approvals ($_managerPendingCount)'
    //     : 'Approvals';

    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F9),
      appBar: AppBar(
        title: Text(
          'Unlock Requests',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: AppColors.primary,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          tabs: [
            const Tab(text: 'New Request'),
            const Tab(text: 'My History'),
            // Hidden manager Approvals tab in Requests screen:
            // if (_isManager) Tab(text: approvalsLabel),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildNewRequestTab(),
          _buildHistoryTab(),
          // Hidden manager Approvals tab in Requests screen:
          // if (_isManager) _buildApprovalsTab(),
        ],
      ),
    );
  }

  // ── Tab 1: New Request ─────────────────────────────────────────────────────
  Widget _buildNewRequestTab() {
    if (_isLoadingTypes && _dynamicTypes.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_typesError != null && _dynamicTypes.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadUnlockTypesAndStatus,
        child: _buildErrorScrollState(
          message: _typesError!,
          onRetry: _loadUnlockTypesAndStatus,
        ),
      );
    }

    final option = _selectedOption;
    if (option == null) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadUnlockTypesAndStatus,
        child: _buildEmptyScrollState(
          icon: Icons.lock_open_outlined,
          title: 'No unlock request types available',
          subtitle: 'Pull down to refresh once request types are configured.',
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadUnlockTypesAndStatus,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Request Type Selector ──────────────────────────────────────
              _sectionLabel('Request Type'),
              const SizedBox(height: 10),
              _buildTypeSelector(),
              if (option.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          option.description,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.black87,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),

              // ── Dynamic Period Picker (when requires_period == true) ───────
              if (option.requiresPeriod) ...[
                _sectionLabel('Select Period*'),
                const SizedBox(height: 8),
                _buildPeriodSelector(),
                const SizedBox(height: 18),
              ],

              // ── Status Banner ──────────────────────────────────────────────
              _buildActiveStatusSection(option),
              const SizedBox(height: 20),

              // ── Dynamic Date Range (when requires_date_range == true) ──────
              if (option.requiresDateRange) ...[
                _sectionLabel('From Date*'),
                const SizedBox(height: 8),
                _buildDateField(
                  label: _dynamicFromDate == null
                      ? 'Select From Date'
                      : DateFormat('dd MMM yyyy').format(_dynamicFromDate!),
                  icon: Icons.calendar_today_outlined,
                  onTap: _isFormDisabled || _isLoadingDynamicStatus
                      ? null
                      : () => _pickDate(
                            current: _dynamicFromDate,
                            onPicked: (d) => setState(() {
                              _dynamicFromDate = d;
                              if (_dynamicToDate != null &&
                                  _dynamicToDate!.isBefore(d)) {
                                _dynamicToDate = d;
                              }
                            }),
                          ),
                ),
                const SizedBox(height: 16),
                _sectionLabel('To Date*'),
                const SizedBox(height: 8),
                _buildDateField(
                  label: _dynamicToDate == null
                      ? 'Select To Date'
                      : DateFormat('dd MMM yyyy').format(_dynamicToDate!),
                  icon: Icons.event_outlined,
                  onTap: _isFormDisabled || _isLoadingDynamicStatus
                      ? null
                      : () => _pickDate(
                            current: _dynamicToDate ?? _dynamicFromDate,
                            firstDate: _dynamicFromDate,
                            onPicked: (d) =>
                                setState(() => _dynamicToDate = d),
                          ),
                ),
                const SizedBox(height: 20),
              ],

              // ── Reason ─────────────────────────────────────────────────────
              _sectionLabel('Reason*'),
              const SizedBox(height: 8),
              TextFormField(
                controller: _reasonController,
                maxLines: 5,
                maxLength: 500,
                enabled: !_isFormDisabled && !_isLoadingDynamicStatus,
                style: GoogleFonts.poppins(fontSize: 14),
                decoration: InputDecoration(
                  hintText:
                      'Enter your reason for ${option.name.toLowerCase()}...',
                  hintStyle:
                      TextStyle(color: Colors.grey.shade400, fontSize: 13),
                  filled: true,
                  fillColor: (_isFormDisabled || _isLoadingDynamicStatus)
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
                    borderSide:
                        const BorderSide(color: AppColors.primary, width: 2),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.red),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.red, width: 2),
                  ),
                  counterStyle:
                      TextStyle(color: Colors.grey.shade500, fontSize: 11),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Reason is required.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 28),

              // ── Submit Button ──────────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: (_isSubmitting ||
                          _isFormDisabled ||
                          _isLoadingDynamicStatus)
                      ? null
                      : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor:
                        AppColors.primary.withValues(alpha: 0.35),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: (_isFormDisabled || _isLoadingDynamicStatus)
                        ? 0
                        : 2,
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
                            color: Colors.white.withValues(
                              alpha: (_isFormDisabled ||
                                      _isLoadingDynamicStatus)
                                  ? 0.55
                                  : 1,
                            ),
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

  Widget _buildTypeSelector() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 700 ? 3 : 2;
        const spacing = 10.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (cols - 1)) / cols;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: _dynamicTypes.map((opt) {
            final isSelected = opt.code == _selectedCode;
            return SizedBox(
              width: itemWidth,
              child: InkWell(
                onTap: () => _selectOption(opt),
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primary
                          : Colors.grey.shade300,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        UnlockUiHelpers.iconForCode(opt.code),
                        size: 20,
                        color: isSelected ? Colors.white : AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          opt.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isSelected ? Colors.white : Colors.black87,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildPeriodSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left, color: AppColors.primary),
            onPressed: _isSubmitting ? null : () => _changePeriod(-1),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_month_outlined,
                  size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                DateFormat('MMMM yyyy').format(_selectedPeriod),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right, color: AppColors.primary),
            onPressed: _isSubmitting ? null : () => _changePeriod(1),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveStatusSection(UnlockRequestType option) {
    if (_isLoadingDynamicStatus) {
      return _buildLoadingStatusCard();
    }

    if (_dynamicStatusError != null) {
      return _buildInlineRetryBanner(
        message: 'Could not verify lock status: $_dynamicStatusError',
        onRetry: _loadDynamicStatusForSelection,
      );
    }

    final status = _currentDynamicStatus;
    if (status == null) {
      return const SizedBox.shrink();
    }

    if (!status.locked) {
      final approvalNote = status.approvalStatus != null
          ? ' (Status: ${status.approvalStatus})'
          : '';
      return UnlockStatusBannerCard(
        icon: Icons.lock_open,
        color: Colors.green,
        title: '${option.name} Not Locked',
        subtitle:
            'Your ${option.name.toLowerCase()} is already editable$approvalNote. No unlock request is needed.',
      );
    }

    if (status.hasPending) {
      final pending = status.primaryPendingRequest;
      final formattedDate =
          UnlockUiHelpers.formatDate(pending?.requestedAt);
      final approver = pending?.approverName ?? 'your reporting manager';
      final pendingReason = pending?.reason ?? '';
      return UnlockStatusBannerCard(
        icon: Icons.hourglass_top_rounded,
        color: Colors.orange,
        title: 'Request Pending',
        subtitleWidget: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RichText(
              text: TextSpan(
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: Colors.black87,
                  height: 1.5,
                ),
                children: [
                  const TextSpan(text: 'Your last request, made on '),
                  TextSpan(
                    text: formattedDate,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const TextSpan(text: ', is pending approval from '),
                  TextSpan(
                    text: approver,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
            if (pendingReason.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Reason: $pendingReason',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  color: Colors.grey.shade700,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      );
    }

    final details = <String>[
      if (status.approvalStatus != null)
        'Current status: ${status.approvalStatus}',
      if (status.submittedAt != null)
        'Submitted: ${UnlockUiHelpers.formatDateTime(status.submittedAt)}',
    ].join(' · ');

    return UnlockStatusBannerCard(
      icon: Icons.lock_outline,
      color: AppColors.primary,
      title: 'Locked — Ready to Request Unlock',
      subtitle: details.isNotEmpty
          ? details
          : 'You can submit an unlock request to your manager below.',
    );
  }

  Widget _buildLoadingStatusCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Checking current lock status...',
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              color: Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInlineRetryBanner({
    required String message,
    required VoidCallback onRetry,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded,
              color: Colors.amber.shade800, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.poppins(
                fontSize: 11.5,
                color: Colors.black87,
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ── Tab 2: My History ──────────────────────────────────────────────────────
  Widget _buildHistoryTab() {
    return Column(
      children: [
        if (_dynamicTypes.isNotEmpty)
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip(
                    label: 'All',
                    selected: _historyFilterType == null,
                    onTap: () {
                      setState(() => _historyFilterType = null);
                      _loadHistory();
                    },
                  ),
                  const SizedBox(width: 8),
                  ..._dynamicTypes.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _buildFilterChip(
                        label: t.name,
                        selected: _historyFilterType == t.code,
                        onTap: () {
                          setState(() => _historyFilterType = t.code);
                          _loadHistory();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _loadHistory,
            child: _isLoadingHistory
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : _historyError != null
                    ? _buildErrorScrollState(
                        message: _historyError!,
                        onRetry: _loadHistory,
                      )
                    : _history.isEmpty
                        ? _buildEmptyScrollState(
                            icon: Icons.history,
                            title: 'No unlock history found',
                            subtitle:
                                'Submitted module unlock actions will appear here.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _history.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, index) =>
                                _buildHistoryCard(_history[index]),
                          ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryCard(UnlockHistoryEntry entry) {
    final actionColor = UnlockUiHelpers.statusColor(entry.action);
    final periodText =
        UnlockUiHelpers.formatPeriod(entry.periodMonth, entry.periodYear);
    final canOpenDetails =
        entry.unlockRequestId != null && entry.unlockRequestId! > 0;

    return InkWell(
      onTap: canOpenDetails
          ? () => _openDetailsSheet(
                entry.unlockRequestId!,
                isManagerView: false,
              )
          : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    UnlockUiHelpers.iconForCode(entry.requestTypeCode),
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    entry.requestTypeName,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      color: Colors.black87,
                    ),
                  ),
                ),
                UnlockStatusBadge(label: entry.action, color: actionColor),
                if (canOpenDetails) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded,
                      color: Colors.grey.shade400, size: 20),
                ],
              ],
            ),
            if (periodText != null || entry.fromDate != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (periodText != null)
                    _infoChip(Icons.calendar_month_outlined, periodText),
                  if (entry.fromDate != null)
                    _infoChip(
                      Icons.date_range_outlined,
                      entry.toDate != null
                          ? '${UnlockUiHelpers.formatDate(entry.fromDate)} - ${UnlockUiHelpers.formatDate(entry.toDate)}'
                          : UnlockUiHelpers.formatDate(entry.fromDate),
                    ),
                ],
              ),
            ],
            if (entry.remarks != null) ...[
              const SizedBox(height: 8),
              Text(
                entry.remarks!,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  color: Colors.black87,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (entry.actionByName != null)
                  Flexible(
                    child: Text(
                      'By ${entry.actionByName!}',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Text(
                  UnlockUiHelpers.formatDateTime(entry.actionAt),
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 3: Manager Approvals ───────────────────────────────────────────────
  Widget _buildApprovalsTab() {
    final selectedSub = _subordinates.cast<dynamic>().firstWhere(
          (s) => s['id']?.toString() == _selectedSubId?.toString(),
          orElse: () => null,
        );
    final selectedSubLabel = selectedSub != null
        ? SubordinateSearchSheet.extractName(selectedSub)
        : 'All Team Members';

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _approvalStatuses.map((status) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _buildFilterChip(
                        label: status,
                        selected: _approvalStatusFilter == status,
                        onTap: () {
                          setState(() => _approvalStatusFilter = status);
                          _loadApprovals();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (_dynamicTypes.isNotEmpty || _subordinates.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_dynamicTypes.isNotEmpty)
                      Expanded(
                        child: Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7F9FA),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String?>(
                              value: _approvalTypeFilter,
                              isExpanded: true,
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Colors.black87,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('All Types'),
                                ),
                                ..._dynamicTypes.map(
                                  (t) => DropdownMenuItem<String?>(
                                    value: t.code,
                                    child: Text(
                                      t.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (val) {
                                setState(() => _approvalTypeFilter = val);
                                _loadApprovals();
                              },
                            ),
                          ),
                        ),
                      ),
                    if (_dynamicTypes.isNotEmpty && _subordinates.isNotEmpty)
                      const SizedBox(width: 10),
                    if (_subordinates.isNotEmpty)
                      Expanded(
                        child: SubordinatePickerField(
                          label: selectedSubLabel,
                          hasSelection: _selectedSubId != null,
                          onTap: _openSubordinateFilter,
                          borderRadius: 10,
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _loadApprovals,
            child: _isLoadingApprovals
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : _approvalsError != null
                    ? _buildErrorScrollState(
                        message: _approvalsError!,
                        onRetry: _loadApprovals,
                      )
                    : _approvalRequests.isEmpty
                        ? _buildEmptyScrollState(
                            icon: Icons.inbox_outlined,
                            title:
                                'No ${_approvalStatusFilter.toLowerCase()} requests',
                            subtitle:
                                'Requests from your team will appear here.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _approvalRequests.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (_, index) =>
                                _buildApprovalCard(_approvalRequests[index]),
                          ),
          ),
        ),
      ],
    );
  }

  Widget _buildApprovalCard(UnlockRequestItem item) {
    final statusColor = UnlockUiHelpers.statusColor(item.status);
    final empName = item.employeeName ??
        (item.employeeId != null ? 'Employee #${item.employeeId}' : 'Employee');
    final periodText =
        UnlockUiHelpers.formatPeriod(item.periodMonth, item.periodYear);
    final isProcessing = _processingRequestId == item.id;

    return InkWell(
      onTap: () => _openDetailsSheet(item.id, isManagerView: true),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.05),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                    child: Text(
                      empName.isNotEmpty ? empName[0].toUpperCase() : '?',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          empName,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: Colors.black87,
                          ),
                        ),
                        if (item.employeeCode != null)
                          Text(
                            item.employeeCode!,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  UnlockStatusBadge(label: item.status, color: statusColor),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        UnlockUiHelpers.iconForCode(item.requestTypeCode),
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.requestTypeName,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          size: 18, color: Colors.grey.shade400),
                    ],
                  ),
                  if (periodText != null || item.fromDate != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (periodText != null)
                          _infoChip(Icons.calendar_month_outlined, periodText),
                        if (item.fromDate != null)
                          _infoChip(
                            Icons.date_range_outlined,
                            item.toDate != null
                                ? '${UnlockUiHelpers.formatDate(item.fromDate)} - ${UnlockUiHelpers.formatDate(item.toDate)}'
                                : UnlockUiHelpers.formatDate(item.fromDate),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    item.reason.isEmpty ? '—' : item.reason,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      color: Colors.black87,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Requested: ${UnlockUiHelpers.formatDateTime(item.requestedAt)}',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  if (item.isPending) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: isProcessing
                                ? null
                                : () => _handleManagerAction(item, 'REJECTED'),
                            icon: const Icon(Icons.close, size: 16),
                            label: const Text('Reject'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700,
                              side: BorderSide(color: Colors.red.shade300),
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isProcessing
                                ? null
                                : () => _handleManagerAction(item, 'APPROVED'),
                            icon: isProcessing
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check, size: 16),
                            label: const Text('Approve'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Shared UI widgets ──────────────────────────────────────────────────────
  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : Colors.black87,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: const Color(0xFFF2F4F7),
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(
        color: selected ? AppColors.primary : Colors.grey.shade300,
      ),
      onSelected: (_) => onTap(),
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.grey.shade700),
          const SizedBox(width: 4),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyScrollState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        Icon(icon, size: 54, color: Colors.grey.shade300),
        const SizedBox(height: 12),
        Center(
          child: Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Colors.grey.shade500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorScrollState({
    required String message,
    required VoidCallback onRetry,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 70),
        Icon(Icons.error_outline, size: 48, color: Colors.red.shade400),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 13, color: Colors.black87),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateField({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    final isDisabled = onTap == null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: isDisabled ? Colors.grey.shade100 : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDisabled ? Colors.grey.shade200 : Colors.grey.shade300,
          ),
          boxShadow: isDisabled
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: isDisabled ? Colors.grey.shade400 : AppColors.primary,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: isDisabled ? Colors.grey.shade500 : Colors.black87,
              ),
            ),
            const Spacer(),
            if (!isDisabled)
              Icon(Icons.arrow_drop_down, color: Colors.grey.shade400),
          ],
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
