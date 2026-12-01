import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/app_colors.dart';

/// Reusable subordinate selector trigger button used across forms and filters.
class SubordinatePickerField extends StatelessWidget {
  final String label;
  final bool hasSelection;
  final VoidCallback onTap;
  final Color primaryColor;
  final bool onDarkBackground;
  final IconData leadingIcon;
  final IconData trailingIcon;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final List<BoxShadow>? boxShadow;

  const SubordinatePickerField({
    super.key,
    required this.label,
    required this.onTap,
    this.hasSelection = false,
    this.primaryColor = AppColors.primary,
    this.onDarkBackground = false,
    this.leadingIcon = Icons.person_search,
    this.trailingIcon = Icons.keyboard_arrow_down,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    this.fontSize = 14,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final Color effectiveBg = backgroundColor ??
        (onDarkBackground
            ? Colors.white.withValues(alpha: 0.15)
            : Colors.white);
    final Color effectiveBorder = borderColor ??
        (onDarkBackground ? Colors.white24 : Colors.grey.shade300);
    final Color iconColor =
        onDarkBackground ? Colors.white : primaryColor;
    final Color textColor = onDarkBackground
        ? (hasSelection ? Colors.white : Colors.white70)
        : (hasSelection ? Colors.black87 : Colors.grey.shade600);
    final Color trailingColor =
        onDarkBackground ? Colors.white70 : Colors.grey.shade600;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: effectiveBg,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: effectiveBorder),
          boxShadow: boxShadow,
        ),
        child: Row(
          children: [
            Icon(leadingIcon, color: iconColor, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: fontSize,
                  fontWeight:
                      hasSelection ? FontWeight.w600 : FontWeight.normal,
                  color: textColor,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(trailingIcon, color: trailingColor, size: 20),
          ],
        ),
      ),
    );
  }
}

/// Reusable searchable subordinate bottom sheet based on Zforce_adv Route Wise
/// Tour Plan UI. Supports Map records as well as strongly typed team objects.
class SubordinateSearchSheet<T> extends StatefulWidget {
  final List<T> items;
  final String Function(T item) nameOf;
  final String? Function(T item)? subtitleOf;
  final String Function(T item)? searchTokensOf;
  final String? Function(T item)? imageUrlOf;
  final bool Function(T item)? isSelected;
  final void Function(T? item) onSelect;
  final bool Function(T item)? hasPlanOf;
  final String Function(T item)? statusLabelOf;

  final String title;
  final String? headerSubtitle;
  final String searchHint;
  final String emptyText;

  final Color primaryColor;
  final Color approvedColor;
  final Color pendingColor;
  final Color rejectedColor;

  final bool includeTopOption;
  final String topOptionTitle;
  final String topOptionSubtitle;
  final bool isTopOptionSelected;
  final VoidCallback? onSelectTopOption;
  final List<String> topOptionExtraSearchTerms;

  const SubordinateSearchSheet({
    super.key,
    required this.items,
    required this.nameOf,
    required this.onSelect,
    this.subtitleOf,
    this.searchTokensOf,
    this.imageUrlOf,
    this.isSelected,
    this.hasPlanOf,
    this.statusLabelOf,
    this.title = 'Select Team Member',
    this.headerSubtitle,
    this.searchHint = 'Search team member, designation, HQ...',
    this.emptyText = 'No team members found',
    this.primaryColor = AppColors.primary,
    this.approvedColor = const Color(0xFF66BB6A),
    this.pendingColor = const Color(0xFFFFA726),
    this.rejectedColor = const Color(0xFFEF5350),
    this.includeTopOption = false,
    this.topOptionTitle = 'Myself',
    this.topOptionSubtitle = 'My Territory',
    this.isTopOptionSelected = false,
    this.onSelectTopOption,
    this.topOptionExtraSearchTerms = const [
      'myself',
      'self',
      'my territory',
      'my own plan',
    ],
  });

