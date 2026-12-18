import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/models/doctor_brand_priority_models.dart';
import '../../data/services/api_service.dart';

class DoctorPriorityEditorScreen extends StatefulWidget {
  final MclDoctorPriority doctor;
  final List<BrandPriorityBrand> availableBrands;
  final int? minRequiredBrands;
  final ScheduleOptions? scheduleOptions;
  final bool isReadOnly;

  const DoctorPriorityEditorScreen({
    super.key,
    required this.doctor,
    required this.availableBrands,
    this.minRequiredBrands,
    this.scheduleOptions,
    this.isReadOnly = false,
  });

  @override
  State<DoctorPriorityEditorScreen> createState() =>
      _DoctorPriorityEditorScreenState();
}

class _DoctorPriorityEditorScreenState
    extends State<DoctorPriorityEditorScreen> {
  static const Color _purple = Color(0xFF4A148C);
  static const Color _plum = Color(0xFF6A1B9A);
  static const List<String> _fallbackDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  late List<DoctorPriorityItem> _priorities;
  late List<BrandPriorityBrand> _doctorBrands;
  late List<String> _pathfinderBrands;
  int? _minRequiredBrands;
  int? _corePrioritySlots;
  ScheduleOptions? _scheduleOptions;
  late final List<String> _initialClusters;

  final Set<String> _selectedDays = {};
  bool _isDayWise = false;
  String? _commonTimeSlot;
  final Map<String, String> _dayWiseTimes = {};

  String _initialDaysKey = '';
  bool _initialIsDayWise = false;
  String _initialCommonTime = '';
  String _initialDayWiseKey = '';

  late bool _isScheduleExpanded;
  int _dropdownResetTick = 0;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _doctorBrands = List<BrandPriorityBrand>.from(widget.availableBrands);
    _pathfinderBrands = List<String>.from(widget.doctor.pathfinderBrands);
    _minRequiredBrands = widget.minRequiredBrands;
    _corePrioritySlots = widget.doctor.corePrioritySlots ?? widget.minRequiredBrands;
    _scheduleOptions = widget.scheduleOptions ?? widget.doctor.scheduleOptions;

    _applyParsedSchedule(
      widget.doctor.preferredCallDays,
      widget.doctor.preferredCallTime,
      updateInitialSnapshot: true,
    );
    _isScheduleExpanded = !widget.isReadOnly && !_isScheduleValid;

    _priorities = widget.doctor.priorities
        .map((p) => DoctorPriorityItem(
              priorityRank: p.priorityRank,
              brandCluster: p.brandCluster,
              brandName: p.brandName,
              priorityLabel: p.priorityLabel,
              isPathfinder: p.isPathfinder,
              isCampaign: p.isCampaign,
              slotType: p.slotType,
              isNonPathfinderCcd: p.isNonPathfinderCcd,
              campaignDayPromoted: p.campaignDayPromoted,
            ))
        .toList();
    _reindexPriorities();
    _initialClusters = _priorities
        .map((p) => p.brandCluster.trim().toLowerCase())
        .toList();
    _loadDoctorContext();
  }

  Future<void> _loadDoctorContext() async {
    try {
      final results = await Future.wait([
        ApiService()
            .getDoctorBrandPriorityBrands(doctorId: widget.doctor.doctorId)
            .catchError((_) => <String, dynamic>{}),
        ApiService()
            .getSingleDoctorBrandPriority(widget.doctor.doctorId)
            .catchError((_) => <String, dynamic>{}),
      ]);

      final brandPoolResp = results[0];
      final doctorResp = results[1];
      if (!mounted) return;

      final poolData = brandPoolResp['data'];
      final rawBrands = poolData is Map ? poolData['brands'] : null;
      final loadedBrands = (rawBrands is List)
          ? rawBrands
              .whereType<Map>()
              .map((b) => BrandPriorityBrand.fromJson(Map<String, dynamic>.from(b)))
              .toList()
          : <BrandPriorityBrand>[];
      final poolMin = poolData is Map
          ? int.tryParse(poolData['min_required_brands']?.toString() ?? '')
          : null;

      final docPayload = doctorResp['data'] is Map
          ? Map<String, dynamic>.from(doctorResp['data'] as Map)
          : (doctorResp.containsKey('doctor_id') ? doctorResp : null);
      final freshDoc =
          docPayload != null ? MclDoctorPriority.fromJson(docPayload) : null;
      final rawSched = (docPayload != null ? docPayload['schedule_options'] : null) ??
          doctorResp['schedule_options'];
      final freshSched = rawSched is Map
          ? ScheduleOptions.fromJson(Map<String, dynamic>.from(rawSched))
          : freshDoc?.scheduleOptions;

      setState(() {
        if (loadedBrands.isNotEmpty) {
          _doctorBrands = loadedBrands;
        }
        if (poolMin != null && poolMin > 0) {
          _minRequiredBrands = poolMin;
        }
        if (freshSched != null) {
          _scheduleOptions = freshSched;
        }
        if (freshDoc != null) {
          if (freshDoc.pathfinderBrands.isNotEmpty) {
            _pathfinderBrands = freshDoc.pathfinderBrands;
          }
          if (freshDoc.corePrioritySlots != null &&
              freshDoc.corePrioritySlots! > 0) {
            _corePrioritySlots = freshDoc.corePrioritySlots!;
          }
          if (!_hasScheduleUnsavedChanges) {
            final daysToApply = freshDoc.preferredCallDays ?? widget.doctor.preferredCallDays;
            final timeToApply = freshDoc.preferredCallTime ?? widget.doctor.preferredCallTime;
            _applyParsedSchedule(
              daysToApply,
              timeToApply,
              updateInitialSnapshot: true,
            );
          } else {
            _normalizeCurrentSlots();
          }
        } else if (freshSched != null) {
          _normalizeCurrentSlots();
        }
      });
    } catch (_) {
      // Keep constructor fallback values silently for Cycle-1 / offline resilience
    }
  }

  List<String> get _availableDays {
    final opts = _scheduleOptions;
    if (opts != null && opts.days.isNotEmpty) return opts.days;
    return _fallbackDays;
  }

  List<TimeSlotOption> get _timeSlots => _scheduleOptions?.timeSlots ?? const [];

  bool get _allowDayWiseSlots => _scheduleOptions?.allowDayWiseSlots ?? true;

  static const String _pickCustomTimeSentinel = '__pick_custom_time__';

  TimeOfDay _parseCustomInitialTime(String? raw) {
    final s = (raw ?? '').trim();
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$', caseSensitive: false)
        .firstMatch(s);
    if (match != null) {
      var h = int.tryParse(match.group(1) ?? '') ?? 11;
      final m = int.tryParse(match.group(2) ?? '') ?? 0;
      final ap = (match.group(3) ?? '').toUpperCase();
      if (ap == 'PM' && h < 12) h += 12;
      if (ap == 'AM' && h == 12) h = 0;
      return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
    }
    return const TimeOfDay(hour: 11, minute: 0);
  }

  String _formatTimeOfDay12h(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final minute = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  Future<void> _pickCustomAvailabilityTime({String? day}) async {
    if (widget.isReadOnly) return;
    final current = day != null ? _dayWiseTimes[day] : _commonTimeSlot;
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseCustomInitialTime(current),
      helpText: day != null
          ? 'Doctor availability time ($day)'
          : 'Doctor availability time',
    );
    if (picked == null || !mounted) return;
    final formatted = _formatTimeOfDay12h(picked);
    setState(() {
      if (day != null) {
        _dayWiseTimes[day] = formatted;
      } else {
        _commonTimeSlot = formatted;
      }
    });
  }

  String _canonicalDay(String raw) {
    final lower = raw.trim().toLowerCase();
    for (final d in _availableDays) {
      if (d.toLowerCase() == lower) return d;
    }
    return raw.trim();
  }

  String? _resolveSlotValue(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final matched = _scheduleOptions?.findMatchingSlot(trimmed);
    return matched != null ? matched.value : trimmed;
  }

  void _normalizeCurrentSlots() {
    if (_commonTimeSlot != null) {
      _commonTimeSlot = _resolveSlotValue(_commonTimeSlot);
    }
    final keys = _dayWiseTimes.keys.toList();
    for (final k in keys) {
      final resolved = _resolveSlotValue(_dayWiseTimes[k]);
      if (resolved != null) {
        _dayWiseTimes[k] = resolved;
      }
    }
  }

  void _applyParsedSchedule(
    String? daysRaw,
    String? timeRaw, {
    bool updateInitialSnapshot = false,
  }) {
    _selectedDays.clear();
    _dayWiseTimes.clear();
    _commonTimeSlot = null;
    _isDayWise = false;

    if (daysRaw != null && daysRaw.trim().isNotEmpty) {
      for (final token in daysRaw.split(',')) {
        final c = _canonicalDay(token);
        if (c.isNotEmpty) _selectedDays.add(c);
      }
    }

    final cleanTime = timeRaw?.trim() ?? '';
    if (cleanTime.isNotEmpty) {
      final looksDayWise = cleanTime.contains('|') ||
          RegExp(r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)\s*:', caseSensitive: false)
              .hasMatch(cleanTime);
      if (looksDayWise) {
        _isDayWise = true;
        for (final part in cleanTime.split('|')) {
          final seg = part.trim();
          final colonIdx = seg.indexOf(':');
          if (colonIdx > 0) {
            final dayPart = _canonicalDay(seg.substring(0, colonIdx));
            final slotPart = _resolveSlotValue(seg.substring(colonIdx + 1));
            if (dayPart.isNotEmpty) {
              _selectedDays.add(dayPart);
              if (slotPart != null && slotPart.isNotEmpty) {
                _dayWiseTimes[dayPart] = slotPart;
              }
            }
          }
        }
      } else {
        _isDayWise = false;
        _commonTimeSlot = _resolveSlotValue(cleanTime);
      }
    }

    if (updateInitialSnapshot) {
      _initialDaysKey = _buildDaysKey();
      _initialIsDayWise = _isDayWise;
      _initialCommonTime = (_commonTimeSlot ?? '').trim();
      _initialDayWiseKey = _buildDayWiseKey();
    }
  }

  List<String> get _orderedSelectedDays {
    final result = <String>[];
    for (final d in _availableDays) {
      if (_selectedDays.contains(d)) result.add(d);
    }
    for (final d in _selectedDays) {
      if (!result.contains(d)) result.add(d);
    }
    return result;
  }

  String _buildDaysKey() => _orderedSelectedDays.join(',');

  String _buildDayWiseKey() => _orderedSelectedDays
      .map((d) => '$d:${(_dayWiseTimes[d] ?? '').trim()}')
      .join('|');

  bool get _hasScheduleUnsavedChanges {
    if (_buildDaysKey() != _initialDaysKey) return true;
    if (_isDayWise != _initialIsDayWise) return true;
    if (_isDayWise) {
      return _buildDayWiseKey() != _initialDayWiseKey;
    }
    return (_commonTimeSlot ?? '').trim() != _initialCommonTime;
  }

  void _toggleDay(String day) {
    if (widget.isReadOnly) return;
    setState(() {
      if (_selectedDays.contains(day)) {
        _selectedDays.remove(day);
      } else {
        _selectedDays.add(day);
        if (_isDayWise &&
            (_dayWiseTimes[day] == null || _dayWiseTimes[day]!.isEmpty) &&
            _commonTimeSlot != null) {
          _dayWiseTimes[day] = _commonTimeSlot!;
        }
      }
    });
  }

  void _toggleDayWiseMode(bool val) {
    if (widget.isReadOnly) return;
    setState(() {
      _isDayWise = val;
      if (val) {
        if (_commonTimeSlot != null && _commonTimeSlot!.trim().isNotEmpty) {
          for (final d in _selectedDays) {
            if (_dayWiseTimes[d] == null || _dayWiseTimes[d]!.isEmpty) {
              _dayWiseTimes[d] = _commonTimeSlot!;
            }
          }
        }
      } else {
        if (_commonTimeSlot == null || _commonTimeSlot!.isEmpty) {
          for (final d in _orderedSelectedDays) {
            final t = _dayWiseTimes[d]?.trim();
            if (t != null && t.isNotEmpty) {
              _commonTimeSlot = t;
              break;
            }
          }
        }
      }
    });
  }

  bool get _isScheduleValid => _scheduleValidationMessage == null;

  String? get _scheduleValidationMessage {
    final days = _orderedSelectedDays;
    if (days.isEmpty) {
      return 'Select at least 1 preferred call day.';
    }
    if (_isDayWise) {
      final missing = days
          .where((d) => (_dayWiseTimes[d] ?? '').trim().isEmpty)
          .toList();
      if (missing.isNotEmpty) {
        return 'Select a time slot for ${missing.join(', ')}.';
      }
    } else {
      if ((_commonTimeSlot ?? '').trim().isEmpty) {
        return 'Select a preferred time slot.';
      }
    }
    return null;
  }

  bool get _hasUnsavedChanges {
    if (widget.isReadOnly) return false;
    if (_hasScheduleUnsavedChanges) return true;
    if (_priorities.length != _initialClusters.length) return true;
    for (int i = 0; i < _priorities.length; i++) {
      if (_priorities[i].brandCluster.trim().toLowerCase() !=
          _initialClusters[i]) {
        return true;
      }
    }
    return false;
  }

  String get _cleanDoctorName => widget.doctor.formattedDoctorName.isNotEmpty
      ? widget.doctor.formattedDoctorName
      : widget.doctor.doctorName;

  void _reindexPriorities() {
    for (int i = 0; i < _priorities.length; i++) {
      _priorities[i].priorityRank = i + 1;
    }
  }

  bool _isBrandAdded(String cluster) {
    final lower = cluster.trim().toLowerCase();
    return _priorities.any((p) => p.brandCluster.trim().toLowerCase() == lower);
  }

  BrandPriorityBrand? _findBrandMeta(String cluster) {
    final lower = cluster.trim().toLowerCase();
    for (final b in _doctorBrands) {
      if (b.brandCluster.trim().toLowerCase() == lower) return b;
    }
    return null;
  }

  bool _isPathfinderBrand(String cluster, {DoctorPriorityItem? item}) {
    if (item?.isPathfinder == true) return true;
    final meta = _findBrandMeta(cluster);
    if (meta?.isPathfinder == true) return true;
    final lower = cluster.trim().toLowerCase();
    return _pathfinderBrands.any((b) => b.trim().toLowerCase() == lower);
  }

  bool _isCampaignBrand(String cluster, {DoctorPriorityItem? item}) {
    if (item?.isCampaign == true) return true;
    return _findBrandMeta(cluster)?.isCampaign == true;
  }

  bool _isNonPathfinderCcdBrand(String cluster, {DoctorPriorityItem? item}) {
    if (item?.isNonPathfinderCcd == true) return true;
    return _findBrandMeta(cluster)?.isNonPathfinderCcd == true;
  }

  bool get _hasMinBrands =>
      _minRequiredBrands == null ||
      _minRequiredBrands! <= 0 ||
      _priorities.length >= _minRequiredBrands!;
  bool get _canSave =>
      !widget.isReadOnly &&
      _hasMinBrands &&
      _priorities.isNotEmpty &&
      _isScheduleValid;

  void _onReorder(int oldIndex, int newIndex) {
    if (widget.isReadOnly) return;
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _priorities.removeAt(oldIndex);
      _priorities.insert(newIndex, item);
      _reindexPriorities();
    });
  }

  void _removePriority(int index) {
    if (widget.isReadOnly) return;
    setState(() {
      _priorities.removeAt(index);
      _reindexPriorities();
    });
  }

  void _showAddBrandSheet() {
    if (widget.isReadOnly) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AddBrandSheet(
        allBrands: _doctorBrands,
        pathfinderBrands: _pathfinderBrands,
        isBrandAdded: _isBrandAdded,
        currentPriorityCount: _priorities.length,
        corePrioritySlots: _corePrioritySlots,
        onConfirm: (selectedBrands) {
          setState(() {
            for (final brand in selectedBrands) {
              if (!_isBrandAdded(brand.brandCluster)) {
                _priorities.add(DoctorPriorityItem(
                  priorityRank: _priorities.length + 1,
                  brandCluster: brand.brandCluster,
                  brandName: brand.brandName,
                  isPathfinder: brand.isPathfinder,
                  isCampaign: brand.isCampaign,
                  isNonPathfinderCcd: brand.isNonPathfinderCcd,
                ));
              }
            }
            _reindexPriorities();
          });
        },
      ),
    );
  }

  Future<void> _savePriorities() async {
    if (_priorities.isEmpty) {
      _showSnack(
        'Please select at least 1 brand priority.',
        Colors.red.shade700,
      );
      return;
    }
    if (!_hasMinBrands) {
      _showSnack(
        'Minimum $_minRequiredBrands brand priorities required (current: ${_priorities.length}).',
        Colors.red.shade700,
      );
      return;
    }
    if (!_isScheduleValid) {
      setState(() => _isScheduleExpanded = true);
      _showSnack(
        'Preferred Call Day and Preferred Call Time are compulsory before saving doctor brand priorities.',
        Colors.red.shade700,
        duration: const Duration(seconds: 4),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final payload = _priorities.map((p) => p.toJson()).toList();
      final orderedDays = _orderedSelectedDays;
      if (_isDayWise) {
        final schedulePayload = orderedDays
            .map((d) => {
                  'day': d,
                  'time': _dayWiseTimes[d]!.trim(),
                })
            .toList();
        await ApiService().saveDoctorBrandPriority(
          widget.doctor.doctorId,
          payload,
          preferredCallSchedule: schedulePayload,
        );
      } else {
        await ApiService().saveDoctorBrandPriority(
          widget.doctor.doctorId,
          payload,
          preferredCallDays: orderedDays.join(', '),
          preferredCallTime: _commonTimeSlot!.trim(),
        );
      }
      if (mounted) {
        _showSnack(
          'Priorities saved for $_cleanDoctorName!',
          Colors.green.shade700,
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        _showSnack(
          e.toString().replaceFirst('Exception: ', ''),
          Colors.red.shade700,
          duration: const Duration(seconds: 5),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String msg, Color bg, {Duration duration = const Duration(seconds: 3)}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.poppins(fontSize: 13)),
      backgroundColor: bg,
      behavior: SnackBarBehavior.floating,
      duration: duration,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
    ));
  }

  Future<bool> _onWillPop() async {
    if (_isSaving) return false;
    if (!_hasUnsavedChanges) return true;

    final primaryBtnStyle = ElevatedButton.styleFrom(
      backgroundColor: _purple,
      foregroundColor: Colors.white,
      elevation: 3,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
    );

    final decision = await showDialog<_LeaveDecision>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(
              _canSave ? Icons.save_outlined : Icons.warning_amber_rounded,
              color: _canSave ? _purple : Colors.orange.shade700,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Save Changes?',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _canSave
                  ? 'You have unsaved brand priority changes for $_cleanDoctorName. Do you want to save them before leaving, or discard your changes?'
                  : (!_hasMinBrands && _minRequiredBrands != null && _minRequiredBrands! > 0
                      ? 'You have unsaved brand priority changes for $_cleanDoctorName (minimum $_minRequiredBrands brands required). If you leave now, your changes will be lost.'
                      : (_scheduleValidationMessage != null
                          ? 'You have unsaved changes for $_cleanDoctorName (${_scheduleValidationMessage!}). If you leave now, your changes will be lost.'
                          : 'You have unsaved brand priority changes for $_cleanDoctorName. If you leave now, your changes will be lost.')),
              style: GoogleFonts.poppins(fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 20),
            if (_canSave) ...[
              ElevatedButton(
                style: primaryBtnStyle,
                onPressed: () => Navigator.pop(ctx, _LeaveDecision.save),
                child: Text(
                  'Save Changes',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, _LeaveDecision.discard),
                    child: Text(
                      'Discard',
                      style: GoogleFonts.poppins(
                        color: Colors.red.shade600,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, _LeaveDecision.stay),
                    child: Text(
                      'Stay',
                      style: GoogleFonts.poppins(
                        color: _purple,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              ElevatedButton(
                style: primaryBtnStyle,
                onPressed: () => Navigator.pop(ctx, _LeaveDecision.stay),
                child: Text(
                  'Keep Editing',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(ctx, _LeaveDecision.discard),
                child: Text(
                  'Discard Changes',
                  style: GoogleFonts.poppins(
                    color: Colors.red.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (decision == _LeaveDecision.save) {
      await _savePriorities();
      return false;
    }
    return decision == _LeaveDecision.discard;
  }

  Future<void> _handleCancelPressed() async {
    final shouldPop = await _onWillPop();
    if (shouldPop && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: const Color(0xFFF0F2F5),
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _cleanDoctorName,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: Colors.white,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              if (widget.doctor.speciality.isNotEmpty)
                Text(
                  widget.doctor.speciality,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.white70,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_purple, _plum],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          foregroundColor: Colors.white,
          elevation: 0,
          titleSpacing: 0,
        ),
        body: Column(
          children: [
            // ─── Doctor Meta Strip ────────────────────────────────────────
            _buildMetaStrip(),
            // ─── Responsive Scrollable Body (Header + Priorities) ──────────
            Expanded(
              child: _priorities.isEmpty && !widget.isReadOnly
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildRuleBanner(),
                          _buildPreferredCallScheduleCard(),
                          _buildEmptyState(),
                        ],
                      ),
                    )
                  : _buildPriorityList(),
            ),
          ],
        ),
        bottomNavigationBar: !widget.isReadOnly ? _buildBottomBar() : null,
      ),
    );
  }

  // ─── Doctor meta strip (route · qualification · status) ──────────────────

  Widget _buildMetaStrip() {
    final qual = widget.doctor.qualification;
    final route = widget.doctor.routeName;
    final status = widget.doctor.approvalStatus;

    if ((qual == null || qual.isEmpty) &&
        (route == null || route.isEmpty) &&
        status == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          if (qual != null && qual.isNotEmpty) ...[
            Icon(Icons.school_outlined, size: 15, color: Colors.grey.shade600),
            const SizedBox(width: 5),
            Text(qual,
                style:
                    GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade700)),
            const SizedBox(width: 12),
          ],
          if (route != null && route.isNotEmpty) ...[
            Icon(Icons.route_outlined, size: 15, color: Colors.grey.shade600),
            const SizedBox(width: 5),
            Expanded(
              child: Text(route,
                  style:
                      GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade700),
                  overflow: TextOverflow.ellipsis),
            ),
          ] else
            const Spacer(),
          if (status != null) _statusChip(status),
        ],
      ),
    );
  }

  Widget _statusChip(String status) {
    Color bg = Colors.grey.shade100;
    Color fg = Colors.grey.shade700;
    final s = status.toLowerCase();
    if (s == 'approved') {
      bg = Colors.green.shade50;
      fg = Colors.green.shade700;
    } else if (s == 'pending') {
      bg = Colors.blue.shade50;
      fg = Colors.blue.shade700;
    } else if (s == 'rejected') {
      bg = Colors.red.shade50;
      fg = Colors.red.shade700;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status.toUpperCase(),
        style: GoogleFonts.poppins(
            fontSize: 9, fontWeight: FontWeight.w700, color: fg, letterSpacing: 0.3),
      ),
    );
  }

  // ─── Rule progress banner ─────────────────────────────────────────────────

  Widget _buildRuleBanner() {
    final met = _hasMinBrands;
    final hasMin = _minRequiredBrands != null && _minRequiredBrands! > 0;
    final progress = !hasMin
        ? 1.0
        : (_priorities.length / _minRequiredBrands!).clamp(0.0, 1.0);
    final campaignBrands = _doctorBrands
        .where((b) => b.isCampaign)
        .toList()
      ..sort((a, b) =>
          (b.valuePotential ?? -1).compareTo(a.valuePotential ?? -1));
    final coreSlotDesc =
        _corePrioritySlots != null ? 'P$_corePrioritySlots' : 'core priority slots';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: met ? Colors.green.shade200 : Colors.orange.shade200,
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                met
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 18,
                color: met ? Colors.green.shade600 : Colors.orange.shade700,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasMin
                      ? 'Min. $_minRequiredBrands brands required'
                      : 'Mapped Brand Priorities',
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: met ? Colors.green.shade800 : Colors.orange.shade900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                hasMin
                    ? '${_priorities.length} / $_minRequiredBrands'
                    : '${_priorities.length}',
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: met ? Colors.green.shade700 : Colors.orange.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(
                met ? Colors.green.shade500 : Colors.orange.shade400,
              ),
            ),
          ),
          if (campaignBrands.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.campaign_rounded,
                    size: 17,
                    color: Colors.indigo.shade600,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Campaign brands:',
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.indigo.shade800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: campaignBrands.map((b) {
                          final added = _isBrandAdded(b.brandCluster);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: added
                                  ? Colors.green.shade50
                                  : Colors.indigo.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: added
                                    ? Colors.green.shade300
                                    : Colors.indigo.shade200,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (added) ...[
                                  Icon(
                                    Icons.check_rounded,
                                    size: 13,
                                    color: Colors.green.shade700,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    b.brandCluster,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: added
                                          ? Colors.green.shade800
                                          : Colors.indigo.shade900,
                                    ),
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
            ),
          ],
          if (_pathfinderBrands.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.bolt_rounded,
                    size: 17,
                    color: Colors.deepOrange.shade600,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pathfinder brands:',
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.deepOrange.shade800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _pathfinderBrands.map((b) {
                          final added = _isBrandAdded(b);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: added
                                  ? Colors.green.shade50
                                  : Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: added
                                    ? Colors.green.shade300
                                    : Colors.orange.shade200,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (added) ...[
                                  Icon(
                                    Icons.check_rounded,
                                    size: 13,
                                    color: Colors.green.shade700,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    b,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: added
                                          ? Colors.green.shade800
                                          : Colors.deepOrange.shade800,
                                    ),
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
            ),
          ],
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Order: Campaign > Mapped Brand Pathfinder > Other Exposure Brands; Non-PF CCD strictly after $coreSlotDesc.',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.grey.shade700,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<DropdownMenuItem<String>> _buildSlotDropdownItems(String? currentValue) {
    final items = <DropdownMenuItem<String>>[];
    final seen = <String>{};
    for (final slot in _timeSlots) {
      if (seen.add(slot.value)) {
        items.add(
          DropdownMenuItem<String>(
            value: slot.value,
            child: Text(
              slot.label,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF1E293B)),
            ),
          ),
        );
      }
    }
    if (currentValue != null &&
        currentValue.trim().isNotEmpty &&
        currentValue != _pickCustomTimeSentinel &&
        !seen.contains(currentValue)) {
      items.add(
        DropdownMenuItem<String>(
          value: currentValue,
          child: Text(
            '$currentValue (Custom)',
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _purple,
            ),
          ),
        ),
      );
    }
    items.add(
      DropdownMenuItem<String>(
        value: _pickCustomTimeSentinel,
        child: Row(
          children: [
            Icon(Icons.access_time_rounded, size: 16, color: _purple),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pick Custom Time...',
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _purple,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return items;
  }

  String _formatSlotShort(String raw) {
    final matched = _scheduleOptions?.findMatchingSlot(raw);
    return matched != null && matched.short.isNotEmpty ? matched.short : raw;
  }

  Widget _buildPreferredCallScheduleCard() {
    final orderedDays = _orderedSelectedDays;
    final daysText = orderedDays.join(', ');

    if (widget.isReadOnly &&
        daysText.isEmpty &&
        (_commonTimeSlot ?? '').isEmpty &&
        _dayWiseTimes.isEmpty) {
      return const SizedBox.shrink();
    }

    String summaryText;
    if (daysText.isEmpty && !_isDayWise && (_commonTimeSlot ?? '').isEmpty) {
      summaryText = widget.isReadOnly
          ? 'No preferred call schedule set'
          : 'Required — Select Day(s) & Time Slot';
    } else if (_isDayWise) {
      final entries = orderedDays.map((d) {
        final t = _dayWiseTimes[d]?.trim();
        return t != null && t.isNotEmpty ? '$d: ${_formatSlotShort(t)}' : d;
      }).join(' | ');
      summaryText = entries.isNotEmpty ? entries : 'Select Day(s) & Time Slot';
    } else {
      final timePart = (_commonTimeSlot ?? '').trim().isNotEmpty
          ? _commonTimeSlot!.trim()
          : 'Select Time Slot';
      summaryText = daysText.isNotEmpty ? '$daysText · $timePart' : timePart;
    }

    final validationMsg = !widget.isReadOnly ? _scheduleValidationMessage : null;
    final showWarningBorder = !widget.isReadOnly && validationMsg != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: showWarningBorder ? Colors.orange.shade300 : Colors.green.shade200,
          width: showWarningBorder ? 1.2 : 1.0,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: widget.isReadOnly
                ? null
                : () => setState(() => _isScheduleExpanded = !_isScheduleExpanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: showWarningBorder ? Colors.orange.shade700 : _purple,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isReadOnly
                              ? 'Preferred Call Schedule'
                              : 'Preferred Call Day(s) & Time Slot *',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: showWarningBorder
                                ? Colors.orange.shade900
                                : const Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          summaryText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: showWarningBorder
                                ? Colors.orange.shade800
                                : Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!widget.isReadOnly)
                    Icon(
                      _isScheduleExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: Colors.grey.shade600,
                    ),
                ],
              ),
            ),
          ),
          if (!widget.isReadOnly && _isScheduleExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(height: 1, color: Colors.grey.shade200),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      Widget buildDayChip(String day, {bool expanded = false}) {
                        final active = _selectedDays.contains(day);
                        final chip = GestureDetector(
                          onTap: () => _toggleDay(day),
                          child: Container(
                            alignment: Alignment.center,
                            padding: EdgeInsets.symmetric(
                              horizontal: expanded ? 4 : 13,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFFEDE7F6)
                                  : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: active ? _purple : Colors.grey.shade300,
                              ),
                            ),
                            child: Text(
                              day,
                              maxLines: 1,
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight:
                                    active ? FontWeight.w700 : FontWeight.w500,
                                color: active ? _purple : Colors.grey.shade800,
                              ),
                            ),
                          ),
                        );
                        return expanded ? Expanded(child: chip) : chip;
                      }

                      final days = _availableDays;
                      if (constraints.maxWidth >= 290 && days.length <= 7) {
                        return Row(
                          children: [
                            for (int i = 0; i < days.length; i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              buildDayChip(days[i], expanded: true),
                            ],
                          ],
                        );
                      }
                      return Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: days.map((d) => buildDayChip(d)).toList(),
                      );
                    },
                  ),
                  if (_allowDayWiseSlots) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Different time per day',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade800,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: _isDayWise,
                            activeTrackColor: _purple,
                            onChanged: _toggleDayWiseMode,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (!_isDayWise)
                    DropdownButtonFormField<String>(
                      key: ValueKey('common_slot_${_commonTimeSlot ?? ''}_$_dropdownResetTick'),
                      initialValue: (_commonTimeSlot != null &&
                              _commonTimeSlot!.trim().isNotEmpty)
                          ? _commonTimeSlot
                          : null,
                      isExpanded: true,
                      hint: Text(
                        'Select Time Slot',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      items: _buildSlotDropdownItems(_commonTimeSlot),
                      onChanged: (val) {
                        if (val == _pickCustomTimeSentinel) {
                          setState(() => _dropdownResetTick++);
                          _pickCustomAvailabilityTime();
                          return;
                        }
                        setState(() => _commonTimeSlot = val);
                      },
                      decoration: InputDecoration(
                        labelText: 'Preferred Time Slot *',
                        labelStyle: GoogleFonts.poppins(
                          fontSize: 12.5,
                          color: Colors.grey.shade700,
                        ),
                        prefixIcon: const Icon(Icons.access_time_rounded,
                            size: 18, color: _purple),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: _purple),
                        ),
                      ),
                    )
                  else if (orderedDays.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Text(
                        'Select at least 1 day above to set day-wise time slots.',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.orange.shade900,
                        ),
                      ),
                    )
                  else
                    Column(
                      children: orderedDays.map((day) {
                        final dayVal = _dayWiseTimes[day];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Container(
                                constraints: const BoxConstraints(minWidth: 52),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 11),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEDE7F6),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  day,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _purple,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('day_slot_${day}_${dayVal ?? ''}_$_dropdownResetTick'),
                                  initialValue: (dayVal != null &&
                                          dayVal.trim().isNotEmpty)
                                      ? dayVal
                                      : null,
                                  isExpanded: true,
                                  hint: Text(
                                    'Select Time Slot',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12.5,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                  items: _buildSlotDropdownItems(dayVal),
                                  onChanged: (val) {
                                    if (val == _pickCustomTimeSentinel) {
                                      setState(() => _dropdownResetTick++);
                                      _pickCustomAvailabilityTime(day: day);
                                      return;
                                    }
                                    setState(() {
                                      if (val == null || val.isEmpty) {
                                        _dayWiseTimes.remove(day);
                                      } else {
                                        _dayWiseTimes[day] = val;
                                      }
                                    });
                                  },
                                  decoration: InputDecoration(
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                          color: Colors.grey.shade300),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: BorderSide(
                                          color: Colors.grey.shade300),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide:
                                          const BorderSide(color: _purple),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  if (validationMsg != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.error_outline_rounded,
                            size: 16, color: Colors.red.shade700),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            validationMsg,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.red.shade700,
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
    );
  }

  // ─── Priority reorderable list ────────────────────────────────────────────

  Widget _buildPriorityList() {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
      buildDefaultDragHandles: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildRuleBanner(),
          _buildPreferredCallScheduleCard(),
        ],
      ),
      itemCount: _priorities.length + (widget.isReadOnly ? 0 : 1),
      onReorder: _onReorder,
      itemBuilder: (ctx, index) {
        // "Add Brands" inline tile always at the bottom
        if (!widget.isReadOnly && index == _priorities.length) {
          return _buildAddBrandTile(key: const ValueKey('__add_brand__'));
        }
        final item = _priorities[index];
        final isPathfinder = _isPathfinderBrand(item.brandCluster, item: item);
        final isCampaign = _isCampaignBrand(item.brandCluster, item: item);
        final isCcd = _isNonPathfinderCcdBrand(item.brandCluster, item: item);
        return _buildPriorityTile(
          key: ValueKey('p_${item.brandCluster}_$index'),
          item: item,
          index: index,
          isPathfinder: isPathfinder,
          isCampaign: isCampaign,
          isNonPathfinderCcd: isCcd,
        );
      },
    );
  }

  Widget _buildAddBrandTile({required Key key}) {
    return Padding(
      key: key,
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _showAddBrandSheet,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _purple.withOpacity(0.35),
                width: 1.4,
                // dashed effect via multiple borders not natively supported;
                // solid thin border with light purple is clean enough
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: _purple,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add, color: Colors.white, size: 16),
                ),
                const SizedBox(width: 10),
                Text(
                  _priorities.isEmpty
                      ? 'Add Brand  (start with P1)'
                      : 'Add Brand  (next: P${_priorities.length + 1})',
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _purple,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPriorityTile({
    required Key key,
    required DoctorPriorityItem item,
    required int index,
    required bool isPathfinder,
    required bool isCampaign,
    required bool isNonPathfinderCcd,
  }) {
    final ccdInCoreSlot = _corePrioritySlots != null &&
        isNonPathfinderCcd &&
        item.priorityRank <= _corePrioritySlots!;
    final ccdLabel = _corePrioritySlots != null
        ? 'CCD (Post-P$_corePrioritySlots)'
        : 'CCD (Post-Core)';
    final cardBorderColor = isCampaign
        ? Colors.indigo.shade300
        : isPathfinder
            ? Colors.orange.shade300
            : ccdInCoreSlot
                ? Colors.red.shade300
                : Colors.grey.shade200;
    final rankBgColor = isCampaign
        ? Colors.indigo.shade50
        : isPathfinder
            ? Colors.orange.shade50
            : const Color(0xFFEDE7F6);
    final rankFgColor = isCampaign
        ? Colors.indigo.shade800
        : isPathfinder
            ? Colors.deepOrange
            : _purple;

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: cardBorderColor,
          width: (isCampaign || isPathfinder || ccdInCoreSlot) ? 1.3 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ─── P-rank badge ─────────────────────────────────────────
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 54, minHeight: 68),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: rankBgColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(10),
                    bottomLeft: Radius.circular(10),
                  ),
                ),
                child: Text(
                  'P${item.priorityRank}',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: rankFgColor,
                  ),
                ),
              ),
            ),
            // ─── Brand info ───────────────────────────────────────────
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.brandCluster,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: const Color(0xFF1E293B),
                      ),
                    ),
                    if (isCampaign || isPathfinder || isNonPathfinderCcd) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        children: [
                          if (isCampaign)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.indigo.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.indigo.shade200),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.campaign_rounded,
                                      size: 13, color: Colors.indigo.shade700),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Campaign',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.indigo.shade800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (isPathfinder)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.orange.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.orange.shade200),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.bolt_rounded,
                                      size: 13, color: Colors.deepOrange),
                                  const SizedBox(width: 3),
                                  Text(
                                    'PF',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.deepOrange,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (isNonPathfinderCcd)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: ccdInCoreSlot
                                    ? Colors.red.shade50
                                    : Colors.teal.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: ccdInCoreSlot
                                      ? Colors.red.shade200
                                      : Colors.teal.shade200,
                                ),
                              ),
                              child: Text(
                                ccdLabel,
                                style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: ccdInCoreSlot
                                      ? Colors.red.shade700
                                      : Colors.teal.shade800,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (item.brandName != null &&
                        item.brandName!.isNotEmpty &&
                        item.brandName != item.brandCluster) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.brandName!,
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // ─── Actions ──────────────────────────────────────────────
            if (!widget.isReadOnly) ...[
              Center(
                child: IconButton(
                  icon: Icon(Icons.delete_outline_rounded,
                      size: 22, color: Colors.red.shade400),
                  tooltip: 'Remove',
                  onPressed: () => _removePriority(index),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 38, minHeight: 38),
                ),
              ),
              ReorderableDragStartListener(
                index: index,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  child: Icon(Icons.drag_handle_rounded,
                      color: Colors.grey.shade400, size: 22),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ─── Empty state ──────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(
                color: Color(0xFFEDE7F6),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.format_list_numbered_rounded,
                  size: 44, color: _purple),
            ),
            const SizedBox(height: 18),
            Text(
              'No Brands Prioritised Yet',
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black87),
            ),
            const SizedBox(height: 8),
            Text(
              _minRequiredBrands != null && _minRequiredBrands! > 0
                  ? 'Tap the button below to select brands.\nMin. $_minRequiredBrands brands required (P1 – P$_minRequiredBrands+).'
                  : 'Tap the button below to select brands for this doctor.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                  fontSize: 13, color: Colors.grey.shade600, height: 1.5),
            ),
            const SizedBox(height: 22),
            ElevatedButton.icon(
              onPressed: _showAddBrandSheet,
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Select Brands',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700, fontSize: 13.5)),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Bottom save bar ──────────────────────────────────────────────────────

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: _handleCancelPressed,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: (_isSaving || !_canSave) ? null : _savePriorities,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _canSave ? _purple : Colors.grey.shade400,
                    elevation: _canSave ? 1 : 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded,
                          size: 18, color: Colors.white),
                  label: Text(
                    _isSaving
                        ? 'Saving...'
                        : 'Save Priorities (${_priorities.length})',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Multi-Select Add Brand Bottom Sheet ──────────────────────────────────────

enum _LeaveDecision { save, discard, stay }

class _AddBrandSheet extends StatefulWidget {
  final List<BrandPriorityBrand> allBrands;
  final List<String> pathfinderBrands;
  final bool Function(String cluster) isBrandAdded;
  final int currentPriorityCount;
  final int? corePrioritySlots;
  final void Function(List<BrandPriorityBrand> selectedBrands) onConfirm;

  const _AddBrandSheet({
    required this.allBrands,
    required this.pathfinderBrands,
    required this.isBrandAdded,
    required this.currentPriorityCount,
    this.corePrioritySlots,
    required this.onConfirm,
  });

  @override
  State<_AddBrandSheet> createState() => _AddBrandSheetState();
}

class _AddBrandSheetState extends State<_AddBrandSheet> {
  static const Color _purple = Color(0xFF4A148C);

  late List<BrandPriorityBrand> _filtered;
  final TextEditingController _searchCtrl = TextEditingController();
  // Ordered list to preserve selection sequence → P-rank order
  final List<String> _selectedClusters = [];
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _filtered = _buildFilteredSorted('');
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int _groupOrderFor(BrandPriorityBrand b) {
    if (b.isCampaign) return 0; // Campaign first
    if (_isPathfinder(b)) return 1; // Doctor Mapped Pathfinder
    if (b.isNonPathfinderCcd) return 3; // CCD strictly after core slots
    return 2; // Exposure Brands
  }

  String _groupLabelFor(BrandPriorityBrand b) {
    if (b.isCampaign) return 'Campaign';
    if (_isPathfinder(b)) return 'Pathfinder';
    if (b.isNonPathfinderCcd) return 'CCD';
    return 'Exposure';
  }

  List<BrandPriorityBrand> _buildFilteredSorted(String query) {
    final q = query.toLowerCase().trim();
    final indexed = widget.allBrands.asMap().entries.where((entry) {
      final b = entry.value;
      if (_selectedCategory != 'All' &&
          _groupLabelFor(b) != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      final cluster = b.brandCluster.toLowerCase();
      final name = b.brandName.toLowerCase();
      final comp = (b.composition ?? '').toLowerCase();
      final camp = (b.campaignName ?? '').toLowerCase();
      return cluster.contains(q) ||
          name.contains(q) ||
          comp.contains(q) ||
          camp.contains(q);
    }).toList();

    int tierFor(BrandPriorityBrand b) {
      final g = _groupOrderFor(b);
      final addedOffset = widget.isBrandAdded(b.brandCluster) ? 10 : 0;
      return g + addedOffset;
    }

    indexed.sort((a, b) {
      final tierDiff = tierFor(a.value).compareTo(tierFor(b.value));
      if (tierDiff != 0) return tierDiff;
      if (a.value.isCampaign && b.value.isCampaign) {
        final valDiff = (b.value.valuePotential ?? -1)
            .compareTo(a.value.valuePotential ?? -1);
        if (valDiff != 0) return valDiff;
      }
      return a.key.compareTo(b.key);
    });

    return indexed.map((e) => e.value).toList();
  }

  void _filter(String query) {
    setState(() {
      _filtered = _buildFilteredSorted(query);
    });
  }

  bool _isPathfinder(BrandPriorityBrand b) {
    if (b.isPathfinder) return true;
    final lower = b.brandCluster.trim().toLowerCase();
    return widget.pathfinderBrands.any((pb) => pb.trim().toLowerCase() == lower);
  }

  void _toggleSelection(String cluster) {
    setState(() {
      if (_selectedClusters.contains(cluster)) {
        _selectedClusters.remove(cluster);
      } else {
        _selectedClusters.add(cluster);
      }
    });
  }

  /// P-rank that this cluster will get when confirmed
  int? _pendingRankFor(String cluster) {
    final idx = _selectedClusters.indexOf(cluster);
    if (idx < 0) return null;
    return widget.currentPriorityCount + idx + 1;
  }

  void _confirmSelection() {
    // Preserve the selection order when handing back to parent
    final selected = _selectedClusters
        .map((c) => widget.allBrands.firstWhere(
              (b) => b.brandCluster == c,
              orElse: () => BrandPriorityBrand(brandCluster: c, brandName: c),
            ))
        .toList();
    Navigator.pop(context);
    widget.onConfirm(selected);
  }

  @override
  Widget build(BuildContext context) {
    final alreadyAddedCount =
        widget.allBrands.where((b) => widget.isBrandAdded(b.brandCluster)).length;
    final availableCount = widget.allBrands.length - alreadyAddedCount;
    final nextRank = widget.currentPriorityCount + 1;

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Color(0xFFF0F2F5),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // ─── Handle ────────────────────────────────────────────────────
          const SizedBox(height: 10),
          Container(
            height: 4,
            width: 40,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 6),

          // ─── Header ────────────────────────────────────────────────────
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select Brand Clusters',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                      Text(
                        _selectedClusters.isNotEmpty
                            ? '${_selectedClusters.length} selected — will be assigned P$nextRank onwards'
                            : '$availableCount brands available · tap to assign P$nextRank, P${nextRank + 1}...',
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          color: _selectedClusters.isNotEmpty
                              ? _purple
                              : Colors.grey.shade600,
                          fontWeight: _selectedClusters.isNotEmpty
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 22),
                  onPressed: () => Navigator.pop(context),
                  color: Colors.grey.shade700,
                ),
              ],
            ),
          ),

          // ─── Search ────────────────────────────────────────────────────
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _searchCtrl,
                onChanged: _filter,
                style: GoogleFonts.poppins(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search brand name or composition...',
                  hintStyle: GoogleFonts.poppins(
                      fontSize: 12, color: Colors.grey.shade500),
                  prefixIcon:
                      const Icon(Icons.search, color: _purple, size: 20),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchCtrl.clear();
                            _filter('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: const Color(0xFFF0F2F5),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),

          // ─── Category Filter Chips ─────────────────────────────────────
          Container(
            color: Colors.white,
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  'All',
                  'Campaign',
                  'Pathfinder',
                  'Exposure',
                  'CCD',
                ].map((cat) {
                  final active = _selectedCategory == cat;
                  final label = cat == 'CCD'
                      ? (widget.corePrioritySlots != null
                          ? 'CCD (P${widget.corePrioritySlots! + 1}+)'
                          : 'CCD (Post-Core)')
                      : cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedCategory = cat;
                          _filtered = _buildFilteredSorted(_searchCtrl.text);
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: active ? _purple : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: active ? _purple : Colors.grey.shade300,
                          ),
                        ),
                        child: Text(
                          label,
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: active ? Colors.white : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          Divider(height: 1, color: Colors.grey.shade200),

          // ─── Brand list ────────────────────────────────────────────────
          Expanded(
            child: _filtered.isEmpty
                ? Center(
                    child: Text(
                      'No brands found',
                      style: GoogleFonts.poppins(color: Colors.grey.shade500),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    itemCount: _filtered.length,
                    itemBuilder: (ctx, index) {
                      final brand = _filtered[index];
                      final alreadyAdded =
                          widget.isBrandAdded(brand.brandCluster);
                      final isPathfinder = _isPathfinder(brand);
                      final isSelected =
                          _selectedClusters.contains(brand.brandCluster);
                      final pendingRank = _pendingRankFor(brand.brandCluster);

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: _buildBrandTile(
                          brand: brand,
                          alreadyAdded: alreadyAdded,
                          isPathfinder: isPathfinder,
                          isSelected: isSelected,
                          pendingRank: pendingRank,
                        ),
                      );
                    },
                  ),
          ),

          // ─── Confirm button ────────────────────────────────────────────
          if (_selectedClusters.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.07),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _purple,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _confirmSelection,
                    icon: const Icon(Icons.check_rounded,
                        color: Colors.white, size: 18),
                    label: Text(
                      'Add ${_selectedClusters.length} Brand${_selectedClusters.length > 1 ? "s" : ""} to Priority List',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBrandTile({
    required BrandPriorityBrand brand,
    required bool alreadyAdded,
    required bool isPathfinder,
    required bool isSelected,
    int? pendingRank,
  }) {
    final isCampaign = brand.isCampaign;
    final isCcd = brand.isNonPathfinderCcd;

    final tileColor = alreadyAdded
        ? Colors.grey.shade50
        : isSelected
            ? const Color(0xFFEDE7F6)
            : Colors.white;

    final borderColor = alreadyAdded
        ? Colors.grey.shade200
        : isSelected
            ? _purple.withOpacity(0.5)
            : isCampaign
                ? Colors.indigo.shade200
                : isPathfinder
                    ? Colors.orange.shade200
                    : Colors.grey.shade200;

    return Material(
      color: tileColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: alreadyAdded ? null : () => _toggleSelection(brand.brandCluster),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              // ─── P-rank badge OR checkbox ────────────────────────
              if (isSelected && pendingRank != null)
                // Show P-rank pill when selected
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 28),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _purple,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      'P$pendingRank',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                )
              else
                // Checkbox when not selected
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: alreadyAdded
                        ? Colors.grey.shade200
                        : Colors.white,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: alreadyAdded
                          ? Colors.grey.shade300
                          : Colors.grey.shade400,
                      width: 1.5,
                    ),
                  ),
                  child: alreadyAdded
                      ? Icon(Icons.check_rounded,
                          size: 13, color: Colors.grey.shade500)
                      : null,
                ),
              const SizedBox(width: 12),

              // ─── Brand info ──────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            brand.brandCluster,
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: alreadyAdded
                                  ? Colors.grey.shade500
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        if (alreadyAdded) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Added',
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        if (isCampaign)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.indigo.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.campaign_rounded,
                                    size: 13, color: Colors.indigo.shade700),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    brand.campaignName != null &&
                                            brand.campaignName!.isNotEmpty
                                        ? brand.campaignName!
                                        : 'Campaign',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.indigo.shade800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (isPathfinder)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.bolt_rounded,
                                    size: 13, color: Colors.deepOrange),
                                const SizedBox(width: 3),
                                Text(
                                  'Pathfinder (Doctor Mapped)',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.deepOrange,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (isCcd)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: Colors.teal.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.teal.shade200),
                            ),
                            child: Text(
                              widget.corePrioritySlots != null
                                  ? 'CCD (P${widget.corePrioritySlots! + 1}+ Only)'
                                  : 'CCD (Post-Core Only)',
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.teal.shade800,
                              ),
                            ),
                          ),
                        if (!isCampaign && !isPathfinder && !isCcd)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Exposure',
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (brand.composition != null &&
                        brand.composition!.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        brand.composition!,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
