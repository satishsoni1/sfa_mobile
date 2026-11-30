import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/api_service.dart';

class CreateRouteTourPlanScreen extends StatefulWidget {
  final DateTime date;
  final int? userId;
  final String userName;
  final dynamic existingData;
  final bool isCampaignTpEligible;

  const CreateRouteTourPlanScreen({
    required this.date,
    this.userId,
    required this.userName,
    this.existingData,
    this.isCampaignTpEligible = true,
    super.key,
  });

  @override
  State<CreateRouteTourPlanScreen> createState() =>
      _CreateRouteTourPlanScreenState();
}

class _CreateRouteTourPlanScreenState extends State<CreateRouteTourPlanScreen> {
  static const int _selfOwnerKey = -1;

  List<TourPlanReasonItem> _sameDoctorReasons = [];
  bool _isLoadingSameDoctorReasons = false;
  TourPlanReasonItem? _selectedSameDoctorReason;
  String? _sameDoctorReasonError;

  bool _isActivity = false;
  String? _selectedActivity;

  final TextEditingController _remarkController = TextEditingController();
  final TextEditingController _areaSearchCtrl = TextEditingController();
  String _areaSearchQuery = '';

  bool _includeSelfTerritory = true;
  final List<int> _selectedSubordinateIds = [];
  final Map<int, List<Map<String, dynamic>>> _areasByOwner = {};
  final Map<int, Set<String>> _selectedAreaIdsByOwner = {};
  final Set<int> _loadingOwnerIds = {};
  final Set<int> _collapsedOwnerKeys = {};
  final Set<String> _autoSelectedAreaKeys = {};
  final Set<String> _pendingAutoSyncDoctorRefs = {};
  bool _pendingAutoCleanup = false;

  final List<String> _pendingExistingAreas = [];
  final Map<int, Set<String>> _pendingAreaIdsByOwner = {};
  final Set<String> _hydratedAreaTokens = {};
  bool _checkedSelfFallbackForPending = false;

  // Subordinates
  List<dynamic> _subordinates = [];
  bool _isLoadingSubordinates = true;

  bool _isLoadingCampaignCheck = true;
  List<Map<String, dynamic>> _availableCampaigns = [];
  int? _selectedCampaignDropdownId;
  Set<int> _activeCampaignIds = {};
  Map<int, Set<int>> _campaignSelectedDoctorIds = {};
  Map<int, List<Map<String, dynamic>>> _campaignEligibleDoctors = {};
  Map<int, int?> _campaignMaxDoctors = {};
  Map<int, String> _campaignDoctorIdentification = {};
  Set<int> _loadingDoctorCampaignIds = {};

  bool _isDayLocked = false;
  bool _isDayUnlocked = false;
  bool _isEditable = true;
  String? _unlockReason;

  List<String> _activities = [
    'Cycle Meeting',
    'Training',
    'Admin Work',
    'Transit / Traveling',
    'Conference',
    'Head Office Meeting',
    'Meeting',
    'Closing',
  ];

  final Color _primaryColor = const Color(0xFF2E3192);

  @override
  void initState() {
    super.initState();

    // Load existing data if editing a plan
    if (widget.existingData is Map) {
      final existing = Map<String, dynamic>.from(widget.existingData as Map);
      _isActivity = existing['type'] == 'activity';
      _remarkController.text = existing['remark']?.toString() ?? '';

      if (_isActivity) {
        _selectedActivity = existing['activity_name']?.toString();
      } else {
        _absorbExistingSource(existing, isInitial: true);
      }
    }

    _loadSubordinates();
    _loadAreasForSelectedOwners();
    _loadCampaignAndLockStatus();
    _loadNfwActivities();
  }

  @override
  void dispose() {
    _remarkController.dispose();
    _areaSearchCtrl.dispose();
    super.dispose();
  }

  List<int> get _activeOwnerKeys {
    final keys = <int>[];
    if (_includeSelfTerritory) keys.add(_selfOwnerKey);
    keys.addAll(_selectedSubordinateIds);
    return keys;
  }

  List<String> get _allSelectedAreaIds {
    final seen = <String>{};
    final ordered = <String>[];
    for (final ownerKey in _activeOwnerKeys) {
      final ids = _selectedAreaIdsByOwner[ownerKey];
      if (ids == null) continue;
      for (final id in ids) {
        if (seen.add(id)) ordered.add(id);
      }
    }
    return ordered;
  }

  int _selectedCountForOwner(int ownerKey) {
    return _selectedAreaIdsByOwner[ownerKey]?.length ?? 0;
  }

  bool get _isLoadingAnyAreas => _loadingOwnerIds.isNotEmpty;

  String _ownerDisplayName(int ownerKey) {
    if (ownerKey == _selfOwnerKey) {
      return widget.userId == null ? 'My Territory (Self)' : widget.userName;
    }
    final sub = _findSubordinateById(ownerKey);
    return (sub?['name'] ?? sub?['full_name'] ?? 'Subordinate #$ownerKey')
        .toString();
  }

  dynamic _findSubordinateById(int subId) {
    for (final s in _subordinates) {
      if (s is Map && int.tryParse(s['id']?.toString() ?? '') == subId) {
        return s;
      }
    }
    return null;
  }

  void _absorbExistingSource(
    Map<String, dynamic> source, {
    required bool isInitial,
  }) {
    final List<int> parsedSubIds = [];

    if (source['worked_with_ids'] is List) {
      for (final rawId in (source['worked_with_ids'] as List)) {
        final id = int.tryParse(rawId?.toString() ?? '');
        if (id != null && id > 0 && !parsedSubIds.contains(id)) {
          parsedSubIds.add(id);
        }
      }
    }

    if (parsedSubIds.isEmpty && source['worked_with_users'] is List) {
      for (final u in (source['worked_with_users'] as List)) {
        if (u is Map) {
          final id = int.tryParse((u['id'] ?? u['user_id'])?.toString() ?? '');
          if (id != null && id > 0 && !parsedSubIds.contains(id)) {
            parsedSubIds.add(id);
          }
        }
      }
    }

    if (parsedSubIds.isEmpty && source['worked_with_id'] != null) {
      final id = int.tryParse(source['worked_with_id'].toString());
      if (id != null && id > 0) {
        parsedSubIds.add(id);
      }
    }

    for (final id in parsedSubIds) {
      if (!_selectedSubordinateIds.contains(id)) {
        _selectedSubordinateIds.add(id);
      }
    }

    bool sawSelfInBreakdown = false;
    if (source['subordinate_areas'] is List) {
      for (final entry in (source['subordinate_areas'] as List)) {
        if (entry is! Map) continue;
        final rawUserId = entry['user_id'];
        final int? parsedUserId =
            rawUserId != null ? int.tryParse(rawUserId.toString()) : null;
        final bool isSelfEntry = entry['is_self'] == true ||
            parsedUserId == null ||
            (widget.userId != null && parsedUserId == widget.userId);

        final int ownerKey =
            (isSelfEntry || parsedUserId == null) ? _selfOwnerKey : parsedUserId;
        if (isSelfEntry) {
          sawSelfInBreakdown = true;
          _includeSelfTerritory = true;
        } else if (!_selectedSubordinateIds.contains(ownerKey)) {
          _selectedSubordinateIds.add(ownerKey);
        }

        final rawAreaIds = entry['area_ids'] ?? entry['areas'];
        if (rawAreaIds is List) {
          final pendingSet = _pendingAreaIdsByOwner.putIfAbsent(ownerKey, () => {});
          for (final a in rawAreaIds) {
            if (a == null) continue;
            final s = a.toString().trim();
            if (s.isNotEmpty && !_hydratedAreaTokens.contains('$ownerKey:$s')) {
              pendingSet.add(s);
            }
          }
        }
      }
    }

    if (isInitial && _selectedSubordinateIds.isNotEmpty) {
      if (source['include_self'] is bool) {
        _includeSelfTerritory = source['include_self'] == true;
      } else if (source['subordinate_areas'] is List) {
        _includeSelfTerritory = sawSelfInBreakdown;
      } else {

        _includeSelfTerritory = false;
      }
    }

    if (source['areas'] != null) {
      final rawAreas = source['areas'];
      final List existingList = rawAreas is List ? rawAreas : [rawAreas];
      for (final existing in existingList) {
        if (existing == null) continue;
        final s = existing.toString().trim();
        if (s.isNotEmpty &&
            !_hydratedAreaTokens.contains('any:$s') &&
            !_pendingExistingAreas.contains(s)) {
          _pendingExistingAreas.add(s);
        }
      }
    }
  }

  Future<void> _loadNfwActivities() async {
    try {
      final items = await ApiService().getOnlyNfwActivities();
      if (items.isNotEmpty && mounted) {
        setState(() {
          _activities = items;
          if (_selectedActivity != null && !_activities.contains(_selectedActivity)) {
            _activities.add(_selectedActivity!);
          }
        });
      }
    } catch (e) {
      debugPrint("Error loading NFW activities: $e");
    }
  }

