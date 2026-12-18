/// Strips leading prefixes like `dr.`, `DR`, `doctor`, `Dr`, `DOCTOR` from a doctor name.
String stripDoctorPrefix(String raw) {
  return raw
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(
        RegExp(r'^(?:(?:doctor|dr)(?:\.\s*|\s+|$))+', caseSensitive: false),
        '',
      )
      .trim();
}

/// Formats a doctor name with a consistent single `"Dr. "` prefix.
String formatCleanDoctorName(String raw) {
  final clean = stripDoctorPrefix(raw);
  if (clean.isEmpty) return '';
  return 'Dr. $clean';
}

List<String> _parseStringList(dynamic raw) {
  if (raw == null) return [];
  if (raw is List) {
    return raw
        .map((e) {
          // pathfinder_brands may be a list of objects: {"brand_cluster": "X", ...}
          if (e is Map) {
            return (e['brand_cluster'] ?? e['brand_name'] ?? '').toString().trim();
          }
          return e.toString().trim();
        })
        .where((s) => s.isNotEmpty)
        .toList();
  }
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return [];
    if (trimmed.contains(',')) {
      return trimmed
          .split(',')
          .map((e) => e.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return [trimmed];
  }
  return [raw.toString().trim()];
}

int? _parseInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw.toString().trim());
}

num? _parseNum(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw;
  return num.tryParse(raw.toString().trim());
}

bool _parseBool(dynamic raw, {bool fallback = false}) {
  if (raw == null) return fallback;
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final s = raw.toString().trim().toLowerCase();
  if (s == 'true' || s == '1' || s == 'yes') return true;
  if (s == 'false' || s == '0' || s == 'no') return false;
  return fallback;
}

String? _parseNullableString(dynamic raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return s;
}

List<int> _parseIntList(dynamic raw) {
  if (raw == null) return [];
  if (raw is List) {
    return raw
        .map((e) => _parseInt(e))
        .whereType<int>()
        .toList();
  }
  final parsed = _parseInt(raw);
  return parsed != null ? [parsed] : [];
}

class BrandPriorityBrand {
  final String brandCluster;
  final String brandName;
  final int? gstBrandProductId;
  final int? brandPathfinderId;
  final List<String> preferredSpecialities;
  final String? composition;
  final List<String> skus;
  final List<int> gstBrandProductIds;
  final bool isPathfinder;
  final bool isCampaign;
  final String? campaignName;
  final num? valuePotential;
  final bool isNonPathfinderCcd;
  final String? recommendedSlot;
  final int? pathfinderDoctorCount;

  BrandPriorityBrand({
    required this.brandCluster,
    required this.brandName,
    this.gstBrandProductId,
    this.brandPathfinderId,
    this.preferredSpecialities = const [],
    this.composition,
    this.skus = const [],
    this.gstBrandProductIds = const [],
    this.isPathfinder = false,
    this.isCampaign = false,
    this.campaignName,
    this.valuePotential,
    this.isNonPathfinderCcd = false,
    this.recommendedSlot,
    this.pathfinderDoctorCount,
  });

  factory BrandPriorityBrand.fromJson(Map<String, dynamic> json) {
    return BrandPriorityBrand(
      brandCluster: (json['brand_cluster'] ?? json['brand_name'] ?? '').toString(),
      brandName: (json['brand_name'] ?? json['brand_cluster'] ?? '').toString(),
      gstBrandProductId: _parseInt(json['gst_brand_product_id']),
      brandPathfinderId: _parseInt(json['brand_pathfinder_id']),
      preferredSpecialities: _parseStringList(json['preferred_specialities']),
      composition: _parseNullableString(json['composition']),
      skus: _parseStringList(json['skus']),
      gstBrandProductIds: _parseIntList(json['gst_brand_product_ids']),
      isPathfinder: _parseBool(json['is_pathfinder']),
      isCampaign: _parseBool(json['is_campaign']),
      campaignName: _parseNullableString(json['campaign_name']),
      valuePotential: _parseNum(json['value_potential']),
      isNonPathfinderCcd: _parseBool(json['is_non_pathfinder_ccd']),
      recommendedSlot: _parseNullableString(json['recommended_slot']),
      pathfinderDoctorCount: _parseInt(json['pathfinder_doctor_count']),
    );
  }
}

class DoctorPriorityItem {
  int priorityRank;
  String brandCluster;
  String? brandName;
  String? priorityLabel;
  bool isPathfinder;
  bool isCampaign;
  String? slotType;
  bool isNonPathfinderCcd;
  bool? campaignDayPromoted;

