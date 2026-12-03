// Models for the centralized `/api/unlock-requests/*` endpoints.

class UnlockApiException implements Exception {
  final int? statusCode;
  final String message;

  const UnlockApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

int? _parseNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim());
}

int _parseInt(dynamic value, [int fallback = 0]) =>
    _parseNullableInt(value) ?? fallback;

bool _parseBool(dynamic value, [bool fallback = false]) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is num) return value != 0;
  final str = value.toString().trim().toLowerCase();
  if (str == 'true' || str == '1' || str == 'yes') return true;
  if (str == 'false' || str == '0' || str == 'no') return false;
  return fallback;
}

Map<String, dynamic>? _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

String? _nonEmptyString(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

class UnlockRequestType {
  final int id;
  final String code;
  final String name;
  final String description;
  final bool requiresDateRange;
  final bool requiresPeriod;
  final bool isActive;
  final int sortOrder;

  const UnlockRequestType({
    required this.id,
    required this.code,
    required this.name,
    this.description = '',
    this.requiresDateRange = false,
    this.requiresPeriod = false,
    this.isActive = true,
    this.sortOrder = 0,
  });

  factory UnlockRequestType.fromJson(Map<String, dynamic> json) {
    final code = (_nonEmptyString(json['code']) ?? '').toUpperCase();
    return UnlockRequestType(
      id: _parseInt(json['id']),
      code: code,
      name: _nonEmptyString(json['name']) ?? code,
      description: _nonEmptyString(json['description']) ?? '',
      requiresDateRange: _parseBool(json['requires_date_range']),
      requiresPeriod: _parseBool(json['requires_period']),
      isActive: _parseBool(json['is_active'], true),
      sortOrder: _parseInt(json['sort_order']),
    );
  }
}

class UnlockHistoryEntry {
  final int id;
  final int? unlockRequestId;
  final String requestTypeCode;
  final String requestTypeName;
  final String action;
  final int? periodMonth;
  final int? periodYear;
  final String? fromDate;
  final String? toDate;
  final String? remarks;
  final String? actionAt;
  final String? actionByName;

  const UnlockHistoryEntry({
    required this.id,
    this.unlockRequestId,
    required this.requestTypeCode,
    required this.requestTypeName,
    required this.action,
    this.periodMonth,
    this.periodYear,
    this.fromDate,
    this.toDate,
    this.remarks,
    this.actionAt,
    this.actionByName,
  });

  factory UnlockHistoryEntry.fromJson(Map<String, dynamic> json) {
    final typeMap = _asMap(json['request_type']);
    final actionByMap = _asMap(json['action_by']);

    final code = (_nonEmptyString(json['request_type_code']) ??
            _nonEmptyString(typeMap?['code']) ??
            _nonEmptyString(json['request_type']) ??
            '')
        .toUpperCase();
    final name = _nonEmptyString(json['request_type_name']) ??
        _nonEmptyString(typeMap?['name']) ??
        code;

    final actorFirst = _nonEmptyString(actionByMap?['first_name']);
    final actorLast = _nonEmptyString(actionByMap?['last_name']);
    final actorFromParts =
        [actorFirst, actorLast].whereType<String>().join(' ').trim();

    return UnlockHistoryEntry(
      id: _parseInt(json['id']),
      unlockRequestId: _parseNullableInt(json['unlock_request_id']),
      requestTypeCode: code,
      requestTypeName: name,
      action: (_nonEmptyString(json['action']) ?? 'INFO').toUpperCase(),
      periodMonth: _parseNullableInt(json['period_month'] ?? json['month']),
      periodYear: _parseNullableInt(json['period_year'] ?? json['year']),
      fromDate: _nonEmptyString(json['from_date']),
      toDate: _nonEmptyString(json['to_date']),
      remarks: _nonEmptyString(json['remarks'] ?? json['comment']),
      actionAt: _nonEmptyString(json['action_at'] ?? json['created_at']),
      actionByName: _nonEmptyString(json['action_by_name']) ??
          _nonEmptyString(actionByMap?['name']) ??
          (actorFromParts.isEmpty ? null : actorFromParts),
    );
  }
}

class UnlockRequestItem {
  final int id;
  final String requestTypeCode;
  final String requestTypeName;
  final String status;
  final String reason;
  final String? requestedAt;
  final int? employeeId;
  final String? employeeCode;
  final String? employeeName;
  final String? approverName;
  final int? periodMonth;
  final int? periodYear;
  final String? fromDate;
  final String? toDate;
  final String? remarks;
  final String? actionAt;
  final Map<String, dynamic>? metadata;
  final List<UnlockHistoryEntry> histories;

  const UnlockRequestItem({
    required this.id,
    required this.requestTypeCode,
    required this.requestTypeName,
    required this.status,
    required this.reason,
    this.requestedAt,
    this.employeeId,
    this.employeeCode,
    this.employeeName,
    this.approverName,
    this.periodMonth,
    this.periodYear,
    this.fromDate,
    this.toDate,
    this.remarks,
    this.actionAt,
    this.metadata,
    this.histories = const [],
  });

  bool get isPending => status.toUpperCase() == 'PENDING';

  factory UnlockRequestItem.fromJson(Map<String, dynamic> json) {
    final typeMap = _asMap(json['request_type']);
    final empMap = _asMap(json['employee']);
    final approverMap = _asMap(json['approver']);

    final code = (_nonEmptyString(json['request_type_code']) ??
            _nonEmptyString(typeMap?['code']) ??
            _nonEmptyString(json['request_type']) ??
            '')
        .toUpperCase();
    final name = _nonEmptyString(json['request_type_name']) ??
        _nonEmptyString(typeMap?['name']) ??
        code;

    String? empName = _nonEmptyString(json['employee_name']) ??
        _nonEmptyString(empMap?['name']);
    if (empName == null) {
      final first = _nonEmptyString(
          json['first_name'] ?? empMap?['first_name']);
      final last =
          _nonEmptyString(json['last_name'] ?? empMap?['last_name']);
      final joined = [first, last].whereType<String>().join(' ').trim();
      if (joined.isNotEmpty) empName = joined;
    }

    String? approverName = _nonEmptyString(json['approver_name']) ??
        _nonEmptyString(approverMap?['name']);
    if (approverName == null) {
      final first = _nonEmptyString(approverMap?['first_name']);
      final last = _nonEmptyString(approverMap?['last_name']);
      final joined = [first, last].whereType<String>().join(' ').trim();
      if (joined.isNotEmpty) approverName = joined;
    }

    final rawHistories = json['histories'];
    final histories = rawHistories is List
        ? rawHistories
            .map(_asMap)
            .whereType<Map<String, dynamic>>()
            .map(UnlockHistoryEntry.fromJson)
            .toList()
        : const <UnlockHistoryEntry>[];

    return UnlockRequestItem(
      id: _parseInt(json['id']),
      requestTypeCode: code,
      requestTypeName: name,
      status: (_nonEmptyString(json['status']) ?? 'PENDING').toUpperCase(),
      reason: _nonEmptyString(json['request_reason'] ?? json['reason']) ?? '',
      requestedAt:
          _nonEmptyString(json['requested_at'] ?? json['created_at']),
      employeeId:
          _parseNullableInt(json['employee_id'] ?? empMap?['employee_id'] ?? empMap?['id']),
      employeeCode:
          _nonEmptyString(json['employee_code'] ?? empMap?['employee_code']),
      employeeName: empName,
      approverName: approverName,
      periodMonth: _parseNullableInt(json['period_month'] ?? json['month']),
      periodYear: _parseNullableInt(json['period_year'] ?? json['year']),
      fromDate: _nonEmptyString(json['from_date']),
      toDate: _nonEmptyString(json['to_date']),
      remarks: _nonEmptyString(json['remarks'] ?? json['action_remarks']),
      actionAt: _nonEmptyString(
        json['action_at'] ?? json['approved_at'] ?? json['rejected_at'],
      ),
      metadata: _asMap(json['metadata']),
      histories: histories,
    );
  }
}

class UnlockTypeStatus {
  final UnlockRequestType? type;
  final bool locked;
  final String? approvalStatus;
  final String? submittedAt;
  final bool requested;
  final UnlockRequestItem? pendingRequest;
  final List<UnlockRequestItem> pendingRequests;

  const UnlockTypeStatus({
    this.type,
    required this.locked,
    this.approvalStatus,
    this.submittedAt,
    required this.requested,
    this.pendingRequest,
    this.pendingRequests = const [],
  });

  bool get hasPending => requested || pendingRequest != null || pendingRequests.isNotEmpty;

  UnlockRequestItem? get primaryPendingRequest =>
      pendingRequest ?? (pendingRequests.isNotEmpty ? pendingRequests.first : null);

  factory UnlockTypeStatus.fromJson(Map<String, dynamic> json) {
    final typeMap = _asMap(json['type']);
    final statusMap = _asMap(json['status']);
    final pendingMap = _asMap(json['pending_request']);
    final rawPendingList = json['pending_requests'];

    final pendingList = rawPendingList is List
        ? rawPendingList
            .map(_asMap)
            .whereType<Map<String, dynamic>>()
            .map(UnlockRequestItem.fromJson)
            .toList()
        : const <UnlockRequestItem>[];

    final pendingItem =
        pendingMap != null ? UnlockRequestItem.fromJson(pendingMap) : null;

    return UnlockTypeStatus(
      type: typeMap != null ? UnlockRequestType.fromJson(typeMap) : null,
      locked: _parseBool(statusMap?['locked'] ?? json['locked']),
      approvalStatus: _nonEmptyString(statusMap?['approval_status']),
      submittedAt: _nonEmptyString(statusMap?['submitted_at']),
      requested: _parseBool(json['requested']) ||
          pendingItem != null ||
          pendingList.isNotEmpty,
      pendingRequest: pendingItem,
      pendingRequests: pendingList,
    );
  }
}

class UnlockRequestsListResult {
  final List<UnlockRequestItem> requests;
  final int count;

  const UnlockRequestsListResult({
    required this.requests,
    required this.count,
  });
}

class UnlockHistoryResult {
  final String? employeeName;
  final String? employeeCode;
  final List<UnlockHistoryEntry> history;

  const UnlockHistoryResult({
    this.employeeName,
    this.employeeCode,
    required this.history,
  });
}
