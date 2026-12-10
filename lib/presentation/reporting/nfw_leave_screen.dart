import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/api_service.dart';

const Color _kPrimaryTeal = Color(0xFF0B8482);

String _formatLeaveDuration(double duration) {
  final bool isWhole = duration == duration.roundToDouble();
  final String numberText = isWhole
      ? duration.toInt().toString()
      : duration.toString();
  final String unit = duration <= 1.0 ? 'day' : 'days';
  return '$numberText $unit';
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
            final String label = s['label']?.toString() ?? '';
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
      MaterialPageRoute(builder: (_) => const ApplyNfwLeaveScreen()),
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
    final explicit = item['session_label'] ?? item['session_name'];
    if (explicit != null && explicit.toString().trim().isNotEmpty) {
      return explicit.toString().trim();
    }
    final rawSession = item['session'];
    if (rawSession == null) return '';
    final int? sessionId = int.tryParse(rawSession.toString());
    if (sessionId != null) {
      return _sessionLabelsById[sessionId] ?? 'Session $sessionId';
    }
    return rawSession.toString().trim();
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
                      children: [
                        const Icon(
                          Icons.date_range_outlined,
                          size: 14,
                          color: Colors.grey,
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
  List<Map<String, dynamic>> _sessions = [];
  String? _selectedLeaveName;
  String? _selectedSessionLabel;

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
      if (rawTypes is List) {
        for (final t in rawTypes) {
          if (t is Map) {
            types.add(Map<String, dynamic>.from(t));
          }
        }
      }

      final sessions = <Map<String, dynamic>>[];
      if (rawSessions is List) {
        for (final s in rawSessions) {
          if (s is Map) {
            sessions.add(Map<String, dynamic>.from(s));
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _leaveTypes = types;
        _sessions = sessions;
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

  double _calculateDuration() {
    final start = DateTime.utc(_fromDate.year, _fromDate.month, _fromDate.day);
    final end = DateTime.utc(_toDate.year, _toDate.month, _toDate.day);
    final int calendarDays = end.difference(start).inDays + 1;
    if (calendarDays <= 0) return 0.0;

    final String label = _selectedSessionLabel?.trim() ?? '';
    if (label.isEmpty) {
      return calendarDays.toDouble();
    }

    Map<String, dynamic>? selectedSession;
    for (final s in _sessions) {
      if ((s['label']?.toString().trim() ?? '') == label) {
        selectedSession = s;
        break;
      }
    }

    final bool isFullDay = selectedSession?['is_half_day'] == false ||
        label.toLowerCase().contains('full');
    if (isFullDay) {
      return calendarDays.toDouble();
    }

    return calendarDays - 0.5;
  }

  Future<void> _submit() async {
    if (_selectedLeaveName == null ||
        _selectedSessionLabel == null ||
        _selectedSessionLabel!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please select leave type and session"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_toDate.isBefore(
      DateTime(_fromDate.year, _fromDate.month, _fromDate.day),
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("To date cannot be before From date"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final double duration = _calculateDuration();
      await _api.submitNfwLeave(
        fromDate: _fromDate,
        toDate: _toDate,
        reportDate: _reportDate,
        name: _selectedLeaveName!,
        session: _selectedSessionLabel!,
        duration: duration,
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final double duration = _calculateDuration();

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
                  _buildLabel("Report Date"),
                  _buildDateField(
                    date: _reportDate,
                    format: 'dd MMMM yyyy',
                    isReadOnly: true,
                  ),
                  const SizedBox(height: 24),

                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel("From Date", isRequired: true),
                            _buildDateField(
                              date: _fromDate,
                              format: 'dd MMM yyyy',
                              onTap: () async {
                                final picked = await _pickDate(
                                  initialDate: _fromDate,
                                );
                                if (picked != null) {
                                  setState(() {
                                    _fromDate = picked;
                                    if (_toDate.isBefore(picked)) {
                                      _toDate = picked;
                                    }
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLabel("To Date", isRequired: true),
                            _buildDateField(
                              date: _toDate,
                              format: 'dd MMM yyyy',
                              onTap: () async {
                                final picked = await _pickDate(
                                  initialDate: _toDate,
                                  firstDate: _fromDate,
                                );
                                if (picked != null) {
                                  setState(() => _toDate = picked);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      "Duration: ${_formatLeaveDuration(duration)}",
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _kPrimaryTeal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  _buildLabel("Leave Type", isRequired: true),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedLeaveName,
                    isExpanded: true,
                    decoration: _inputDecoration("Select Leave Type"),
                    items: _leaveTypes.map((type) {
                      final String name = type['name']?.toString() ?? '';
                      final String code = type['code']?.toString() ?? '';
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
                  const SizedBox(height: 24),

                  _buildLabel("Session", isRequired: true),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedSessionLabel,
                    isExpanded: true,
                    decoration: _inputDecoration("Select Session"),
                    items: _sessions.map((session) {
                      final String label = session['label']?.toString() ?? '';
                      return DropdownMenuItem<String>(
                        value: label,
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) =>
                        setState(() => _selectedSessionLabel = val),
                  ),
                  const SizedBox(height: 24),

                  _buildLabel("Remarks"),
                  TextField(
                    controller: _remarksController,
                    maxLines: 3,
                    decoration: _inputDecoration("Describe reason / details..."),
                  ),
                  const SizedBox(height: 32),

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

  Widget _buildDateField({
    required DateTime date,
    required String format,
    VoidCallback? onTap,
    bool isReadOnly = false,
  }) {
    final content = _buildInputContainer(
      backgroundColor: isReadOnly ? Colors.grey.shade100 : null,
      child: Row(
        children: [
          Icon(
            Icons.calendar_today,
            color: isReadOnly ? Colors.grey.shade600 : _kPrimaryTeal,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              DateFormat(format).format(date),
              style: TextStyle(
                fontSize: 14,
                color: isReadOnly ? Colors.grey.shade700 : Colors.black87,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isReadOnly)
            Icon(Icons.lock_outline, color: Colors.grey.shade500, size: 16),
        ],
      ),
    );

    if (isReadOnly || onTap == null) {
      return content;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: content,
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

  Widget _buildInputContainer({
    required Widget child,
    Color? backgroundColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(color: Colors.grey.shade400),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintText: hint,
    );
  }
}