  DoctorPriorityItem({
    required this.priorityRank,
    required this.brandCluster,
    this.brandName,
    this.priorityLabel,
    this.isPathfinder = false,
    this.isCampaign = false,
    this.slotType,
    this.isNonPathfinderCcd = false,
    this.campaignDayPromoted,
  });

  factory DoctorPriorityItem.fromJson(Map<String, dynamic> json) {
    return DoctorPriorityItem(
      priorityRank: _parseInt(json['priority_rank']) ?? 1,
      brandCluster: (json['brand_cluster'] ?? json['brand_name'] ?? '').toString(),
      brandName: _parseNullableString(json['brand_name']),
      priorityLabel: _parseNullableString(json['priority_label']),
      isPathfinder: _parseBool(json['is_pathfinder']),
      isCampaign: _parseBool(json['is_campaign']),
      slotType: _parseNullableString(json['slot_type']),
      isNonPathfinderCcd: _parseBool(json['is_non_pathfinder_ccd']),
      campaignDayPromoted: json.containsKey('campaign_day_promoted') &&
              json['campaign_day_promoted'] != null
          ? _parseBool(json['campaign_day_promoted'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'priority_rank': priorityRank,
      'brand_cluster': brandCluster,
    };
  }
}

class DayComboOption {
  final String label;
  final List<String> days;

  DayComboOption({
    required this.label,
    required this.days,
  });

  factory DayComboOption.fromJson(Map<String, dynamic> json) {
    return DayComboOption(
      label: (json['label'] ?? '').toString().trim(),
      days: _parseStringList(json['days']),
    );
  }
}

class TimeSlotOption {
  final String value;
  final String short;
  final String compact;
  final String label;

  TimeSlotOption({
    required this.value,
    required this.short,
    required this.compact,
    required this.label,
  });

  factory TimeSlotOption.fromJson(Map<String, dynamic> json) {
    final val = (json['value'] ?? json['label'] ?? '').toString().trim();
    final lbl = (json['label'] ?? val).toString().trim();
    final sh = (json['short'] ?? lbl).toString().trim();
    final cmp = (json['compact'] ?? sh).toString().trim();
    return TimeSlotOption(
      value: val,
      short: sh,
      compact: cmp,
      label: lbl,
    );
  }

  bool matches(String raw) {
    final q = raw.trim().toLowerCase();
    if (q.isEmpty) return false;
    return value.trim().toLowerCase() == q ||
        short.trim().toLowerCase() == q ||
        compact.trim().toLowerCase() == q ||
        label.trim().toLowerCase() == q;
  }
}

class ScheduleOptions {
  final List<String> days;
  final List<DayComboOption> dayCombos;
  final List<TimeSlotOption> timeSlots;
  final bool allowDayWiseSlots;

  ScheduleOptions({
    required this.days,
    this.dayCombos = const [],
    this.timeSlots = const [],
    this.allowDayWiseSlots = false,
  });

  factory ScheduleOptions.fromJson(Map<String, dynamic> json) {
    final rawCombos = json['day_combos'];
    final combos = <DayComboOption>[];
    if (rawCombos is List) {
      for (final item in rawCombos) {
        if (item is Map) {
          final parsed = DayComboOption.fromJson(Map<String, dynamic>.from(item));
          if (parsed.days.isNotEmpty) combos.add(parsed);
        }
      }
    }

    final rawSlots = json['time_slots'];
    final slots = <TimeSlotOption>[];
    if (rawSlots is List) {
      for (final item in rawSlots) {
        if (item is Map) {
          final parsed = TimeSlotOption.fromJson(Map<String, dynamic>.from(item));
          if (parsed.value.isNotEmpty) slots.add(parsed);
        }
      }
    }

    return ScheduleOptions(
      days: _parseStringList(json['days']),
      dayCombos: combos,
      timeSlots: slots,
      allowDayWiseSlots: _parseBool(json['allow_day_wise_slots']),
    );
  }

  TimeSlotOption? findMatchingSlot(String raw) {
    for (final slot in timeSlots) {
      if (slot.matches(raw)) return slot;
    }
    return null;
  }
}

class MclDoctorPriority {
  final int doctorId;
  final String doctorName;
  final String speciality;
  final String? qualification;
  final String? visitCategory;
  final String? routeName;
  final String? mobile;
  final String? preferredCallDays;
  final String? preferredCallTime;
  final int pathfinderBrandCount;
  final int? pathfinderMaxLimit;
  final List<String> pathfinderBrands;
  final List<DoctorPriorityItem> priorities;
  final List<DoctorPriorityItem> corePriorities;
  final List<DoctorPriorityItem> postCoreCcdBrands;
  final List<DoctorPriorityItem> effectivePriorities;
  final int? corePrioritySlots;
  final int priorityCount;
  final String? approvalStatus;
  final String? rejectionReason;
  final ScheduleOptions? scheduleOptions;

  MclDoctorPriority({
    required this.doctorId,
    required this.doctorName,
    required this.speciality,
    this.qualification,
    this.visitCategory,
    this.routeName,
    this.mobile,
    this.preferredCallDays,
    this.preferredCallTime,
    this.pathfinderBrandCount = 0,
    this.pathfinderMaxLimit,
    this.pathfinderBrands = const [],
    this.priorities = const [],
    this.corePriorities = const [],
    this.postCoreCcdBrands = const [],
    this.effectivePriorities = const [],
    this.corePrioritySlots,
    this.priorityCount = 0,
    this.approvalStatus,
    this.rejectionReason,
    this.scheduleOptions,
  });

  String get cleanNameWithoutPrefix => stripDoctorPrefix(doctorName);
  String get formattedDoctorName => formatCleanDoctorName(doctorName);

  bool get isPrioritized => priorities.isNotEmpty;
  bool get isApproved => approvalStatus?.toLowerCase() == 'approved';
  bool get isPending => approvalStatus?.toLowerCase() == 'pending';
  bool get isRejected => approvalStatus?.toLowerCase() == 'rejected';

  static List<DoctorPriorityItem> _parsePriorityList(dynamic rawPriorities) {
    final parsedPriorities = <DoctorPriorityItem>[];
    if (rawPriorities is List) {
      for (int i = 0; i < rawPriorities.length; i++) {
        final p = rawPriorities[i];
        if (p is Map) {
          parsedPriorities.add(
            DoctorPriorityItem.fromJson(Map<String, dynamic>.from(p)),
          );
        } else if (p is String && p.trim().isNotEmpty) {
          parsedPriorities.add(
            DoctorPriorityItem(
              priorityRank: i + 1,
              brandCluster: p.trim(),
            ),
          );
        }
      }
    }
    return parsedPriorities;
  }

  factory MclDoctorPriority.fromJson(Map<String, dynamic> json) {
    final parsedPriorities = _parsePriorityList(json['priorities']);
    final parsedCore = _parsePriorityList(json['core_priorities']);
    final parsedPostCoreCcd = _parsePriorityList(json['post_core_ccd_brands']);
    final parsedEffective = _parsePriorityList(json['effective_priorities']);

    return MclDoctorPriority(
      doctorId: _parseInt(json['doctor_id']) ?? 0,
      doctorName: (json['doctor_name'] ?? '').toString(),
      speciality: (json['speciality'] ?? '').toString(),
      qualification: _parseNullableString(json['qualification']),
      visitCategory: _parseNullableString(json['visit_category']),
      routeName: _parseNullableString(json['route_name']),
      mobile: _parseNullableString(json['mobile']),
      preferredCallDays: _parseNullableString(json['preferred_call_days']),
      preferredCallTime: _parseNullableString(json['preferred_call_time']),
      pathfinderBrandCount: _parseInt(json['pathfinder_brand_count']) ?? 0,
      pathfinderMaxLimit: _parseInt(json['pathfinder_max_limit']),
      pathfinderBrands: _parseStringList(json['pathfinder_brands']),
      priorities: parsedPriorities,
      corePriorities: parsedCore,
      postCoreCcdBrands: parsedPostCoreCcd,
      effectivePriorities: parsedEffective,
      corePrioritySlots: _parseInt(json['core_priority_slots']),
      priorityCount: _parseInt(json['priority_count']) ?? parsedPriorities.length,
      approvalStatus: _parseNullableString(json['approval_status']),
      rejectionReason: _parseNullableString(
        json['rejection_reason'] ?? json['reject_reason'],
      ),
      scheduleOptions: json['schedule_options'] is Map
          ? ScheduleOptions.fromJson(
              Map<String, dynamic>.from(json['schedule_options'] as Map),
            )
          : null,
    );
  }
}

class PrioritySummary {
  final int totalMclDoctors;
  final int prioritizedDoctors;
  final int pendingDoctors;
  final int approvedDoctors;
  final int rejectedDoctors;
  final int draftDoctors;
  final int unmappedDoctors;
  final int? minRequiredBrands;
  final String? approvalStatus;
  final String? rejectionReason;
  final String? submittedAt;
  final String? approvedAt;

  PrioritySummary({
    this.totalMclDoctors = 0,
    this.prioritizedDoctors = 0,
    this.pendingDoctors = 0,
    this.approvedDoctors = 0,
    this.rejectedDoctors = 0,
    this.draftDoctors = 0,
    this.unmappedDoctors = 0,
    this.minRequiredBrands,
    this.approvalStatus,
    this.rejectionReason,
    this.submittedAt,
    this.approvedAt,
  });

  bool get isApproved => approvalStatus == 'approved';
  bool get isPending => approvalStatus == 'pending';
  bool get isRejected => approvalStatus == 'rejected';
  bool get isDraft => approvalStatus == 'draft';

  factory PrioritySummary.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['approval_status']?.toString().trim().toLowerCase();
    final normalizedStatus = (rawStatus == null || rawStatus.isEmpty)
        ? null
        : (rawStatus == 'submitted' ? 'pending' : rawStatus);

    final rawReason = json['rejection_reason']?.toString().trim();
    final parsedReason = (rawReason == null ||
            rawReason.isEmpty ||
            rawReason.toLowerCase() == 'null')
        ? null
        : rawReason;

    return PrioritySummary(
      totalMclDoctors: _parseInt(json['total_mcl_doctors']) ?? 0,
      prioritizedDoctors: _parseInt(json['prioritized_doctors']) ?? 0,
      pendingDoctors: _parseInt(json['pending_doctors']) ?? 0,
      approvedDoctors: _parseInt(json['approved_doctors']) ?? 0,
      rejectedDoctors: _parseInt(json['rejected_doctors']) ?? 0,
      draftDoctors: _parseInt(json['draft_doctors']) ?? 0,
      unmappedDoctors: _parseInt(json['unmapped_doctors']) ?? 0,
      minRequiredBrands: _parseInt(json['min_required_brands']),
      approvalStatus: normalizedStatus,
      rejectionReason: parsedReason,
      submittedAt: json['submitted_at']?.toString(),
      approvedAt: json['approved_at']?.toString(),
    );
  }
}

class PriorityEmployeeInfo {
  final int employeeId;
  final String employeeName;
  final String positionCode;
  final String headQtr;
  final String division;