  static Future<void> show<T>(
    BuildContext context, {
    required List<T> items,
    required String Function(T item) nameOf,
    required void Function(T? item) onSelect,
    String? Function(T item)? subtitleOf,
    String Function(T item)? searchTokensOf,
    String? Function(T item)? imageUrlOf,
    bool Function(T item)? isSelected,
    bool Function(T item)? hasPlanOf,
    String Function(T item)? statusLabelOf,
    String title = 'Select Team Member',
    String? headerSubtitle,
    String searchHint = 'Search team member, designation, HQ...',
    String emptyText = 'No team members found',
    Color primaryColor = AppColors.primary,
    Color approvedColor = const Color(0xFF66BB6A),
    Color pendingColor = const Color(0xFFFFA726),
    Color rejectedColor = const Color(0xFFEF5350),
    bool includeTopOption = false,
    String topOptionTitle = 'Myself',
    String topOptionSubtitle = 'My Territory',
    bool isTopOptionSelected = false,
    VoidCallback? onSelectTopOption,
    List<String> topOptionExtraSearchTerms = const [
      'myself',
      'self',
      'my territory',
      'my own plan',
    ],
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SubordinateSearchSheet<T>(
        items: items,
        nameOf: nameOf,
        subtitleOf: subtitleOf,
        searchTokensOf: searchTokensOf,
        imageUrlOf: imageUrlOf,
        isSelected: isSelected,
        onSelect: onSelect,
        hasPlanOf: hasPlanOf,
        statusLabelOf: statusLabelOf,
        title: title,
        headerSubtitle: headerSubtitle,
        searchHint: searchHint,
        emptyText: emptyText,
        primaryColor: primaryColor,
        approvedColor: approvedColor,
        pendingColor: pendingColor,
        rejectedColor: rejectedColor,
        includeTopOption: includeTopOption,
        topOptionTitle: topOptionTitle,
        topOptionSubtitle: topOptionSubtitle,
        isTopOptionSelected: isTopOptionSelected,
        onSelectTopOption: onSelectTopOption,
        topOptionExtraSearchTerms: topOptionExtraSearchTerms,
      ),
    );
  }

