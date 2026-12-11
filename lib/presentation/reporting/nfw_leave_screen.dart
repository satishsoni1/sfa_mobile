import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/api_service.dart';

const Color _kPrimaryTeal = Color(0xFF0B8482);

enum LeaveHalfSession {
  firstHalf,
  secondHalf,
}

class NfwLeaveSessionOption {
  final int id;
  final String label;
  final LeaveHalfSession half;

  const NfwLeaveSessionOption({
    required this.id,
    required this.label,
    required this.half,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is NfwLeaveSessionOption &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            label == other.label &&
            half == other.half;
  }

  @override
  int get hashCode => Object.hash(id, label, half);
}

class NfwLeaveSessionMetadataResult {
  final List<NfwLeaveSessionOption> sessions;
  final String? errorMessage;

  const NfwLeaveSessionMetadataResult({
    required this.sessions,
    this.errorMessage,
  });

  bool get isValid => errorMessage == null && sessions.length == 2;
}

class LeaveDurationResult {
  final double? duration;
  final String? errorMessage;
  final bool isIncomplete;

  const LeaveDurationResult._({
    this.duration,
    this.errorMessage,
    this.isIncomplete = false,
  });

  const LeaveDurationResult.valid(double value)
      : this._(duration: value);

  const LeaveDurationResult.invalid(String message)
      : this._(errorMessage: message);

  const LeaveDurationResult.incomplete()
      : this._(isIncomplete: true);