  PriorityEmployeeInfo({
    this.employeeId = 0,
    this.employeeName = '',
    this.positionCode = '',
    this.headQtr = '',
    this.division = '',
  });

  factory PriorityEmployeeInfo.fromJson(Map<String, dynamic> json) {
    return PriorityEmployeeInfo(
      employeeId: _parseInt(json['employee_id']) ?? 0,
      employeeName: (json['employee_name'] ?? '').toString(),
      positionCode: (json['position_code'] ?? '').toString(),
      headQtr: (json['head_qtr'] ?? '').toString(),
      division: (json['division'] ?? '').toString(),
    );
  }
}

class PathfinderPdfStatus {
  final bool isPathfinderApproved;
  final bool canExportPdf;
  final String listStatusLabel;
  final int mappedDoctorsCount;
  final int mappedBrandsCount;
  final int totalMappingsCount;
  final String? approvedAt;
  final String? pathfinderPdfUrl;

  const PathfinderPdfStatus({
    required this.isPathfinderApproved,
    required this.canExportPdf,
    required this.listStatusLabel,
    required this.mappedDoctorsCount,
    required this.mappedBrandsCount,
    required this.totalMappingsCount,
    this.approvedAt,
    this.pathfinderPdfUrl,
  });

  factory PathfinderPdfStatus.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : json;

    return PathfinderPdfStatus(
      isPathfinderApproved: _parseBool(data['is_pathfinder_approved']),
      canExportPdf: _parseBool(data['can_export_pdf']),
      listStatusLabel: (data['list_status_label'] ?? '').toString().trim(),
      mappedDoctorsCount: _parseInt(data['mapped_doctors_count']) ?? 0,
      mappedBrandsCount: _parseInt(data['mapped_brands_count']) ?? 0,
      totalMappingsCount: _parseInt(data['total_mappings_count']) ?? 0,
      approvedAt: _parseNullableString(data['approved_at']),
      pathfinderPdfUrl: _parseNullableString(data['pathfinder_pdf_url']),
    );
  }
}