  Future<void> _loadSubordinates() async {
    try {
      final subs = await ApiService().getSubordinates(month: widget.date.month, year: widget.date.year);
      if (mounted) {
        setState(() {
          _subordinates = subs;
          _isLoadingSubordinates = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading subordinates: $e");
      if (mounted) {
        setState(() => _isLoadingSubordinates = false);
      }
    }
  }

  String _normalizeAreaName(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'\([^)]*\)'), '') // remove (HQ), (OS), etc.
        .replaceAll(RegExp(r'[\s\-_–—>]+'), '');
  }

  List<Map<String, dynamic>> _mapRawAreas(
    List<Map<String, dynamic>> rawAreas,
    Map<String, dynamic>? subPlanForDate,
    int ownerKey,
  ) {
    return rawAreas.map((a) {
      final String rawName = (a['name'] ?? '').toString();
      String displayName = rawName;
      if (a['territory_type'] != null &&
          a['territory_type'].toString().trim().isNotEmpty) {
        displayName = "$displayName (${a['territory_type']})";
      }

      bool plannedBySub = false;
      if (ownerKey != _selfOwnerKey &&
          subPlanForDate != null &&
          subPlanForDate['type'] == 'field') {
        final List<String> subAreas =
            List<String>.from(subPlanForDate['areas'] ?? []);
        if (subAreas
            .any((sa) => displayName.contains(sa) || sa.contains(displayName))) {
          plannedBySub = true;
        }
      }

      return {
        "id": a['id'].toString(),
        "name": displayName,
        "raw_name": rawName,
        "display_name": (a['display_name'] ?? rawName).toString(),
        "from_town_code": (a['from_town_code'] ?? '').toString().trim(),
        "to_town_code": (a['to_town_code'] ?? '').toString().trim(),
        "dr_count": a['dr_count'] ?? 0,
        "planned_by_sub": plannedBySub,
        "owner_key": ownerKey,
      };
    }).toList();
  }

  Map<String, dynamic> _matchAreaInList(
    List<Map<String, dynamic>> areas,
    String token,
  ) {
    final direct = areas.firstWhere(
      (area) => area['id'].toString() == token,
      orElse: () => {},
    );
    if (direct.isNotEmpty) return direct;

    final targetNorm = _normalizeAreaName(token);
    if (targetNorm.isEmpty) return {};

    return areas.firstWhere(
      (area) {
        final aNameNorm = _normalizeAreaName(area['name']?.toString() ?? '');
        final aRawNorm = _normalizeAreaName(area['raw_name']?.toString() ?? '');
        return aNameNorm == targetNorm ||
            aRawNorm == targetNorm ||
            aNameNorm.contains(targetNorm) ||
            targetNorm.contains(aNameNorm) ||
            aRawNorm.contains(targetNorm) ||
            targetNorm.contains(aRawNorm);
      },
      orElse: () => {},
    );
  }

  void _applyPendingHydrationForOwner(int ownerKey) {
    final ownerAreas = _areasByOwner[ownerKey];
    if (ownerAreas == null || ownerAreas.isEmpty) return;

    final selectedSet = _selectedAreaIdsByOwner.putIfAbsent(ownerKey, () => {});

    final ownerPending = _pendingAreaIdsByOwner[ownerKey];
    if (ownerPending != null && ownerPending.isNotEmpty) {
      final matchedTokens = <String>[];
      for (final token in ownerPending) {
        final matched = _matchAreaInList(ownerAreas, token);
        if (matched.isNotEmpty && matched['id'] != null) {
          selectedSet.add(matched['id'].toString());
          _hydratedAreaTokens.add('$ownerKey:$token');
          _hydratedAreaTokens.add('any:$token');
          matchedTokens.add(token);
        }
      }
      ownerPending.removeAll(matchedTokens);
    }

    if (_pendingExistingAreas.isNotEmpty) {
      final matchedGlobal = <String>[];
      for (final token in _pendingExistingAreas) {
        final matched = _matchAreaInList(ownerAreas, token);
        if (matched.isNotEmpty && matched['id'] != null) {
          selectedSet.add(matched['id'].toString());
          _hydratedAreaTokens.add('any:$token');
          matchedGlobal.add(token);
        }
      }
      _pendingExistingAreas.removeWhere(matchedGlobal.contains);
    }
  }

  Future<void> _loadAreasForSelectedOwners() async {
    final keysToFetch = _activeOwnerKeys
        .where((k) => !_areasByOwner.containsKey(k) && !_loadingOwnerIds.contains(k))
        .toList();

    if (keysToFetch.isEmpty) {
      if (mounted) {
        setState(() {
          for (final k in _activeOwnerKeys) {
            _applyPendingHydrationForOwner(k);
          }
        });
      }
      return;
    }

    setState(() {
      _loadingOwnerIds.addAll(keysToFetch);
    });

    await Future.wait(keysToFetch.map(_fetchAreasForOwner));

    if (mounted &&
        _pendingExistingAreas.isNotEmpty &&
        !_includeSelfTerritory &&
        !_checkedSelfFallbackForPending &&
        !_areasByOwner.containsKey(_selfOwnerKey)) {
      _checkedSelfFallbackForPending = true;
      await _fetchAreasForOwner(_selfOwnerKey, onlyEnableIfMatched: true);
    }
  }

  Future<void> _fetchAreasForOwner(
    int ownerKey, {
    bool onlyEnableIfMatched = false,
  }) async {
    final int? targetUserId = ownerKey == _selfOwnerKey ? widget.userId : ownerKey;
    try {
      final Future<List<Map<String, dynamic>>> areasFuture =
          ApiService().fetchUserAreas(userId: targetUserId);
      final Future<Map<String, dynamic>?> subPlanFuture =
          ownerKey != _selfOwnerKey
              ? ApiService().getMonthlyAreaPlans(widget.date, userId: targetUserId)
              : Future.value(null);

      final results = await Future.wait([areasFuture, subPlanFuture]);
      final rawAreas = results[0] as List<Map<String, dynamic>>;
      final subMonthData = results[1] as Map<String, dynamic>?;

      Map<String, dynamic>? subPlanForDate;
      if (subMonthData != null) {
        final String dKey = DateFormat('yyyy-MM-dd').format(widget.date);
        final plans = subMonthData['plans'];
        if (plans is Map && plans[dKey] is Map) {
          subPlanForDate = Map<String, dynamic>.from(plans[dKey] as Map);
        }
      }

      final mapped = _mapRawAreas(rawAreas, subPlanForDate, ownerKey);

      if (!mounted) return;
      setState(() {
        _areasByOwner[ownerKey] = mapped;
        _loadingOwnerIds.remove(ownerKey);

        final int beforeCount = _selectedCountForOwner(ownerKey);
        _applyPendingHydrationForOwner(ownerKey);
        final int afterCount = _selectedCountForOwner(ownerKey);

        if (onlyEnableIfMatched && ownerKey == _selfOwnerKey && afterCount > beforeCount) {
          _includeSelfTerritory = true;
        }
      });
      _flushPendingAutoRouteSyncIfReady();
    } catch (e) {
      debugPrint("Error loading areas for owner $ownerKey: $e");
      if (mounted) {
        setState(() {
          _loadingOwnerIds.remove(ownerKey);
        });
        _flushPendingAutoRouteSyncIfReady();
      }
    }
  }

  void _onTerritoriesUpdated({
    required bool includeSelf,
    required List<int> subordinateIds,
  }) {
    setState(() {
      if (!includeSelf && _includeSelfTerritory) {
        _selectedAreaIdsByOwner.remove(_selfOwnerKey);
        _autoSelectedAreaKeys.removeWhere((k) => k.startsWith('$_selfOwnerKey:'));
      }
      _includeSelfTerritory = includeSelf;

      final removedSubs = _selectedSubordinateIds
          .where((id) => !subordinateIds.contains(id))
          .toList();
      for (final id in removedSubs) {
        _selectedAreaIdsByOwner.remove(id);
        _autoSelectedAreaKeys.removeWhere((k) => k.startsWith('$id:'));
      }

      _selectedSubordinateIds
        ..clear()
        ..addAll(subordinateIds);

      if (!_includeSelfTerritory && _selectedSubordinateIds.isEmpty) {
        _includeSelfTerritory = true;
      }
    });

    _loadAreasForSelectedOwners();
  }

  void _removeTerritoryChip(int ownerKey) {
    if (ownerKey == _selfOwnerKey) {
      if (_selectedSubordinateIds.isEmpty) return; // Must keep at least 1 territory
      _onTerritoriesUpdated(
        includeSelf: false,
        subordinateIds: List<int>.from(_selectedSubordinateIds),
      );
      return;
    }

    final updatedSubs = List<int>.from(_selectedSubordinateIds)..remove(ownerKey);
    _onTerritoriesUpdated(
      includeSelf: updatedSubs.isEmpty ? true : _includeSelfTerritory,
      subordinateIds: updatedSubs,
    );
  }

  void _showSubordinatePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _SubordinateSearchSheet(
        subordinates: _subordinates,
        initialIncludeSelf: _includeSelfTerritory,
        initialSelectedSubIds: Set<int>.from(_selectedSubordinateIds),
        selfLabel: widget.userId == null ? "Self" : widget.userName,
        selfSubtitle: widget.userId == null ? "My Own Territory" : "Primary Territory",
        primaryColor: _primaryColor,
        onConfirm: (includeSelf, selectedSubIds) {
          _onTerritoriesUpdated(
            includeSelf: includeSelf,
            subordinateIds: selectedSubIds,
          );
        },
      ),
    );
  }

  Future<void> _loadCampaignAndLockStatus() async {
    setState(() => _isLoadingCampaignCheck = true);
    final dateStr = DateFormat('yyyy-MM-dd').format(widget.date);
    final int? planOwnerId = widget.userId;

    try {
      final lockData = await ApiService().getDayLockStatus(dateStr, employeeId: planOwnerId);
      if (lockData.isNotEmpty) {
        _isDayUnlocked = lockData['is_day_unlocked'] == true;
        bool isMonthLocked = lockData['is_month_locked'] == true;
        _isEditable = lockData['is_editable'] ?? (!isMonthLocked || _isDayUnlocked);
        _isDayLocked = isMonthLocked && !_isDayUnlocked;
        if (lockData['active_unlock'] != null && lockData['active_unlock'] is Map) {
          _unlockReason = lockData['active_unlock']['reason'];
        }
      }

      if (widget.isCampaignTpEligible) {
        final campaigns = await ApiService().getAvailableCampaigns(
          date: dateStr,
          employeeId: planOwnerId,
        );
        _availableCampaigns = campaigns;
      } else {
        _availableCampaigns = [];
      }

      Map<String, dynamic>? dayDetails;
      if (widget.existingData != null) {
        dayDetails = await ApiService().getTourDayDetails(dateStr, employeeId: planOwnerId);
        if (dayDetails != null) {
          _absorbExistingSource(dayDetails, isInitial: false);
          for (final k in _activeOwnerKeys) {
            _applyPendingHydrationForOwner(k);
          }
          if (mounted) setState(() {});
          _loadAreasForSelectedOwners();
        }
      }

      bool hasExistingCampaign = widget.isCampaignTpEligible && widget.existingData != null &&
          (widget.existingData['has_campaign'] == true ||
              widget.existingData['has_campaign'] == 1 ||
              (widget.existingData['campaigns'] is List && (widget.existingData['campaigns'] as List).isNotEmpty));

      if (hasExistingCampaign || (widget.isCampaignTpEligible && dayDetails != null && dayDetails['campaigns'] != null)) {
        dynamic rawCampaigns = dayDetails?['campaigns'] ?? widget.existingData?['campaigns'];

        if (rawCampaigns is List && rawCampaigns.isNotEmpty) {
          for (final c in rawCampaigns) {
            if (c is Map) {
              int? campId = int.tryParse(c['campaign_id']?.toString() ?? c['id']?.toString() ?? '');
              if (campId != null) {
                _activeCampaignIds.add(campId);
                _selectedCampaignDropdownId = campId;

                final String cName = c['campaign_name']?.toString() ?? 'Campaign #$campId';
                final existingCampIndex = _availableCampaigns.indexWhere((ac) => ac['id'] == campId);
                if (existingCampIndex == -1) {
                  _availableCampaigns.add({
                    'id': campId,
                    'campaign_name': cName,
                  });
                } else if (_availableCampaigns[existingCampIndex]['campaign_name'] == null) {
                  _availableCampaigns[existingCampIndex]['campaign_name'] = cName;
                }

                if (c['doctors'] is List) {
                  final docsList = (c['doctors'] as List);
                  _campaignSelectedDoctorIds[campId] = docsList
                      .map<int>((d) {
                        if (d is Map) {
                          return int.tryParse(d['doctor_id']?.toString() ?? d['id']?.toString() ?? '') ?? 0;
                        }
                        return int.tryParse(d.toString()) ?? 0;
                      })
                      .where((id) => id > 0)
                      .toSet();

                  final existingDocs = _campaignEligibleDoctors[campId] ?? [];
                  for (final d in docsList) {
                    if (d is Map) {
                      int docId = int.tryParse(d['doctor_id']?.toString() ?? d['id']?.toString() ?? '') ?? 0;
                      if (docId > 0 && !existingDocs.any((ed) => ed['doctor_id'] == docId)) {
                        existingDocs.add({
                          'doctor_id': docId,
                          'doctor_name': d['doctor_name'] ?? 'Doctor #$docId',
                          if (d['route_name'] != null) 'route_name': d['route_name'],
                        });
                      }
                    }
                  }
                  _campaignEligibleDoctors[campId] = existingDocs;
                }
              }
            }
          }
        } else if (dayDetails != null && dayDetails['campaign'] != null) {
          int campId = dayDetails['campaign']['id'];
          _activeCampaignIds.add(campId);
          _selectedCampaignDropdownId = campId;
          if (dayDetails['doctors'] is List) {
            _campaignSelectedDoctorIds[campId] = (dayDetails['doctors'] as List)
                .map<int>((d) => int.tryParse(d['doctor_id'].toString()) ?? 0)
                .where((id) => id > 0)
                .toSet();
          }
        }

        final dynamic existingSameDocReason = dayDetails?['same_doctor_reason'] ??
            (widget.existingData is Map ? widget.existingData['same_doctor_reason'] : null);
        if (existingSameDocReason != null) {
          final savedReason = existingSameDocReason.toString();
          if (savedReason.isNotEmpty && _remarkController.text.trim().isEmpty) {
            _remarkController.text = savedReason;
          }
        }

        if (_hasSameDoctorInMultipleCampaigns) {
          _fetchSameDoctorReasons();
        }
      }

      if (widget.isCampaignTpEligible) {
        for (final camp in _availableCampaigns) {
          final int cId = camp['id'];
          _fetchDoctorsForCampaign(cId, targetEmpId: planOwnerId, force: true);
        }
      }
    } catch (e) {
      debugPrint("Error loading campaign & lock status: $e");
    } finally {
      if (mounted) setState(() => _isLoadingCampaignCheck = false);
    }
  }

  Map<int, ({String doctorName, List<String> campaignNames})> get _duplicateDoctorsInCampaigns {
    final Map<int, List<String>> doctorToCampaigns = {};
    final Map<int, String> doctorNames = {};

    for (final campId in _activeCampaignIds) {
      final selectedIds = _campaignSelectedDoctorIds[campId];
      if (selectedIds == null || selectedIds.isEmpty) continue;

      final camp = _availableCampaigns.firstWhere(
        (c) => c['id'] == campId,
        orElse: () => <String, dynamic>{},
      );
      final String campName = camp['campaign_name']?.toString() ?? 'Campaign #$campId';
      final docs = _campaignEligibleDoctors[campId] ?? [];

      for (final docId in selectedIds) {
        doctorToCampaigns.putIfAbsent(docId, () => []).add(campName);
        if (!doctorNames.containsKey(docId)) {
          final match = docs.firstWhere(
            (d) => int.tryParse(d['doctor_id']?.toString() ?? d['id']?.toString() ?? '') == docId,
            orElse: () => <String, dynamic>{},
          );
          doctorNames[docId] = match['doctor_name']?.toString() ?? 'Doctor #$docId';
        }
      }
    }

    final Map<int, ({String doctorName, List<String> campaignNames})> duplicates = {};
    doctorToCampaigns.forEach((docId, campNames) {
      if (campNames.length > 1) {
        duplicates[docId] = (
          doctorName: doctorNames[docId] ?? 'Doctor #$docId',
          campaignNames: campNames,
        );
      }
    });

    return duplicates;
  }

  bool get _hasSameDoctorInMultipleCampaigns =>
      _duplicateDoctorsInCampaigns.isNotEmpty;

  Future<void> _fetchSameDoctorReasons({bool forceRefresh = false}) async {
    if ((!forceRefresh && _sameDoctorReasons.isNotEmpty) || _isLoadingSameDoctorReasons) return;
    setState(() => _isLoadingSameDoctorReasons = true);
    try {
      final items = await ApiService().fetchTourPlanReasonItems(
        type: 'same_doctor_multiple_visits',
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _sameDoctorReasons = items;
          _isLoadingSameDoctorReasons = false;
          if (items.isNotEmpty &&
              _selectedSameDoctorReason == null &&
              _remarkController.text.trim().isNotEmpty) {
            final match = items.firstWhere(
              (r) => r.reasonText.trim().toLowerCase() == _remarkController.text.trim().toLowerCase(),
              orElse: () => items.firstWhere((r) => r.isOther, orElse: () => items.first),
            );
            _selectedSameDoctorReason = match;
          }
        });
      }
    } catch (e) {
      debugPrint("Error fetching same doctor reasons: $e");
      if (mounted) setState(() => _isLoadingSameDoctorReasons = false);
    }
  }

  Future<void> _fetchDoctorsForCampaign(int campaignId, {int? targetEmpId, bool force = false}) async {
    if (!force &&
        _campaignEligibleDoctors.containsKey(campaignId) &&
        _campaignEligibleDoctors[campaignId]!.isNotEmpty) {
      return;
    }

    setState(() => _loadingDoctorCampaignIds.add(campaignId));
    try {
      final docData = await ApiService().getCampaignEligibleDoctors(
        campaignId: campaignId,
        employeeId: targetEmpId ?? widget.userId,
      );
      if (mounted) {
        setState(() {
          final rawList = docData['doctors'];
          if (rawList is List) {
            final fullList = List<Map<String, dynamic>>.from(rawList);
            final existing = _campaignEligibleDoctors[campaignId] ?? [];
            for (final ex in existing) {
              if (!fullList.any((d) => d['doctor_id'] == ex['doctor_id'])) {
                fullList.add(ex);
              }
            }
            _campaignEligibleDoctors[campaignId] = fullList;
          } else if (!_campaignEligibleDoctors.containsKey(campaignId)) {
            _campaignEligibleDoctors[campaignId] = [];
          }
          _campaignDoctorIdentification[campaignId] =
              docData['doctor_identification']?.toString() ?? 'BOTH';

          final camp = _availableCampaigns.firstWhere((c) => c['id'] == campaignId, orElse: () => {});
          final dynamic apiLimit = docData['max_doctors_per_day'] ?? camp['max_doctors_per_day'];
          if (apiLimit != null && int.tryParse(apiLimit.toString()) != null && int.parse(apiLimit.toString()) > 0) {
            _campaignMaxDoctors[campaignId] = int.parse(apiLimit.toString());
          } else {
            _campaignMaxDoctors[campaignId] = null; // Unlimited doctor selection
          }
        });
      }
    } catch (e) {
      debugPrint("Error fetching campaign doctors: $e");
    } finally {
      if (mounted) setState(() => _loadingDoctorCampaignIds.remove(campaignId));
    }
  }

  String _normRouteToken(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Strictly matches a campaign doctor's `route_name` against active areas'
  /// `from_town_code`, `to_town_code`, and route `name` with zero unrelated fallbacks.
  List<({int ownerKey, String areaId, String areaName})> _findMatchingAreasForRouteName(
    String? rawRouteName,
  ) {
    if (rawRouteName == null) return const [];
    final target = _normRouteToken(rawRouteName);
    if (target.isEmpty) return const [];

    final List<({int ownerKey, String areaId, String areaName})> tier1 = [];
    final List<({int ownerKey, String areaId, String areaName})> tier2 = [];
    final List<({int ownerKey, String areaId, String areaName})> tier3 = [];

    for (final ownerKey in _activeOwnerKeys) {
      final ownerAreas = _areasByOwner[ownerKey];
      if (ownerAreas == null || ownerAreas.isEmpty) continue;

      for (final area in ownerAreas) {
        final String areaId = (area['id'] ?? '').toString();
        if (areaId.isEmpty) continue;

        final String areaName = (area['name'] ?? '').toString();
        final String rawName = _normRouteToken((area['raw_name'] ?? '').toString());
        final String displayName = _normRouteToken((area['display_name'] ?? '').toString());
        final String fromCode = _normRouteToken((area['from_town_code'] ?? '').toString());
        final String toCode = _normRouteToken((area['to_town_code'] ?? '').toString());

        // Tier 1: Exact route name match OR local route (from==target and to==target or empty)
        final bool isTier1 = rawName == target ||
            displayName == target ||
            (fromCode == target && (toCode == target || toCode.isEmpty));
        if (isTier1) {
          tier1.add((ownerKey: ownerKey, areaId: areaId, areaName: areaName));
          continue;
        }

        // Tier 2: Destination to_town_code matches route_name
        if (toCode.isNotEmpty && toCode == target) {
          tier2.add((ownerKey: ownerKey, areaId: areaId, areaName: areaName));
          continue;
        }

        // Tier 3: Origin from_town_code matches route_name
        if (fromCode.isNotEmpty && fromCode == target) {
          tier3.add((ownerKey: ownerKey, areaId: areaId, areaName: areaName));
        }
      }
    }

    if (tier1.isNotEmpty) return tier1;
    if (tier2.isNotEmpty) return tier2;
    return tier3;
  }

  Map<String, dynamic>? _findCampaignDoctor(int campaignId, int docId) {
    final doctors = _campaignEligibleDoctors[campaignId];
    if (doctors == null) return null;
    for (final d in doctors) {
      final id = int.tryParse(d['doctor_id']?.toString() ?? d['id']?.toString() ?? '');
      if (id == docId) return d;
    }
    return null;
  }

  List<String> _applyAutoSelectRoutesForDoctors(
    int campaignId,
    Set<int> docIds,
  ) {
    if (!mounted || docIds.isEmpty) return const [];
    final List<String> newlyAddedNames = [];

    setState(() {
      for (final docId in docIds) {
        final doc = _findCampaignDoctor(campaignId, docId);
        if (doc == null) continue;
        final matches = _findMatchingAreasForRouteName(doc['route_name']?.toString());
        for (final m in matches) {
          final targetSet = _selectedAreaIdsByOwner.putIfAbsent(m.ownerKey, () => {});
          if (!targetSet.contains(m.areaId)) {
            targetSet.add(m.areaId);
            _autoSelectedAreaKeys.add('${m.ownerKey}:${m.areaId}');
            if (!newlyAddedNames.contains(m.areaName)) {
              newlyAddedNames.add(m.areaName);
            }
          }
        }
      }
    });

    return newlyAddedNames;
  }

  void _cleanupAutoSelectedRoutesAfterRemoval() {
    if (_autoSelectedAreaKeys.isEmpty) return;

    final Set<String> stillNeededKeys = {};
    for (final campId in _activeCampaignIds) {
      final selectedDocIds = _campaignSelectedDoctorIds[campId] ?? const <int>{};
      for (final docId in selectedDocIds) {
        final doc = _findCampaignDoctor(campId, docId);
        if (doc == null) continue;
        final matches = _findMatchingAreasForRouteName(doc['route_name']?.toString());
        for (final m in matches) {
          stillNeededKeys.add('${m.ownerKey}:${m.areaId}');
        }
      }
    }

    final toRemove = _autoSelectedAreaKeys
        .where((k) => !stillNeededKeys.contains(k))
        .toList();
    if (toRemove.isEmpty) return;

    setState(() {
      for (final compositeKey in toRemove) {
        final sep = compositeKey.indexOf(':');
        if (sep > 0) {
          final ownerKey = int.tryParse(compositeKey.substring(0, sep));
          final areaId = compositeKey.substring(sep + 1);
          if (ownerKey != null) {
            _selectedAreaIdsByOwner[ownerKey]?.remove(areaId);
          }
        }
        _autoSelectedAreaKeys.remove(compositeKey);
      }
    });
  }

  void _flushPendingAutoRouteSyncIfReady() {
    if (!mounted || _loadingOwnerIds.isNotEmpty) {
      return;
    }

    final List<String> allAdded = [];
    if (_pendingAutoSyncDoctorRefs.isNotEmpty) {
      final pending = List<String>.from(_pendingAutoSyncDoctorRefs);
      _pendingAutoSyncDoctorRefs.clear();

      final Map<int, Set<int>> byCampaign = {};
      for (final ref in pending) {
        final sep = ref.indexOf(':');
        if (sep <= 0) continue;
        final campId = int.tryParse(ref.substring(0, sep));
        final docId = int.tryParse(ref.substring(sep + 1));
        if (campId != null &&
            docId != null &&
            (_campaignSelectedDoctorIds[campId]?.contains(docId) ?? false)) {
          byCampaign.putIfAbsent(campId, () => {}).add(docId);
        }
      }

      for (final entry in byCampaign.entries) {
        final added = _applyAutoSelectRoutesForDoctors(entry.key, entry.value);
        for (final name in added) {
          if (!allAdded.contains(name)) allAdded.add(name);
        }
      }
    }

    if (_pendingAutoCleanup) {
      _pendingAutoCleanup = false;
      _cleanupAutoSelectedRoutesAfterRemoval();
    }

    if (allAdded.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Auto-selected route: ${allAdded.join(', ')}'),
            backgroundColor: _primaryColor,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  void _onCampaignDoctorsSelectionChanged(
    int campaignId,
    Set<int> newSelections,
    List<String> sessionAutoAddedNames,
  ) {
    final prevSelections = _campaignSelectedDoctorIds[campaignId] ?? <int>{};
    final addedIds = newSelections.difference(prevSelections);
    final removedIds = prevSelections.difference(newSelections);

    setState(() {
      _campaignSelectedDoctorIds[campaignId] = Set<int>.from(newSelections);
      for (final docId in removedIds) {
        _pendingAutoSyncDoctorRefs.remove('$campaignId:$docId');
      }
    });

    if (addedIds.isNotEmpty) {
      if (_loadingOwnerIds.isNotEmpty) {
        for (final docId in addedIds) {
          _pendingAutoSyncDoctorRefs.add('$campaignId:$docId');
        }
      } else {
        final addedNames = _applyAutoSelectRoutesForDoctors(campaignId, addedIds);
        for (final name in addedNames) {
          if (!sessionAutoAddedNames.contains(name)) {
            sessionAutoAddedNames.add(name);
          }
        }
      }
    }

    if (removedIds.isNotEmpty) {
      if (_loadingOwnerIds.isNotEmpty) {
        _pendingAutoCleanup = true;
      } else {
        _cleanupAutoSelectedRoutesAfterRemoval();
      }
    }

    _syncSameDoctorReasonState();
  }

  void _syncSameDoctorReasonState() {
    if (_hasSameDoctorInMultipleCampaigns) {
      _fetchSameDoctorReasons();
    } else {
      if (_sameDoctorReasonError != null || _selectedSameDoctorReason != null) {
        setState(() {
          _sameDoctorReasonError = null;
          _selectedSameDoctorReason = null;
        });
      }
    }
  }

  Future<void> _showDoctorPicker(int campaignId) async {
    final camp = _availableCampaigns.firstWhere((c) => c['id'] == campaignId, orElse: () => {});
    final doctors = _campaignEligibleDoctors[campaignId] ?? [];
    final selectedIds = _campaignSelectedDoctorIds[campaignId] ?? {};
    final maxLimit = _campaignMaxDoctors[campaignId];
    final docIdent = _campaignDoctorIdentification[campaignId] ?? 'BOTH';

    if (doctors.isEmpty && !_loadingDoctorCampaignIds.contains(campaignId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No eligible doctors found for this campaign."), backgroundColor: Colors.orange),
      );
      return;
    }

    final List<String> sessionAutoAddedNames = [];
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _CampaignDoctorSearchSheet(
        campaignName: camp['campaign_name'] ?? 'Campaign Doctors',
        doctors: doctors,
        selectedDoctorIds: selectedIds,
        maxDoctors: maxLimit,
        doctorIdentification: docIdent,
        primaryColor: _primaryColor,
        onSelectionChanged: (newSelections) {
          _onCampaignDoctorsSelectionChanged(
            campaignId,
            newSelections,
            sessionAutoAddedNames,
          );
        },
      ),
    );

    if (sessionAutoAddedNames.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Auto-selected route: ${sessionAutoAddedNames.join(', ')}'),
            backgroundColor: _primaryColor,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  Future<void> _onSelectCampaignAndOpenDoctors(int campaignId) async {
    // If doctors are currently being fetched in background, wait
    if (_loadingDoctorCampaignIds.contains(campaignId)) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(width: 16),
                  Text("Loading doctors..."),
                ],
              ),
            ),
          ),
        ),
      );
      while (_loadingDoctorCampaignIds.contains(campaignId)) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      if (mounted) Navigator.pop(context);
    } else if (!_campaignEligibleDoctors.containsKey(campaignId) ||
        _campaignEligibleDoctors[campaignId]!.isEmpty) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(width: 16),
                  Text("Loading doctors..."),
                ],
              ),
            ),
          ),
        ),
      );
      await _fetchDoctorsForCampaign(campaignId);
      if (mounted) Navigator.pop(context);
    }

    if (mounted) {
      _showDoctorPicker(campaignId);
    }
  }

  /*
  void _showAddAreaDialog() {
    final TextEditingController newAreaController = TextEditingController();
    String? selectedTerritoryType;
    final List<String> territoryTypes = ['HQ', 'EX HQ', 'OS', 'EX OS'];

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text("Create New Area"),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: newAreaController,
                    decoration: const InputDecoration(labelText: "Area Name", border: OutlineInputBorder()),
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Territory Type", border: OutlineInputBorder()),
                    value: selectedTerritoryType,
                    hint: const Text("Select Type"),
                    items: territoryTypes.map((type) => DropdownMenuItem(value: type, child: Text(type))).toList(),
                    onChanged: (val) => setStateDialog(() => selectedTerritoryType = val),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: _primaryColor),
                  onPressed: () async {
                    if (newAreaController.text.trim().isEmpty || selectedTerritoryType == null) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please fill all fields.", style: TextStyle(color: Colors.white)), backgroundColor: Colors.orange));
                      return;
                    }

                    Navigator.pop(ctx);
                    setState(() => _isLoadingAreas = true);

                    final newArea = await ApiService().createArea(newAreaController.text.trim(), selectedTerritoryType!);

                    if (newArea != null) {
                      _loadAreasForUser(); 
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Area Added!"), backgroundColor: Colors.green));
                    } else {
                      setState(() => _isLoadingAreas = false);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Failed to add area"), backgroundColor: Colors.red));
                    }
                  },
                  child: const Text("Add", style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }
  */

  void _savePlan() async {
    if (!_isEditable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("This tour date is locked and cannot be modified without an active authorized unlock."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final List<String> selectedAreaIds = _allSelectedAreaIds;

    if (!_isActivity && selectedAreaIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please select at least one area.")));
      return;
    }

    if (_isActivity && _selectedActivity == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please select an activity.")));
      return;
    }

    // --- CAMPAIGN VALIDATION (OPTIONAL FOR FIELD WORK) ---
    final bool hasCampaign = widget.isCampaignTpEligible && !_isActivity && _activeCampaignIds.isNotEmpty;

    if (hasCampaign) {
      for (int campId in _activeCampaignIds) {
        final docIds = _campaignSelectedDoctorIds[campId] ?? {};
        final camp = _availableCampaigns.firstWhere((c) => c['id'] == campId, orElse: () => {});
        final campName = camp['campaign_name'] ?? 'Campaign';

        if (docIds.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Please select at least one doctor for $campName."),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        final maxLimit = _campaignMaxDoctors[campId];
        if (maxLimit != null && docIds.length > maxLimit) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Selection for $campName exceeds maximum allowed limit of $maxLimit calls."),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
      }
    }

    // --- SAME DOCTOR MULTIPLE CAMPAIGNS VALIDATION ---
    if (_hasSameDoctorInMultipleCampaigns) {
      if (_selectedSameDoctorReason == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Please select a reason for visiting the same doctor in multiple campaigns today."),
            backgroundColor: Colors.red,
          ),
        );
        setState(() {
          _sameDoctorReasonError = "Reason is compulsory when a doctor is in multiple campaigns.";
        });
        return;
      }

      if (_selectedSameDoctorReason!.isOther) {
        final customText = _remarkController.text.trim();
        if (customText.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Please enter the remark / reason for the multiple visits."),
              backgroundColor: Colors.red,
            ),
          );
          setState(() {
            _sameDoctorReasonError = "Remark is compulsory for 'Other'.";
          });
          return;
        }
      }
    }

    final String finalRemark;
    if (_hasSameDoctorInMultipleCampaigns && _selectedSameDoctorReason != null) {
      finalRemark = _selectedSameDoctorReason!.isOther
          ? _remarkController.text.trim()
          : _selectedSameDoctorReason!.reasonText;
    } else {
      finalRemark = _remarkController.text.trim();
    }

    final payload = <String, dynamic>{
      "plan_date": DateFormat('yyyy-MM-dd').format(widget.date),
      "type": _isActivity ? "activity" : "field",
      "has_campaign": hasCampaign,
      "remark": finalRemark,
      "worked_with_id": _selectedSubordinateIds.length == 1
          ? _selectedSubordinateIds.first.toString()
          : null,
      "worked_with_ids": _isActivity ? <int>[] : List<int>.from(_selectedSubordinateIds),
      "include_self": _isActivity ? false : _includeSelfTerritory,
    };

    if (!_isActivity) {
      payload["areas"] =
          selectedAreaIds.map((id) => int.tryParse(id) ?? id).toList();

      final List<Map<String, dynamic>> subordinateAreasPayload = [];
      for (final ownerKey in _activeOwnerKeys) {
        final ownerAreas = _selectedAreaIdsByOwner[ownerKey];
        if (ownerAreas == null || ownerAreas.isEmpty) continue;
        subordinateAreasPayload.add({
          "user_id": ownerKey == _selfOwnerKey ? widget.userId : ownerKey,
          "is_self": ownerKey == _selfOwnerKey,
          "area_ids": ownerAreas.map((id) => int.tryParse(id) ?? id).toList(),
        });
      }
      payload["subordinate_areas"] = subordinateAreasPayload;
    }

    if (_isActivity) {
      payload["activity_name"] = _selectedActivity;
    }

    if (hasCampaign && _activeCampaignIds.isNotEmpty) {
      final campaignList = <Map<String, dynamic>>[];

      for (int campId in _activeCampaignIds) {
        final ids = _campaignSelectedDoctorIds[campId] ?? {};
        final Map<String, dynamic> campEntry = {
          "campaign_id": campId,
          "doctor_ids": ids.toList(),
        };
        if (_hasSameDoctorInMultipleCampaigns && _selectedSameDoctorReason != null) {
          campEntry["same_doctor_reason"] = finalRemark;
          campEntry["same_doctor_reason_id"] = _selectedSameDoctorReason!.id;
        }
        campaignList.add(campEntry);
      }

      payload["campaigns"] = campaignList;

      if (_hasSameDoctorInMultipleCampaigns && _selectedSameDoctorReason != null) {
        payload["same_doctor_reason"] = finalRemark;
        payload["same_doctor_reason_id"] = _selectedSameDoctorReason!.id;
        payload["reason_id"] = _selectedSameDoctorReason!.id;
        payload["has_multiple_visits"] = true;

        final duplicateDocIds = _duplicateDoctorsInCampaigns.keys.toList();
        payload["multiple_visit_doctor_ids"] = duplicateDocIds;
        final Map<String, dynamic> docReasonsMap = {};
        for (final docId in duplicateDocIds) {
          docReasonsMap[docId.toString()] = {
            "reason_id": _selectedSameDoctorReason!.id,
            "reason": finalRemark,
            "is_other": _selectedSameDoctorReason!.isOther,
          };
        }
        payload["doctor_reasons"] = docReasonsMap;
      }

      if (_selectedActivity == null || _selectedActivity!.isEmpty) {
        final names = _activeCampaignIds.map((cid) {
          final c = _availableCampaigns.firstWhere((item) => item['id'] == cid, orElse: () => {});
          return c['campaign_name'] ?? 'Campaign';
        }).join(', ');
        payload["activity_name"] = names.isNotEmpty ? names : "Campaign Field Work";
      }
    } else {
      payload["campaigns"] = [];
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    final res = await ApiService().saveAreaTourPlanWithResult(payload);

    if (mounted) Navigator.pop(context);

    if (res['success'] == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? "Plan Saved Successfully!"),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? "Failed to save plan."),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _primaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Plan for ${DateFormat('dd MMM yyyy').format(widget.date)}", style: GoogleFonts.poppins(fontSize: 16, color: Colors.white)),
            Text(widget.userName, style: GoogleFonts.poppins(fontSize: 12, color: Colors.white70)),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_isDayUnlocked) _buildUnlockBanner(),
          if (_isDayLocked) _buildLockBanner(),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _buildTab("Field Work (Area)", !_isActivity),
                const SizedBox(width: 12),
                _buildTab("Other Activity", _isActivity),
              ],
            ),
          ),
          
          if (!_isActivity && _isLoadingCampaignCheck)
            const LinearProgressIndicator(minHeight: 3),

          // --- SUBORDINATE SELECTION BAR ---
          if (!_isActivity)
            if (_isLoadingSubordinates)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16.0),
                child: Center(
                  child: SizedBox(
                    height: 24, 
                    width: 24, 
                    child: CircularProgressIndicator(strokeWidth: 2)
                  )
                ),
              )
            else if (_subordinates.isNotEmpty)
              _buildSubordinateBar(),

          Expanded(child: _isActivity ? _buildActivitySelector() : _buildAreaList()),
          
          Container(
            color: Colors.white,
            padding: _hasSameDoctorInMultipleCampaigns
                ? const EdgeInsets.fromLTRB(14, 8, 14, 4)
                : const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: _hasSameDoctorInMultipleCampaigns
                ? _buildSameDoctorMultipleCampaignsRemarkSection()
                : TextField(
                    controller: _remarkController,
                    decoration: InputDecoration(
                      labelText: "Add Remark ",
                      prefixIcon: const Icon(Icons.notes, color: Colors.grey),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    ),
                    maxLines: 2,
                    minLines: 1,
                  ),
          ),
          
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            color: Colors.white,
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isEditable ? _savePlan : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isEditable ? _primaryColor : Colors.grey, 
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))
                ),
                child: Text(
                  _isEditable ? "SAVE PLAN" : "DATE LOCKED", 
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: Colors.white)
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSameDoctorMultipleCampaignsRemarkSection() {
    final bool isOtherSelected = _selectedSameDoctorReason?.isOther == true;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1), // Light amber
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.shade300, width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  "There is same doctor in multiple campaigns today, so specify the reason *",
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_isLoadingSameDoctorReasons)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF4A148C),
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    "Loading reasons...",
                    style: TextStyle(fontSize: 11.5, color: Colors.grey),
                  ),
                ],
              ),
            )
          else if (_sameDoctorReasons.isEmpty)
            InkWell(
              onTap: () => _fetchSameDoctorReasons(forceRefresh: true),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.refresh, size: 15, color: _primaryColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "Unable to load reasons. Tap to retry.",
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: _primaryColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            DropdownButtonFormField<TourPlanReasonItem>(
              value: _sameDoctorReasons.contains(_selectedSameDoctorReason)
                  ? _selectedSameDoctorReason
                  : null,
              isDense: true,
              isExpanded: true,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFF4A148C), width: 1.5),
                ),
              ),
              hint: Text(
                "Select reason *",
                style: GoogleFonts.poppins(fontSize: 11.5, color: Colors.grey.shade600),
              ),
              items: _sameDoctorReasons.map((r) {
                return DropdownMenuItem<TourPlanReasonItem>(
                  value: r,
                  child: Text(
                    r.isOther ? "${r.reasonText} (Type manually)" : r.reasonText,
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: r.isOther ? FontWeight.w600 : FontWeight.normal,
                      color: r.isOther ? const Color(0xFF4A148C) : Colors.black87,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  final prev = _selectedSameDoctorReason;
                  _selectedSameDoctorReason = val;
                  _sameDoctorReasonError = null;
                  if (val != null && val.isOther && prev != null && !prev.isOther) {
                    if (_remarkController.text.trim() == prev.reasonText.trim()) {
                      _remarkController.clear();
                    }
                  }
                });
              },
            ),

          if (isOtherSelected) ...[
            const SizedBox(height: 6),
            TextField(
              controller: _remarkController,
              maxLines: 2,
              minLines: 1,
              autofocus: true,
              onChanged: (_) {
                if (_sameDoctorReasonError != null) {
                  setState(() => _sameDoctorReasonError = null);
                }
              },
              style: GoogleFonts.poppins(fontSize: 12),
              decoration: InputDecoration(
                isDense: true,
                hintText: "Enter reason *",
                hintStyle: GoogleFonts.poppins(fontSize: 11.5, color: Colors.grey.shade500),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFF4A148C), width: 1.5),
                ),
              ),
            ),
          ],

          if (_sameDoctorReasonError != null) ...[
            const SizedBox(height: 4),
            Text(
              _sameDoctorReasonError!,
              style: const TextStyle(color: Colors.red, fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCampaignSection() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF3E5F5), // Light purple
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF7B1FA2), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Campaign Day",
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF4A148C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Text(
            "Select Campaign:",
            style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.purple.shade900),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.purple.shade200, width: 1.2),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                value: null, 
                hint: Row(
                  children: [
                    const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 18),
                    const SizedBox(width: 8),
                    Text(
                      "Select Campaign",
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF4A148C),
                      ),
                    ),
                  ],
                ),
                icon: const Icon(Icons.arrow_drop_down, color: Color(0xFF4A148C)),
                items: _availableCampaigns.map((camp) {
                  final int cid = camp['id'];
                  final int docCount = (_campaignSelectedDoctorIds[cid] ?? {}).length;
                  final String campName = camp['campaign_name'] ?? 'Campaign';

                  return DropdownMenuItem<int>(
                    value: cid,
                    child: Row(
                      children: [
                        const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            campName,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF4A148C),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (docCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.purple.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              "$docCount tagged",
                              style: TextStyle(fontSize: 10, color: Colors.purple.shade800, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (campId) {
                  if (campId == null) return;
                  setState(() {
                    _selectedCampaignDropdownId = campId;
                    _activeCampaignIds.add(campId);
                  });
                  _onSelectCampaignAndOpenDoctors(campId);
                },
              ),
            ),
          ),
          if (_activeCampaignIds.isNotEmpty) ...[
            const SizedBox(height: 12),
            ..._activeCampaignIds.map((campId) {
              final camp = _availableCampaigns.firstWhere((c) => c['id'] == campId, orElse: () => {});
              final selectedIds = _campaignSelectedDoctorIds[campId] ?? {};
              final maxLimit = _campaignMaxDoctors[campId];
              final doctors = _campaignEligibleDoctors[campId] ?? [];
              final isLoadingDocs = _loadingDoctorCampaignIds.contains(campId);

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.purple.shade200, width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.purple.withOpacity(0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Card Header Headed with Campaign Name
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade50,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  camp['campaign_name'] ?? 'Campaign',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF4A148C),
                                  ),
                                ),
                                if (camp['campaign_type'] != null && camp['campaign_type'].toString().trim().isNotEmpty)
                                  Text(
                                    camp['campaign_type'].toString().trim(),
                                    style: GoogleFonts.poppins(fontSize: 10, color: Colors.purple.shade800),
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: selectedIds.isNotEmpty ? Colors.green.shade700 : Colors.orange.shade800,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              maxLimit != null 
                                ? "${selectedIds.length}/$maxLimit Calls"
                                : "No Limit",
                              style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.close, color: Colors.purple, size: 18),
                            tooltip: "Remove Campaign",
                            onPressed: () {
                              setState(() {
                                _activeCampaignIds.remove(campId);
                                _campaignSelectedDoctorIds.remove(campId);
                                _pendingAutoSyncDoctorRefs
                                    .removeWhere((ref) => ref.startsWith('$campId:'));
                                if (_selectedCampaignDropdownId == campId) {
                                  _selectedCampaignDropdownId = _activeCampaignIds.isNotEmpty ? _activeCampaignIds.last : null;
                                }
                              });
                              if (_loadingOwnerIds.isEmpty) {
                                _cleanupAutoSelectedRoutesAfterRemoval();
                              } else {
                                _pendingAutoCleanup = true;
                              }
                              _syncSameDoctorReasonState();
                            },
                          ),
                        ],
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Select / Change Doctors button
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: isLoadingDocs ? null : () => _showDoctorPicker(campId),
                                  icon: isLoadingDocs 
                                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Icon(Icons.person_add_alt_1, size: 16),
                                  label: Text(
                                    selectedIds.isEmpty 
                                      ? "Select Doctors" 
                                      : "Change Doctors (${selectedIds.length})",
                                    style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF4A148C),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Individual Good Cards for Each Selected Doctor
                          if (selectedIds.isEmpty) ...[
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline, size: 14, color: Colors.grey.shade500),
                                  const SizedBox(width: 6),
                                  Text(
                                    "No doctors tagged yet. Tap above to select.",
                                    style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 10),
                            Text(
                              "Tagged Doctors (${selectedIds.length}):",
                              style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade800),
                            ),
                            const SizedBox(height: 6),
                            ...selectedIds.map((docId) {
                              final doc = doctors.firstWhere(
                                (d) => d['doctor_id'] == docId,
                                orElse: () => {'doctor_name': 'Doctor #$docId', 'doctor_id': docId},
                              );
                              return Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 6),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(color: Colors.purple.shade100),
                                ),
                                color: const Color(0xFFFAFAFC),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      CircleAvatar(
                                        radius: 16,
                                        backgroundColor: const Color(0xFFF3E5F5),
                                        child: const Icon(Icons.medical_services_outlined, color: Color(0xFF4A148C), size: 16),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    doc['doctor_name'] ?? 'Doctor #$docId',
                                                    style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black87),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                // if (doc['doctor_category'] != null && doc['doctor_category'].toString().isNotEmpty)
                                                //   Container(
                                                //     padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                //     decoration: BoxDecoration(
                                                //       color: Colors.blue.shade50,
                                                //       borderRadius: BorderRadius.circular(4),
                                                //       border: Border.all(color: Colors.blue.shade200),
                                                //     ),
                                                //     child: Text(
                                                //       doc['doctor_category'].toString(),
                                                //       style: TextStyle(fontSize: 9, color: Colors.blue.shade800, fontWeight: FontWeight.bold),
                                                //     ),
                                                //   ),
                                              ],
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              "${doc['speciality'] ?? ''} ${doc['qualification'] != null ? '• ${doc['qualification']}' : ''}".trim(),
                                              style: GoogleFonts.poppins(fontSize: 10, color: Colors.grey.shade700),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Row(
                                              children: [
                                                if (doc['area'] != null && doc['area'].toString().isNotEmpty) ...[
                                                  const Icon(Icons.location_on_outlined, size: 11, color: Colors.grey),
                                                  const SizedBox(width: 2),
                                                  Text(
                                                    "${doc['area']}${doc['town'] != null ? ', ${doc['town']}' : ''}",
                                                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                                                  ),
                                                  const SizedBox(width: 6),
                                                ],
                                                Text("ID: #${doc['doctor_id'] ?? docId}", style: TextStyle(fontSize: 9, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(Icons.remove_circle_outline, color: Colors.redAccent, size: 18),
                                        tooltip: "Remove Doctor",
                                        onPressed: () {
                                          setState(() {
                                            _campaignSelectedDoctorIds[campId]?.remove(docId);
                                            _pendingAutoSyncDoctorRefs.remove('$campId:$docId');
                                          });
                                          if (_loadingOwnerIds.isEmpty) {
                                            _cleanupAutoSelectedRoutesAfterRemoval();
                                          } else {
                                            _pendingAutoCleanup = true;
                                          }
                                          _syncSameDoctorReasonState();
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildUnlockBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.green.shade50,
      child: Row(
        children: [
          Icon(Icons.lock_open, size: 18, color: Colors.green.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _unlockReason != null && _unlockReason!.isNotEmpty 
                ? "Date Unlocked: $_unlockReason"
                : "Active authorized unlock for this tour date",
              style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.green.shade800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLockBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.red.shade50,
      child: Row(
        children: [
          Icon(Icons.lock, size: 18, color: Colors.red.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "Tour date is locked on an approved/pending month. Modification requires manager unlock.",
              style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.red.shade800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab(String label, bool isActive) {
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _isActivity = label.contains("Activity")),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isActive ? _primaryColor : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isActive ? _primaryColor : Colors.grey.shade300),
          ),
          alignment: Alignment.center,
          child: Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: isActive ? Colors.white : Colors.grey.shade600)),
        ),
      ),
    );
  }

  Widget _buildSubordinateBar() {
    final activeKeys = _activeOwnerKeys;
    final bool canRemoveSingleChip = activeKeys.length > 1;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: InkWell(
        onTap: _showSubordinatePicker,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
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
                  Icon(Icons.handshake, color: _primaryColor, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Working With / Territories (${activeKeys.length} selected)",
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.blue.shade800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _primaryColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      "+ Select",
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              if (activeKeys.isNotEmpty) ...[
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 150),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: activeKeys.map((ownerKey) {
                        final bool isSelf = ownerKey == _selfOwnerKey;
                        final int count = _selectedCountForOwner(ownerKey);
                        final String label = isSelf
                            ? (widget.userId == null
                                ? 'My Territory (Self)'
                                : widget.userName)
                            : _ownerDisplayName(ownerKey);

                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelf
                                  ? _primaryColor.withOpacity(0.4)
                                  : Colors.blue.shade200,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isSelf
                                    ? Icons.person_pin_circle
                                    : Icons.person_outline,
                                size: 14,
                                color: _primaryColor,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  count > 0 ? "$label ($count)" : label,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _primaryColor,
                                  ),
                                ),
                              ),
                              if (canRemoveSingleChip || !isSelf) ...[
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () => _removeTerritoryChip(ownerKey),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: _primaryColor.withOpacity(0.8),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAreaList() {
    final activeKeys = _activeOwnerKeys;
    final totalSelected = _allSelectedAreaIds.length;
    final q = _areaSearchQuery.trim().toLowerCase();

    final Map<int, List<Map<String, dynamic>>> filteredByOwner = {};
    for (final ownerKey in activeKeys) {
      final ownerAreas = _areasByOwner[ownerKey] ?? [];
      filteredByOwner[ownerKey] = q.isEmpty
          ? ownerAreas
          : ownerAreas.where((a) {
              final name = (a['name'] ?? '').toString().toLowerCase();
              final raw = (a['raw_name'] ?? '').toString().toLowerCase();
              return name.contains(q) || raw.contains(q);
            }).toList();
    }

    final List<int> orderedKeys = List<int>.from(activeKeys);
    if (q.isNotEmpty) {
      final originalIndex = {
        for (int i = 0; i < activeKeys.length; i++) activeKeys[i]: i,
      };
      int matchRank(int ownerKey) {
        final matches = filteredByOwner[ownerKey] ?? const [];
        if (matches.isEmpty) return 4;
        final hasExactOrPrefix = matches.any((a) {
          final name = (a['name'] ?? '').toString().toLowerCase();
          final raw = (a['raw_name'] ?? '').toString().toLowerCase();
          return raw == q || name == q || raw.startsWith(q) || name.startsWith(q);
        });
        if (hasExactOrPrefix) return ownerKey == _selfOwnerKey ? 1 : 0;
        return ownerKey == _selfOwnerKey ? 3 : 2;
      }

      orderedKeys.sort((a, b) {
        final rA = matchRank(a);
        final rB = matchRank(b);
        if (rA != rB) return rA.compareTo(rB);
        final cA = (filteredByOwner[a] ?? const []).length;
        final cB = (filteredByOwner[b] ?? const []).length;
        if (cA != cB) return cB.compareTo(cA);
        return (originalIndex[a] ?? 0).compareTo(originalIndex[b] ?? 0);
      });
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        // Campaign Section displayed ONLY during Field Work (Area)
        if (widget.isCampaignTpEligible && _availableCampaigns.isNotEmpty)
          _buildCampaignSection(),

        Padding(
          padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  activeKeys.length > 1
                      ? "Select Routes Across Territories"
                      : (_includeSelfTerritory && _selectedSubordinateIds.isEmpty
                          ? "Select Specific Areas"
                          : "Select Subordinate's Areas"),
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade800,
                    fontSize: 14,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: totalSelected > 0
                      ? _primaryColor.withOpacity(0.1)
                      : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  "$totalSelected Selected",
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: totalSelected > 0 ? _primaryColor : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _areaSearchCtrl,
              onChanged: (val) => setState(() => _areaSearchQuery = val),
              style: GoogleFonts.poppins(fontSize: 13),
              decoration: InputDecoration(
                hintText: "Search routes or areas...",
                hintStyle: GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade500),
                prefixIcon: Icon(Icons.search, size: 18, color: _primaryColor),
                suffixIcon: _areaSearchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () {
                          _areaSearchCtrl.clear();
                          setState(() => _areaSearchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
            ),
          ),
        ),

        if (_isLoadingAnyAreas && activeKeys.every((k) => !_areasByOwner.containsKey(k)))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator(color: _primaryColor)),
          )
        else
          ...orderedKeys.map((ownerKey) {
            final bool isSelf = ownerKey == _selfOwnerKey;
            final bool isLoadingOwner = _loadingOwnerIds.contains(ownerKey);
            final List<Map<String, dynamic>> ownerAreas = _areasByOwner[ownerKey] ?? [];
            final List<Map<String, dynamic>> filteredAreas =
                filteredByOwner[ownerKey] ?? const [];
            final bool isCollapsed = q.isNotEmpty
                ? (filteredAreas.isEmpty && !isLoadingOwner)
                : _collapsedOwnerKeys.contains(ownerKey);

            final selectedSet = _selectedAreaIdsByOwner[ownerKey] ?? <String>{};
            final sub = isSelf ? null : _findSubordinateById(ownerKey);
            final String? desig = sub?['designation']?.toString();
            final bool showSectionHeader = orderedKeys.length > 1 || !isSelf;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showSectionHeader)
                  InkWell(
                    onTap: () {
                      setState(() {
                        if (isCollapsed) {
                          _collapsedOwnerKeys.remove(ownerKey);
                        } else {
                          _collapsedOwnerKeys.add(ownerKey);
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      margin: const EdgeInsets.only(top: 4, bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: isSelf ? const Color(0xFFEDE7F6) : Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelf
                              ? const Color(0xFFCE93D8)
                              : Colors.blue.shade200,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelf ? Icons.person_pin_circle : Icons.badge_outlined,
                            size: 18,
                            color: _primaryColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _ownerDisplayName(ownerKey),
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: _primaryColor,
                                  ),
                                ),
                                if (desig != null && desig.isNotEmpty)
                                  Text(
                                    desig,
                                    style: GoogleFonts.poppins(
                                      fontSize: 10.5,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: q.isNotEmpty
                                  ? (filteredAreas.isNotEmpty
                                      ? Colors.green.shade700
                                      : Colors.white)
                                  : (selectedSet.isNotEmpty
                                      ? _primaryColor
                                      : Colors.white),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              q.isNotEmpty
                                  ? "${filteredAreas.length} match"
                                  : "${selectedSet.length}/${ownerAreas.length}",
                              style: GoogleFonts.poppins(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: q.isNotEmpty
                                    ? (filteredAreas.isNotEmpty
                                        ? Colors.white
                                        : Colors.grey.shade600)
                                    : (selectedSet.isNotEmpty
                                        ? Colors.white
                                        : Colors.grey.shade700),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            isCollapsed
                                ? Icons.keyboard_arrow_down_rounded
                                : Icons.keyboard_arrow_up_rounded,
                            color: _primaryColor,
                          ),
                        ],
                      ),
                    ),
                  ),

                if (!isCollapsed) ...[
                  if (isLoadingOwner && ownerAreas.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _primaryColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            "Loading routes...",
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (filteredAreas.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text(
                          ownerAreas.isEmpty
                              ? "No areas available."
                              : "No routes matching \"$_areaSearchQuery\".",
                          style: TextStyle(color: Colors.grey.shade500, fontSize: 12.5),
                        ),
                      ),
                    )
                  else
                    ...filteredAreas.map((area) {
                      final String areaId = area['id'].toString();
                      final bool isSelected = selectedSet.contains(areaId);
                      final bool isPlannedBySub = area['planned_by_sub'] == true;

                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isSelected
                                ? _primaryColor
                                : (isPlannedBySub
                                    ? Colors.green.shade300
                                    : Colors.grey.shade200),
                            width: isSelected || isPlannedBySub ? 2 : 1,
                          ),
                        ),
                        child: CheckboxListTile(
                          value: isSelected,
                          activeColor: _primaryColor,
                          checkboxShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                          onChanged: (val) {
                            setState(() {
                              final targetSet = _selectedAreaIdsByOwner
                                  .putIfAbsent(ownerKey, () => {});
                              // Manual toggle overrides auto-selection tracking
                              _autoSelectedAreaKeys.remove('$ownerKey:$areaId');
                              if (val == true) {
                                targetSet.add(areaId);
                              } else {
                                targetSet.remove(areaId);
                              }
                            });
                          },
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  area['name'],
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              if (isPlannedBySub)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: Colors.green.shade200),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.check_circle,
                                          size: 10, color: Colors.green.shade700),
                                      const SizedBox(width: 4),
                                      Text(
                                        "Planned by Subordinate",
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: Colors.green.shade800,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Row(
                              children: [
                                const Icon(Icons.medical_services_outlined,
                                    size: 14, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(
                                  "${area['dr_count']} Doctors Tagged",
                                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 6),
                ],
              ],
            );
          }),
      ],
    );
  }

  Widget _buildActivitySelector() {
    final currentActivities = List<String>.from(_activities);
    if (_selectedActivity != null && !currentActivities.contains(_selectedActivity)) {
      currentActivities.add(_selectedActivity!);
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Select Activity Type", style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: Colors.grey.shade800)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade300)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                hint: const Text("Choose Activity..."),
                value: _selectedActivity,
                items: currentActivities.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                onChanged: (val) => setState(() => _selectedActivity = val),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// CUSTOM SUBORDINATE SEARCH BOTTOM SHEET
// =========================================================================

class _SubordinateSearchSheet extends StatefulWidget {
  final List<dynamic> subordinates;
  final bool initialIncludeSelf;
  final Set<int> initialSelectedSubIds;
  final String selfLabel;
  final String selfSubtitle;
  final void Function(bool includeSelf, List<int> selectedSubIds) onConfirm;
  final Color primaryColor;

  const _SubordinateSearchSheet({
    required this.subordinates,
    required this.initialIncludeSelf,
    required this.initialSelectedSubIds,
    required this.selfLabel,
    required this.selfSubtitle,
    required this.onConfirm,
    required this.primaryColor,
  });

  @override
  State<_SubordinateSearchSheet> createState() => _SubordinateSearchSheetState();
}

class _SubordinateSearchSheetState extends State<_SubordinateSearchSheet> {
  String _searchQuery = "";
  late List<dynamic> _filteredList;
  late bool _includeSelf;
  late List<int> _selectedSubIds;

  @override
  void initState() {
    super.initState();
    _filteredList = widget.subordinates;
    _includeSelf = widget.initialIncludeSelf;
    _selectedSubIds = widget.initialSelectedSubIds.toList();
  }

  void _filter(String query) {
    setState(() {
      _searchQuery = query;
      final q = query.toLowerCase();
      _filteredList = widget.subordinates.where((sub) {
        final name = (sub['name'] ?? sub['full_name'] ?? '').toString().toLowerCase();
        final desig = (sub['designation'] ?? '').toString().toLowerCase();
        final hq = (sub['head_qtr'] ?? '').toString().toLowerCase();
        return name.contains(q) || desig.contains(q) || hq.contains(q);
      }).toList();
    });
  }

  int get _totalSelected => (_includeSelf ? 1 : 0) + _selectedSubIds.length;

  void _toggleSubordinate(int id) {
    setState(() {
      if (_selectedSubIds.contains(id)) {
        _selectedSubIds.remove(id);
      } else {
        _selectedSubIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool canApply = _totalSelected > 0;

    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.shade200))),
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
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Select Territories",
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Mix your route with multiple subordinates",
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: _filter,
                  decoration: InputDecoration(
                    hintText: "Search team member, designation, HQ...",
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
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _filteredList.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  final q = _searchQuery.toLowerCase().trim();
                  if (q.isNotEmpty &&
                      !widget.selfLabel.toLowerCase().contains(q) &&
                      !widget.selfSubtitle.toLowerCase().contains(q) &&
                      !"self".contains(q) &&
                      !"my territory".contains(q)) {
                    return const SizedBox.shrink();
                  }
                  return _buildSubordinateTile(
                    name: widget.selfLabel,
                    subtitle: widget.selfSubtitle,
                    isSelected: _includeSelf,
                    isSelf: true,
                    onTap: () => setState(() => _includeSelf = !_includeSelf),
                  );
                }

                final sub = _filteredList[index - 1];
                final int? subId = int.tryParse(sub['id']?.toString() ?? '');
                if (subId == null) return const SizedBox.shrink();

                final bool isSelected = _selectedSubIds.contains(subId);
                final String desig = (sub['designation'] ?? 'Team Member').toString();
                final String hq = (sub['head_qtr'] ?? '').toString();
                final String subtitle = [desig, hq].where((s) => s.isNotEmpty).join(' • ');

                return _buildSubordinateTile(
                  name: (sub['name'] ?? sub['full_name'] ?? 'Unknown').toString(),
                  subtitle: subtitle,
                  imageUrl: sub['photo']?.toString(),
                  isSelected: isSelected,
                  onTap: () => _toggleSubordinate(subId),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canApply ? widget.primaryColor : Colors.grey.shade400,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: canApply ? 1 : 0,
                  ),
                  onPressed: canApply
                      ? () {
                          Navigator.pop(context);
                          widget.onConfirm(
                            _includeSelf,
                            List<int>.from(_selectedSubIds),
                          );
                        }
                      : null,
                  child: Text(
                    canApply
                        ? "Apply ($_totalSelected ${_totalSelected == 1 ? 'Territory' : 'Territories'})"
                        : "Select at least one territory",
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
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

  Widget _buildSubordinateTile({
    required String name,
    required String subtitle,
    String? imageUrl,
    required bool isSelected,
    bool isSelf = false,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected ? widget.primaryColor.withOpacity(0.06) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? widget.primaryColor : Colors.grey.shade200,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          radius: 22,
          backgroundColor: isSelf
              ? widget.primaryColor.withOpacity(0.12)
              : Colors.grey.shade100,
          backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
          child: imageUrl == null
              ? Icon(
                  isSelf ? Icons.person_pin_circle : Icons.person,
                  color: isSelf ? widget.primaryColor : Colors.grey.shade400,
                )
              : null,
        ),
        title: Text(
          name,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
            color: isSelected ? widget.primaryColor : Colors.black87,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: GoogleFonts.poppins(fontSize: 11.5, color: Colors.grey.shade600),
        ),
        trailing: Checkbox(
          value: isSelected,
          activeColor: widget.primaryColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          onChanged: (_) => onTap(),
        ),
      ),
    );
  }
}

// =========================================================================
// CUSTOM CAMPAIGN DOCTOR SEARCH BOTTOM SHEET
// =========================================================================

class _CampaignDoctorSearchSheet extends StatefulWidget {
  final String campaignName;
  final List<Map<String, dynamic>> doctors;
  final Set<int> selectedDoctorIds;
  final int? maxDoctors;
  final String doctorIdentification;
  final Function(Set<int>) onSelectionChanged;
  final Color primaryColor;

  const _CampaignDoctorSearchSheet({
    required this.campaignName,
    required this.doctors,
    required this.selectedDoctorIds,
    required this.maxDoctors,
    required this.doctorIdentification,
    required this.onSelectionChanged,
    required this.primaryColor,
  });

  @override
  State<_CampaignDoctorSearchSheet> createState() => _CampaignDoctorSearchSheetState();
}

class _CampaignDoctorSearchSheetState extends State<_CampaignDoctorSearchSheet> {
  String _searchQuery = "";
  late Set<int> _currentSelections;

  @override
  void initState() {
    super.initState();
    _currentSelections = Set<int>.from(widget.selectedDoctorIds);
  }

  List<Map<String, dynamic>> get _filteredDoctors {
    if (_searchQuery.trim().isEmpty) return widget.doctors;
    final q = _searchQuery.toLowerCase();
    return widget.doctors.where((d) {
      final name = d['doctor_name']?.toString().toLowerCase() ?? '';
      final id = d['doctor_id']?.toString().toLowerCase() ?? '';
      final spec = d['speciality']?.toString().toLowerCase() ?? '';
      final town = d['town']?.toString().toLowerCase() ?? '';
      final area = d['area']?.toString().toLowerCase() ?? '';
      final routeName = d['route_name']?.toString().toLowerCase() ?? '';
      return name.contains(q) ||
          id.contains(q) ||
          spec.contains(q) ||
          town.contains(q) ||
          area.contains(q) ||
          routeName.contains(q);
    }).toList();
  }

  void _toggle(int doctorId) {
    setState(() {
      if (_currentSelections.contains(doctorId)) {
        _currentSelections.remove(doctorId);
      } else {
        if (widget.maxDoctors != null && _currentSelections.length >= widget.maxDoctors!) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Maximum ${widget.maxDoctors} calls allowed for this campaign."),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 2),
            ),
          );
          return;
        }
        _currentSelections.add(doctorId);
      }
    });
    widget.onSelectionChanged(_currentSelections);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.shade200))),
            child: Column(
              children: [
                Container(height: 4, width: 40, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10))),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3E5F5),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.campaign, color: Color(0xFF4A148C), size: 22),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.campaignName, 
                                  style: GoogleFonts.poppins(
                                    fontSize: 15, 
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF4A148C),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  widget.maxDoctors != null
                                    ? "Selected: ${_currentSelections.length} / ${widget.maxDoctors} Calls"
                                    : "Selected: ${_currentSelections.length} Calls (No Limit)",
                                  style: GoogleFonts.poppins(
                                    fontSize: 11, 
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4A148C),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: Text("Done", style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (q) => setState(() => _searchQuery = q),
                  decoration: InputDecoration(
                    hintText: "Search by doctor name, speciality, route, area...",
                    prefixIcon: const Icon(Icons.search, color: Color(0xFF4A148C)),
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _filteredDoctors.isEmpty
                ? Center(
                    child: Text(
                      widget.doctors.isEmpty 
                        ? "No eligible doctors found." 
                        : "No matching doctors found.",
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _filteredDoctors.length,
                    itemBuilder: (context, index) {
                      final doc = _filteredDoctors[index];
                      final int docId = int.tryParse(doc['doctor_id']?.toString() ?? '0') ?? 0;
                      final isSelected = _currentSelections.contains(docId);

                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isSelected ? const Color(0xFF4A148C) : Colors.grey.shade200,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: CheckboxListTile(
                          value: isSelected,
                          activeColor: const Color(0xFF4A148C),
                          checkboxShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                          onChanged: (_) => _toggle(docId),
                          title: Text(
                            doc['doctor_name'] ?? 'Doctor #$docId',
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Text(
                                "${doc['speciality'] ?? ''} ${doc['qualification'] != null ? '• ${doc['qualification']}' : ''}",
                                style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade700),
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 8,
                                runSpacing: 3,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (doc['route_name'] != null &&
                                      doc['route_name'].toString().trim().isNotEmpty)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.route_outlined,
                                            size: 12, color: Color(0xFF4A148C)),
                                        const SizedBox(width: 2),
                                        Text(
                                          doc['route_name'].toString().trim(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF4A148C),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  if (doc['area'] != null)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.location_on,
                                            size: 12, color: Colors.grey),
                                        const SizedBox(width: 2),
                                        Text(
                                          "${doc['area']}${doc['town'] != null ? ', ${doc['town']}' : ''}",
                                          style: const TextStyle(
                                              fontSize: 11, color: Colors.grey),
                                        ),
                                      ],
                                    ),
                                  Text(
                                    "ID: #$docId",
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade600,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}