  bool get isValid =>
      duration != null && duration! > 0 && errorMessage == null && !isIncomplete;
}

LeaveHalfSession? _classifyHalfSession(Map<dynamic, dynamic> raw) {
  final candidates = <String>[
    raw['code']?.toString() ?? '',
    raw['half']?.toString() ?? '',
    raw['period']?.toString() ?? '',
    raw['session_type']?.toString() ?? '',
    raw['label']?.toString() ?? '',
  ];
  final String combined = candidates
      .map((c) => c.trim().toLowerCase())
      .where((c) => c.isNotEmpty)
      .join(' ');

  if (combined.isEmpty) return null;

  final bool matchesFirst = RegExp(
    r'\b(first[\s_-]*half|1st[\s_-]*half|fh|morning|am)\b',
  ).hasMatch(combined);
  final bool matchesSecond = RegExp(
    r'\b(second[\s_-]*half|2nd[\s_-]*half|sh|afternoon|pm)\b',
  ).hasMatch(combined);

  if (matchesFirst == matchesSecond) {
    return null;
  }

  return matchesFirst ? LeaveHalfSession.firstHalf : LeaveHalfSession.secondHalf;
}

NfwLeaveSessionMetadataResult parseNfwLeaveSessions(dynamic rawSessions) {
  if (rawSessions is! List || rawSessions.isEmpty) {
    return const NfwLeaveSessionMetadataResult(
      sessions: [],
      errorMessage:
          'Session options are missing from the server response. Please retry.',
    );
  }

  final List<NfwLeaveSessionOption> parsed = [];
  final Set<int> seenIds = {};
  final Set<String> seenLabels = {};
  final Set<LeaveHalfSession> seenHalves = {};

  for (final item in rawSessions) {
    if (item is! Map) {
      return const NfwLeaveSessionMetadataResult(
        sessions: [],
        errorMessage:
            'Malformed session option received from server. Please retry.',
      );
    }

    final int? id = item['id'] is int
        ? item['id'] as int
        : int.tryParse(item['id']?.toString().trim() ?? '');
    if (id == null) {
      return const NfwLeaveSessionMetadataResult(
        sessions: [],
        errorMessage:
            'A session option is missing a valid id from server. Please retry.',
      );
    }

    final String label = item['label']?.toString().trim() ?? '';
    if (label.isEmpty) {
      return const NfwLeaveSessionMetadataResult(
        sessions: [],
        errorMessage:
            'A session option is missing its label from server. Please retry.',
      );
    }

    final LeaveHalfSession? half = _classifyHalfSession(item);
    if (half == null) {
      return NfwLeaveSessionMetadataResult(
        sessions: const [],
        errorMessage:
            'Unrecognized session option "$label". Expected First Half and Second Half sessions.',
      );
    }

    if (!seenIds.add(id) ||
        !seenLabels.add(label) ||
        !seenHalves.add(half)) {
      return const NfwLeaveSessionMetadataResult(
        sessions: [],
        errorMessage:
            'Duplicate or conflicting session options received from server.',
      );
    }

    parsed.add(
      NfwLeaveSessionOption(
        id: id,
        label: label,
        half: half,
      ),
    );
  }

  if (!seenHalves.contains(LeaveHalfSession.firstHalf) ||
      !seenHalves.contains(LeaveHalfSession.secondHalf)) {
    return const NfwLeaveSessionMetadataResult(
      sessions: [],
      errorMessage:
          'Both First Half and Second Half sessions must be provided by server.',
    );
  }

  parsed.sort((a, b) => a.half.index.compareTo(b.half.index));
  return NfwLeaveSessionMetadataResult(sessions: parsed);
}

LeaveDurationResult calculateNfwLeaveDuration({
  required DateTime fromDate,
  required DateTime toDate,
  required NfwLeaveSessionOption? fromSession,
  required NfwLeaveSessionOption? toSession,
}) {
  final start = DateTime.utc(fromDate.year, fromDate.month, fromDate.day);
  final end = DateTime.utc(toDate.year, toDate.month, toDate.day);

  if (end.isBefore(start)) {
    return const LeaveDurationResult.invalid(
      'To Date cannot be before From Date.',
    );
  }

  if (fromSession == null || toSession == null) {
    return const LeaveDurationResult.incomplete();
  }

  final int inclusiveCalendarDays = end.difference(start).inDays + 1;

  if (inclusiveCalendarDays == 1 &&
      fromSession.half == LeaveHalfSession.secondHalf &&
      toSession.half == LeaveHalfSession.firstHalf) {
    return const LeaveDurationResult.invalid(
      'On the same date, Second Half to First Half is invalid.',
    );
  }

  final double duration = inclusiveCalendarDays -
      (fromSession.half == LeaveHalfSession.secondHalf ? 0.5 : 0.0) -
      (toSession.half == LeaveHalfSession.firstHalf ? 0.5 : 0.0);

  if (duration <= 0) {
    return const LeaveDurationResult.invalid(
      'Leave duration must be greater than 0.',
    );
  }

  return LeaveDurationResult.valid(duration);
}

String _formatLeaveDuration(double duration) {
  final bool isWhole = duration == duration.roundToDouble();
  final String numberText = isWhole
      ? duration.toInt().toString()
      : duration.toString();
  final String unit = duration <= 1.0 ? 'day' : 'days';
  return '$numberText $unit';
}

String _resolveSingleSessionValue(
  dynamic rawValue,
  Map<int, String> sessionLabelsById,
) {
  if (rawValue == null) return '';
  final String trimmed = rawValue.toString().trim();
  if (trimmed.isEmpty) return '';
  final int? sessionId = int.tryParse(trimmed);
  if (sessionId != null) {
    return sessionLabelsById[sessionId] ?? 'Session $sessionId';
  }
  return trimmed;
}

String formatNfwLeaveHistorySession(
  dynamic item,
  Map<int, String> sessionLabelsById,
) {
  if (item is! Map) return '';

  final String fromLabel = _resolveSingleSessionValue(
    item['from_session_label'] ??
        item['from_session_name'] ??
        item['from_session'],
    sessionLabelsById,
  );
  final String toLabel = _resolveSingleSessionValue(
    item['to_session_label'] ?? item['to_session_name'] ?? item['to_session'],
    sessionLabelsById,
  );

  if (fromLabel.isNotEmpty && toLabel.isNotEmpty) {
    return '$fromLabel → $toLabel';
  }
  if (fromLabel.isNotEmpty) {
    return 'From: $fromLabel';
  }
  if (toLabel.isNotEmpty) {
    return 'To: $toLabel';
  }

  final dynamic explicitLegacy = item['session_label'] ?? item['session_name'];
  if (explicitLegacy != null && explicitLegacy.toString().trim().isNotEmpty) {
    return explicitLegacy.toString().trim();
  }

  return _resolveSingleSessionValue(item['session'], sessionLabelsById);
}

class NfwLeaveScreen extends StatefulWidget {
  const NfwLeaveScreen({super.key});

