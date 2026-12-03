import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/unlock_request_models.dart';
import '../../data/services/api_service.dart';


class UnlockUiHelpers {
  static String formatDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '—';
    try {
      final dt = DateTime.parse(raw.trim());
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return raw;
    }
  }

  static String formatDateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '—';
    final text = raw.trim();
    try {
      final dt = DateTime.parse(text);
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    } catch (_) {
      try {
        final dt = DateFormat('yyyy-MM-dd HH:mm:ss').parse(text);
        return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
      } catch (_) {
        return text;
      }
    }
  }

  static String? formatPeriod(int? month, int? year) {
    if (month == null || year == null || month < 1 || month > 12) return null;
    return DateFormat('MMM yyyy').format(DateTime(year, month));
  }

  static IconData iconForCode(String code) {
    switch (code.toUpperCase()) {
      case 'TAB':
        return Icons.tablet_android_outlined;
      case 'WEB':
        return Icons.language_outlined;
      case 'BRAND_PATHFINDER':
        return Icons.medication_outlined;
      case 'EXPENSE':
      case 'EXP':
        return Icons.receipt_long_outlined;
      case 'MCL':
        return Icons.person_search_outlined;
      default:
        return Icons.lock_open_outlined;
    }
  }

  static Color statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'APPROVED':
      case 'APPROVE':
      case 'UNLOCK':
      case 'UNLOCKED':
        return Colors.green.shade700;
      case 'REJECTED':
      case 'REJECT':
        return Colors.red.shade700;
      case 'CANCELLED':
        return Colors.grey.shade700;
      case 'PENDING':
      case 'RAISE':
      default:
        return Colors.orange.shade800;
    }
  }
}

class UnlockStatusBannerCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;

  const UnlockStatusBannerCard({
    super.key,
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
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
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
                    color: color.withValues(alpha: 0.95),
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
                ?subtitleWidget,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class UnlockStatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const UnlockStatusBadge({
    super.key,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class UnlockRequestDetailsSheet extends StatefulWidget {
  final int requestId;
  final ApiService api;
  final bool isManagerView;
  final Future<bool> Function(UnlockRequestItem item, String action)? onAction;

  const UnlockRequestDetailsSheet({
    super.key,
    required this.requestId,
    required this.api,
    this.isManagerView = false,
    this.onAction,
  });

  @override
  State<UnlockRequestDetailsSheet> createState() =>
      _UnlockRequestDetailsSheetState();
}

class _UnlockRequestDetailsSheetState extends State<UnlockRequestDetailsSheet> {
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;
  UnlockRequestItem? _item;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final item = await widget.api.fetchUnlockRequestDetails(id: widget.requestId);
      if (!mounted) return;
      setState(() {
        _item = item;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _triggerAction(String action) async {
    final item = _item;
    final handler = widget.onAction;
    if (item == null || handler == null || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    final completed = await handler(item, action);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (completed) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF4F6F9),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    UnlockUiHelpers.iconForCode(_item?.requestTypeCode ?? ''),
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _item?.requestTypeName ?? 'Request Details',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.black87,
                        ),
                      ),
                      Text(
                        'Request #${widget.requestId}',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_item != null)
                  UnlockStatusBadge(
                    label: _item!.status,
                    color: UnlockUiHelpers.statusColor(_item!.status),
                  ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: _isLoading
                ? const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.primary),
                    ),
                  )
                : _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.error_outline,
                                size: 40, color: Colors.red.shade400),
                            const SizedBox(height: 10),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(fontSize: 13),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: _loadDetails,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Retry'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      )
                    : _buildDetailsBody(_item!),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsBody(UnlockRequestItem item) {
    final periodLabel =
        UnlockUiHelpers.formatPeriod(item.periodMonth, item.periodYear);
    final empLabel = [
      if (item.employeeName != null) item.employeeName!,
      if (item.employeeCode != null) '(${item.employeeCode!})',
    ].join(' ').trim();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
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
                if (empLabel.isNotEmpty)
                  _detailRow('Employee', empLabel),
                _detailRow('Module', item.requestTypeName),
                if (periodLabel != null) _detailRow('Period', periodLabel),
                if (item.fromDate != null)
                  _detailRow(
                    'Date Range',
                    item.toDate != null
                        ? '${UnlockUiHelpers.formatDate(item.fromDate)} - ${UnlockUiHelpers.formatDate(item.toDate)}'
                        : UnlockUiHelpers.formatDate(item.fromDate),
                  ),
                _detailRow(
                  'Requested At',
                  UnlockUiHelpers.formatDateTime(item.requestedAt),
                ),
                if (item.approverName != null)
                  _detailRow('Approver', item.approverName!),
                if (item.actionAt != null)
                  _detailRow(
                    'Action At',
                    UnlockUiHelpers.formatDateTime(item.actionAt),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Reason',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.reason.isEmpty ? '—' : item.reason,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: Colors.black87,
                    height: 1.4,
                  ),
                ),
                if (item.remarks != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Remarks',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.remarks!,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: Colors.black87,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (item.histories.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Activity Timeline',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: item.histories.map((h) {
                  final color = UnlockUiHelpers.statusColor(h.action);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    h.action,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
                                  ),
                                  Text(
                                    UnlockUiHelpers.formatDateTime(h.actionAt),
                                    style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                              if (h.actionByName != null)
                                Text(
                                  'By ${h.actionByName!}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              if (h.remarks != null)
                                Text(
                                  h.remarks!,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.black87,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          if (widget.isManagerView && item.isPending && widget.onAction != null) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        _isSubmitting ? null : () => _triggerAction('REJECTED'),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade400),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed:
                        _isSubmitting ? null : () => _triggerAction('APPROVED'),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Approve'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