  static String extractName(dynamic item, {String fallback = 'Unknown'}) {
    if (item is Map) {
      final raw = item['name'] ??
          item['full_name'] ??
          item['employee_name'] ??
          item['emp_name'];
      final text = raw?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  static String extractSubtitle(
    dynamic item, {
    String fallback = 'Team Member',
  }) {
    if (item is Map) {
      final desig = (item['designation'] ?? '').toString().trim();
      final hq =
          (item['head_qtr'] ?? item['hq'] ?? item['head_quarter'] ?? '')
              .toString()
              .trim();
      final parts = [desig, hq].where((s) => s.isNotEmpty).toList();
      if (parts.isNotEmpty) return parts.join(' • ');
    }
    return fallback;
  }

  static String extractSearchTokens(dynamic item) {
    if (item is Map) {
      return [
        item['name'],
        item['full_name'],
        item['employee_name'],
        item['emp_name'],
        item['designation'],
        item['head_qtr'],
        item['hq'],
        item['head_quarter'],
        item['employee_code'],
        item['emp_code'],
      ]
          .where((v) => v != null)
          .map((v) => v.toString().trim())
          .where((s) => s.isNotEmpty)
          .join(' ');
    }
    return item?.toString() ?? '';
  }

  static String? extractPhoto(dynamic item) {
    if (item is Map) {
      final raw = item['photo']?.toString().trim();
      if (raw != null && raw.isNotEmpty && raw.toLowerCase() != 'null') {
        return raw;
      }
    }
    return null;
  }

  static bool extractHasPlan(dynamic item) {
    return item is Map && item['has_plan'] == true;
  }

  static String extractPlanStatus(dynamic item) {
    if (item is Map) {
      return (item['plan_status'] ?? '').toString().trim();
    }
    return '';
  }

  @override
  State<SubordinateSearchSheet<T>> createState() =>
      _SubordinateSearchSheetState<T>();
}

class _SubordinateSearchSheetState<T>
    extends State<SubordinateSearchSheet<T>> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  late List<T> _filteredList;

  @override
  void initState() {
    super.initState();
    _filteredList = List<T>.from(widget.items);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filter(String query) {
    final q = query.trim().toLowerCase();
    setState(() {
      _searchQuery = query;
      if (q.isEmpty) {
        _filteredList = List<T>.from(widget.items);
      } else {
        _filteredList = widget.items.where((item) {
          final name = widget.nameOf(item).toLowerCase();
          final subtitle = (widget.subtitleOf?.call(item) ?? '').toLowerCase();
          final tokens = (widget.searchTokensOf?.call(item) ?? '').toLowerCase();
          return name.contains(q) || subtitle.contains(q) || tokens.contains(q);
        }).toList();
      }
    });
  }

  bool get _showTopOption {
    if (!widget.includeTopOption) return false;
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (widget.topOptionTitle.toLowerCase().contains(q) ||
        widget.topOptionSubtitle.toLowerCase().contains(q)) {
      return true;
    }
    return widget.topOptionExtraSearchTerms
        .any((term) => term.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final bool topVisible = _showTopOption;
    final int totalCount = _filteredList.length + (topVisible ? 1 : 0);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.78,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Header & Drag Handle (Zforce_adv Route Wise Tour Plan UI)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.grey.shade200),
                ),
              ),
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
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            if (widget.headerSubtitle != null &&
                                widget.headerSubtitle!.isNotEmpty)
                              Text(
                                widget.headerSubtitle!,
                                style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Search Bar
                  TextField(
                    controller: _searchController,
                    onChanged: _filter,
                    decoration: InputDecoration(
                      hintText: widget.searchHint,
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 13,
                        color: Colors.grey.shade500,
                      ),
                      prefixIcon: Icon(Icons.search, color: widget.primaryColor),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              color: Colors.grey.shade600,
                              onPressed: () {
                                _searchController.clear();
                                _filter('');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 0,
                        horizontal: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // List View
            Expanded(
              child: totalCount == 0
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_search_outlined,
                            size: 46,
                            color: Colors.grey.shade300,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.emptyText,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      itemCount: totalCount,
                      itemBuilder: (context, index) {
                        if (topVisible && index == 0) {
                          return _buildTile(
                            name: widget.topOptionTitle,
                            subtitle: widget.topOptionSubtitle,
                            isSelected: widget.isTopOptionSelected,
                            isTopOption: true,
                            hasPlan: false,
                            onTap: () {
                              Navigator.pop(context);
                              if (widget.onSelectTopOption != null) {
                                widget.onSelectTopOption!();
                              } else {
                                widget.onSelect(null);
                              }
                            },
                          );
                        }

                        final itemIndex = topVisible ? index - 1 : index;
                        final item = _filteredList[itemIndex];
                        final name = widget.nameOf(item);
                        final subtitle =
                            widget.subtitleOf?.call(item) ?? 'Team Member';
                        final imageUrl = widget.imageUrlOf?.call(item);
                        final selected = widget.isSelected?.call(item) ?? false;
                        final hasPlan = widget.hasPlanOf?.call(item) ?? false;
                        final statusLabel =
                            widget.statusLabelOf?.call(item) ?? '';

                        return _buildTile(
                          name: name,
                          subtitle: subtitle,
                          imageUrl: imageUrl,
                          isSelected: selected,
                          hasPlan: hasPlan,
                          statusLabel: statusLabel,
                          onTap: () {
                            Navigator.pop(context);
                            widget.onSelect(item);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTile({
    required String name,
    required String subtitle,
    String? imageUrl,
    required bool isSelected,
    bool isTopOption = false,
    required bool hasPlan,
    String statusLabel = '',
    required VoidCallback onTap,
  }) {
    Color statusColor = Colors.grey;
    final statusLower = statusLabel.toLowerCase();
    if (statusLower == 'approved') statusColor = widget.approvedColor;
    if (statusLower == 'pending' || statusLower == 'submitted') {
      statusColor = widget.pendingColor;
    }
    if (statusLower == 'rejected') statusColor = widget.rejectedColor;

    final String? validUrl =
        (imageUrl != null && imageUrl.trim().isNotEmpty && imageUrl.trim().toLowerCase() != 'null')
            ? imageUrl.trim()
            : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? widget.primaryColor.withValues(alpha: 0.06)
            : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? widget.primaryColor : Colors.grey.shade200,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Stack(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: isTopOption
                  ? widget.primaryColor.withValues(alpha: 0.12)
                  : Colors.grey.shade100,
              backgroundImage: validUrl != null ? NetworkImage(validUrl) : null,
              onBackgroundImageError:
                  validUrl != null ? (_, _) {} : null,
              child: validUrl == null
                  ? Icon(
                      isTopOption ? Icons.person_pin_circle : Icons.person,
                      color: isTopOption
                          ? widget.primaryColor
                          : Colors.grey.shade500,
                    )
                  : null,
            ),
            if (hasPlan)
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle,
                    size: 15,
                    color: statusColor,
                  ),
                ),
              ),
          ],
        ),
        title: Text(
          name,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
            color: isSelected ? widget.primaryColor : Colors.black87,
          ),
        ),
        subtitle: subtitle.isNotEmpty
            ? Text(
                subtitle,
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  color: Colors.grey.shade600,
                ),
              )
            : null,
        trailing: hasPlan && statusLabel.isNotEmpty
            ? Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              )
            : (isSelected
                ? Icon(Icons.check_circle, color: widget.primaryColor, size: 22)
                : null),
      ),
    );
  }
}