  @override
  State<NfwLeaveScreen> createState() => _NfwLeaveScreenState();
}

class _NfwLeaveScreenState extends State<NfwLeaveScreen> {
  final ApiService _api = ApiService();
  List<dynamic> _leaves = [];
  Map<int, String> _sessionLabelsById = {};
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _api.getNfwLeaveHistory(),
        _api.getNfwLeaveTypes().catchError((_) => <String, dynamic>{}),
      ]);

      final history = results[0] as List<dynamic>;
      final typesData = results[1] as Map<String, dynamic>;
      final rawSessions = typesData['sessions'];

      final Map<int, String> sessionMap = {};
      if (rawSessions is List) {
        for (final s in rawSessions) {
          if (s is Map) {
            final int? id = int.tryParse(s['id']?.toString() ?? '');
            final String label = s['label']?.toString().trim() ?? '';
            if (id != null && label.isNotEmpty) {
              sessionMap[id] = label;
            }
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _leaves = history;
        _sessionLabelsById = sessionMap;
      });
    } catch (e) {
      debugPrint("Error fetching NFW leave history: $e");
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToAddScreen() async {
    final bool? result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ApplyNfwLeaveScreen(),
      ),
    );

    if (result == true) {
      _fetchHistory();
    }
  }

  DateTime _parseDisplayDate(dynamic item) {
    final candidates = [
      item['report_date'],
      item['from_date'],
      item['created_at'],
      item['visit_time'],
    ];
    for (final raw in candidates) {
      if (raw != null && raw.toString().trim().isNotEmpty) {
        final parsed = DateTime.tryParse(raw.toString().trim());
        if (parsed != null) return parsed;
      }
    }
    return DateTime.now();
  }

  String _formatDateRange(dynamic item) {
    final rawFrom = item['from_date']?.toString();
    final rawTo = item['to_date']?.toString();
    if (rawFrom != null && rawFrom.isNotEmpty) {
      final fromDt = DateTime.tryParse(rawFrom);
      final toDt = rawTo != null && rawTo.isNotEmpty ? DateTime.tryParse(rawTo) : null;
      if (fromDt != null && toDt != null) {
        if (fromDt.year == toDt.year &&
            fromDt.month == toDt.month &&
            fromDt.day == toDt.day) {
          return DateFormat('dd MMM yyyy').format(fromDt);
        }
        return '${DateFormat('dd MMM yyyy').format(fromDt)} - ${DateFormat('dd MMM yyyy').format(toDt)}';
      }
      if (fromDt != null) {
        return DateFormat('dd MMM yyyy').format(fromDt);
      }
    }
    return '';
  }

  String _resolveSessionText(dynamic item) {
    return formatNfwLeaveHistorySession(item, _sessionLabelsById);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FD),
      appBar: AppBar(
        title: Text(
          "Leave",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: _kPrimaryTeal,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _kPrimaryTeal))
          : _errorMessage != null && _leaves.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 52,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _fetchHistory,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kPrimaryTeal,
                      ),
                      child: const Text(
                        "Retry",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : _leaves.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.event_busy_outlined,
                    size: 60,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "No leave records found",
                    style: GoogleFonts.poppins(color: Colors.grey),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _fetchHistory,
              color: _kPrimaryTeal,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
                itemCount: _leaves.length,
                itemBuilder: (context, index) => _buildLeaveCard(_leaves[index]),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _navigateToAddScreen,
        backgroundColor: _kPrimaryTeal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          "APPLY LEAVE",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildLeaveCard(dynamic item) {
    final DateTime date = _parseDisplayDate(item);
    final String leaveTitle =
        (item['name'] ?? item['activity'] ?? item['leave_type'] ?? 'Leave')
            .toString();
    final String dateRangeText = _formatDateRange(item);
    final String sessionText = _resolveSessionText(item);
    final double? parsedDuration =
        double.tryParse(item['duration']?.toString() ?? '');
    final String durationText =
        parsedDuration != null ? _formatLeaveDuration(parsedDuration) : '';
    final String subtitleText = [
      if (dateRangeText.isNotEmpty) dateRangeText,
      if (sessionText.isNotEmpty) sessionText,
      if (durationText.isNotEmpty) durationText,
    ].join(' • ');

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _kPrimaryTeal.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Text(
                    DateFormat('dd').format(date),
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _kPrimaryTeal,
                    ),
                  ),
                  Text(
                    DateFormat('MMM').format(date).toUpperCase(),
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: _kPrimaryTeal,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    leaveTitle,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.black87,
                    ),
                  ),
                  if (subtitleText.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.date_range_outlined,
                            size: 14,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            subtitleText,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (item['remarks'] != null &&
                      item['remarks'].toString().trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      item['remarks'].toString(),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.check_circle_outline,
              color: Colors.green,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class ApplyNfwLeaveScreen extends StatefulWidget {
  const ApplyNfwLeaveScreen({super.key});

  @override
  State<ApplyNfwLeaveScreen> createState() => _ApplyNfwLeaveScreenState();
}

class _ApplyNfwLeaveScreenState extends State<ApplyNfwLeaveScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _remarksController = TextEditingController();

  final DateTime _reportDate = DateTime.now();
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();

  List<Map<String, dynamic>> _leaveTypes = [];
  List<NfwLeaveSessionOption> _sessions = [];
  String? _selectedLeaveName;
  NfwLeaveSessionOption? _selectedFromSession;
  NfwLeaveSessionOption? _selectedToSession;

  int _metaVersion = 0;
  bool _isLoadingMeta = true;
  bool _isSubmitting = false;
  String? _metaError;

  @override
  void initState() {
    super.initState();
    _fetchLeaveTypes();
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _fetchLeaveTypes() async {
    setState(() {
      _isLoadingMeta = true;
      _metaError = null;
    });

    try {
      final data = await _api.getNfwLeaveTypes();
      final rawTypes = data['leave_types'];
      final rawSessions = data['sessions'];

      final types = <Map<String, dynamic>>[];
      final seenTypeNames = <String>{};
      if (rawTypes is List) {
        for (final t in rawTypes) {
          if (t is Map) {
            final name = t['name']?.toString().trim() ?? '';
            if (name.isNotEmpty && seenTypeNames.add(name)) {
              types.add(Map<String, dynamic>.from(t));
            }
          }
        }
      }

      if (types.isEmpty) {
        if (!mounted) return;
        setState(() {
          _leaveTypes = [];
          _sessions = [];
          _selectedLeaveName = null;
          _selectedFromSession = null;
          _selectedToSession = null;
          _metaVersion++;
          _metaError =
              'No leave types available from the server. Please retry.';
        });
        return;
      }

      final sessionsResult = parseNfwLeaveSessions(rawSessions);
      if (!sessionsResult.isValid) {
        if (!mounted) return;
        setState(() {
          _leaveTypes = types;
          _sessions = [];
          _selectedLeaveName = null;
          _selectedFromSession = null;
          _selectedToSession = null;
          _metaVersion++;
          _metaError = sessionsResult.errorMessage;
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _leaveTypes = types;
        _sessions = sessionsResult.sessions;
        _selectedLeaveName = null;
        _selectedFromSession = null;
        _selectedToSession = null;
        _metaVersion++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _metaError = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _isLoadingMeta = false);
    }
  }

  Future<DateTime?> _pickDate({
    required DateTime initialDate,
    DateTime? firstDate,
  }) async {
    final now = DateTime.now();
    final effectiveFirst = firstDate ?? DateTime(2023);
    final effectiveInitial = initialDate.isBefore(effectiveFirst)
        ? effectiveFirst
        : initialDate;

    return showDatePicker(
      context: context,
      initialDate: effectiveInitial,
      firstDate: effectiveFirst,
      lastDate: DateTime(now.year + 5, 12, 31),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _kPrimaryTeal,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
  }

  LeaveDurationResult _calculateDuration() {
    return calculateNfwLeaveDuration(
      fromDate: _fromDate,
      toDate: _toDate,
      fromSession: _selectedFromSession,
      toSession: _selectedToSession,
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    if (_metaError != null || _leaveTypes.isEmpty || _sessions.isEmpty) {
      _showValidationError(
        _metaError ?? 'Leave metadata is not loaded. Please retry.',
      );
      return;
    }

    if (_selectedLeaveName == null || _selectedLeaveName!.trim().isEmpty) {
      _showValidationError('Please select a leave type.');
      return;
    }

    if (_selectedFromSession == null || _selectedToSession == null) {
      _showValidationError(
        'Please select both From Date Session and To Date Session.',
      );
      return;
    }

    final LeaveDurationResult durationResult = _calculateDuration();
    if (!durationResult.isValid) {
      _showValidationError(
        durationResult.errorMessage ?? 'Invalid leave dates or sessions.',
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await _api.submitNfwLeave(
        fromDate: _fromDate,
        toDate: _toDate,
        reportDate: _reportDate,
        name: _selectedLeaveName!,
        fromSession: _selectedFromSession!.id,
        toSession: _selectedToSession!.id,
        duration: durationResult.duration!,
        remarks: _remarksController.text.trim(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Leave Submitted Successfully!"),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        _showValidationError(msg);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showValidationError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
  }

  @override
  Widget build(BuildContext context) {
    final LeaveDurationResult durationResult = _calculateDuration();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          "Apply Leave",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: _kPrimaryTeal,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _isLoadingMeta
          ? const Center(child: CircularProgressIndicator(color: _kPrimaryTeal))
          : _metaError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 52,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _metaError!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _fetchLeaveTypes,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kPrimaryTeal,
                      ),
                      child: const Text(
                        "Retry",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel("Leave Type", isRequired: true),
                  DropdownButtonFormField<String>(
                    key: ValueKey('leave_type_$_metaVersion'),
                    initialValue: _selectedLeaveName,
                    isExpanded: true,
                    decoration: _inputDecoration("Select Leave Type"),
                    items: _leaveTypes.map((type) {
                      final String name = type['name']?.toString().trim() ?? '';
                      final String code = type['code']?.toString().trim() ?? '';
                      return DropdownMenuItem<String>(
                        value: name,
                        child: Text(
                          code.isNotEmpty ? "$name ($code)" : name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) => setState(() => _selectedLeaveName = val),
                  ),
                  const SizedBox(height: 20),

                  _buildEndpointSection(
                    dateLabel: 'From Date',
                    date: _fromDate,
                    onPickDate: () async {
                      final picked = await _pickDate(initialDate: _fromDate);
                      if (picked != null) {
                        setState(() {
                          _fromDate = picked;
                          if (_toDate.isBefore(picked)) {
                            _toDate = picked;
                          }
                        });
                      }
                    },
                    sessionLabel: 'From Date Session',
                    sessionHint: 'Select From Session',
                    sessionFieldKey: ValueKey('from_session_$_metaVersion'),
                    selectedSession: _selectedFromSession,
                    onSessionChanged: (val) =>
                        setState(() => _selectedFromSession = val),
                  ),
                  const SizedBox(height: 16),

                  _buildEndpointSection(
                    dateLabel: 'To Date',
                    date: _toDate,
                    onPickDate: () async {
                      final picked = await _pickDate(
                        initialDate: _toDate,
                        firstDate: _fromDate,
                      );
                      if (picked != null) {
                        setState(() => _toDate = picked);
                      }
                    },
                    sessionLabel: 'To Date Session',
                    sessionHint: 'Select To Session',
                    sessionFieldKey: ValueKey('to_session_$_metaVersion'),
                    selectedSession: _selectedToSession,
                    onSessionChanged: (val) =>
                        setState(() => _selectedToSession = val),
                  ),
                  const SizedBox(height: 16),

                  _buildDurationSummary(durationResult),
                  const SizedBox(height: 20),

                  _buildLabel("Remarks"),
                  TextField(
                    controller: _remarksController,
                    maxLines: 3,
                    decoration: _inputDecoration("Describe reason / details..."),
                  ),
                  const SizedBox(height: 28),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kPrimaryTeal,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: _isSubmitting
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              "SUBMIT LEAVE",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildEndpointSection({
    required String dateLabel,
    required DateTime date,
    required VoidCallback onPickDate,
    required String sessionLabel,
    required String sessionHint,
    required Key sessionFieldKey,
    required NfwLeaveSessionOption? selectedSession,
    required ValueChanged<NfwLeaveSessionOption?> onSessionChanged,
  }) {
    final Widget dateWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(dateLabel, isRequired: true),
        _buildDateField(
          date: date,
          format: 'dd MMM yyyy',
          onTap: onPickDate,
        ),
      ],
    );

    final Widget sessionWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(sessionLabel, isRequired: true),
        DropdownButtonFormField<NfwLeaveSessionOption>(
          key: sessionFieldKey,
          initialValue: selectedSession,
          isExpanded: true,
          decoration: _inputDecoration(sessionHint),
          items: _sessions.map((session) {
            return DropdownMenuItem<NfwLeaveSessionOption>(
              value: session,
              child: Text(
                session.label,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: onSessionChanged,
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 500) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: dateWidget),
                const SizedBox(width: 12),
                Expanded(flex: 6, child: sessionWidget),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              dateWidget,
              const SizedBox(height: 14),
              sessionWidget,
            ],
          );
        },
      ),
    );
  }

  Widget _buildDurationSummary(LeaveDurationResult result) {
    final Color bgColor;
    final Color borderColor;
    final Color textColor;
    final IconData icon;
    final String text;

    if (result.errorMessage != null) {
      bgColor = Colors.red.shade50;
      borderColor = Colors.red.shade200;
      textColor = Colors.red.shade800;
      icon = Icons.error_outline;
      text = result.errorMessage!;
    } else if (result.isValid) {
      bgColor = _kPrimaryTeal.withValues(alpha: 0.08);
      borderColor = _kPrimaryTeal.withValues(alpha: 0.3);
      textColor = _kPrimaryTeal;
      icon = Icons.schedule;
      text = 'Duration: ${_formatLeaveDuration(result.duration!)}';
    } else {
      bgColor = Colors.grey.shade100;
      borderColor = Colors.grey.shade300;
      textColor = Colors.grey.shade700;
      icon = Icons.info_outline;
      text = 'Select From and To sessions to calculate duration';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: textColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: result.isValid ? FontWeight.w600 : FontWeight.w500,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateField({
    required DateTime date,
    required String format,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: _buildInputContainer(
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today,
              color: _kPrimaryTeal,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                DateFormat(format).format(date),
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.black87,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text, {bool isRequired = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text.rich(
        TextSpan(
          text: text,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: Colors.black87,
          ),
          children: isRequired
              ? const [
                  TextSpan(
                    text: ' *',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ]
              : const [],
        ),
      ),
    );
  }

  Widget _buildInputContainer({required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade400),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintText: hint,
    );
  }
}
