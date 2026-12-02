import 'dart:convert';

double expenseNumber(dynamic value) =>
    double.tryParse(value?.toString() ?? '') ?? 0;

bool expenseFlag(dynamic value) => value == true || value == 1 || value == '1';

/// Monthly-summary responses use a nested summary; older responses were flat.
/// Rejection makes a previously submitted month editable again.
({bool isRejected, bool isSubmitted}) expenseMonthState(
  Map<String, dynamic> response,
) {
  final nested = response['summary'];
  final summary = nested is Map ? nested : response;
  final status =
      (summary['approval_status'] ?? response['approval_status'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
  final rejected = status == 'rejected';
  final submitted =
      !rejected &&
      (status == 'submitted' ||
          status == 'approved' ||
          expenseFlag(
            summary['is_already_submitted'] ?? response['is_already_submitted'],
          ));
  return (isRejected: rejected, isSubmitted: submitted);
}

double expenseAccommodation(Map<String, dynamic> expense) {
  if (!expenseFlag(expense['accommodation_claimed'])) return 0;
  return expenseNumber(expense['accommodation']);
}

/// Saved totals take priority, including a legitimate zero after review.
/// Legacy records without a total use their separate saved components.
double expenseTotal(Map<String, dynamic> expense) {
  final saved = double.tryParse(expense['total_amount']?.toString() ?? '');
  if (saved != null && saved.isFinite) return saved;
  return expenseComponentTotal(expense);
}

/// Summary cards, submission totals and PDFs use the separate saved amounts.
/// Some backend totals omit pocket/refreshment, so they cannot replace this sum.
double expenseComponentTotal(Map<String, dynamic> expense) {
  return [
        'da_amount',
        'ta_amount',
        'other_amount',
        'pocket_allowance',
        'refreshment_allowance',
        'food_allowance',
        'hotel_amount',
        'meal_amount',
      ].fold<double>(0, (total, key) => total + expenseNumber(expense[key])) +
      expenseAccommodation(expense);
}

/// Null means the saved list is unknown, so an edit must not accidentally
/// submit an empty replacement list. An explicit [] is known.
List<String>? expenseAttachmentPaths(dynamic value) {
  if (value == null) return null;
  dynamic decoded = value;
  if (value is String) {
    final text = value.trim();
    if (text.isEmpty || text == 'null') return null;
    if (text.startsWith('[')) {
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        return null;
      }
    } else {
      decoded = [text];
    }
  }
  if (decoded is! List || decoded.any((item) => item is! String)) return null;
  return decoded
      .map(
        (item) =>
            (item as String).replaceAll(r'\/', '/').replaceAll('"', '').trim(),
      )
      .where((item) => item.isNotEmpty)
      .toList();
}

/// Keep Aurobindo's explicit HQ, with zforce's is_hq/hq fallback.
/// Only self/empty destination HQ markers are excluded; real routes survive.
Map<String, dynamic> expenseTaRoutes(Map<String, dynamic> body) {
  final raw = body['data'];
  final rows = raw is List
      ? raw
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList()
      : <Map<String, dynamic>>[];
  String? hq = body['hq_location']?.toString().trim();
  if (hq == null || hq.isEmpty) {
    hq = null;
    final hqRows = rows.where((row) => expenseFlag(row['is_hq'])).toList();
    for (final row in hqRows) {
      final from = row['from_town_code']?.toString().trim() ?? '';
      final candidate = row['hq']?.toString().trim() ?? '';
      if (from.isNotEmpty &&
          candidate.isNotEmpty &&
          from.toUpperCase() == candidate.toUpperCase()) {
        hq = from;
        break;
      }
    }
    if (hq == null && hqRows.isNotEmpty) {
      final candidate = hqRows.first['hq']?.toString().trim();
      if (candidate?.isNotEmpty == true) hq = candidate;
    }
  }
  return {
    'routes': rows.where((row) {
      if (!expenseFlag(row['is_hq'])) return true;
      final from = row['from_town_code']?.toString().trim().toUpperCase() ?? '';
      final to = row['to_town_code']?.toString().trim().toUpperCase() ?? '';
      return to.isNotEmpty && from != to;
    }).toList(),
    'hq_location': hq,
    'has_own_policy': expenseFlag(body['has_own_policy']),
    'subordinate_locations': List<String>.from(
      body['subordinate_locations'] ?? [],
    ),
    'allow_da_selection': body['allow_da_selection'],
    'da_hq': body['da_hq'],
    'da_ex_hq': body['da_ex_hq'],
    'da_ex': body['da_ex'],
    'da_os': body['da_os'],
    'da_ex_os': body['da_ex_os'],
  };
}
