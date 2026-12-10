import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/api_service.dart';

class _ApprovalCategoryDef {
  final String apiCategory;
  final String countKey;
  final String label;
  final IconData icon;

  const _ApprovalCategoryDef({
    required this.apiCategory,
    required this.countKey,
    required this.label,
    required this.icon,
  });
}

class _CategoryPageState {
  List<Map<String, dynamic>> items = [];
  int currentPage = 0;
  int lastPage = 1;
  bool isLoading = false;
  bool isLoadingMore = false;
  bool hasLoaded = false;
  String? error;
}

class NotificationInboxSheet extends StatefulWidget {
  final int employeeId;
  final Color primaryColor;
  final int initialUnreadCount;
  final Map<String, int> pendingCounts;
  final void Function(int newUnreadCount) onUnreadCountChanged;
  final void Function(Map<String, dynamic> approvalRequest) onApprovalTap;

  const NotificationInboxSheet({
    super.key,
    required this.employeeId,
    required this.primaryColor,
    required this.initialUnreadCount,
    required this.pendingCounts,
    required this.onUnreadCountChanged,
    required this.onApprovalTap,
  });

  @override
  State<NotificationInboxSheet> createState() => _NotificationInboxSheetState();
}

class _NotificationInboxSheetState extends State<NotificationInboxSheet>
    with SingleTickerProviderStateMixin {
  static const String _allCategoryKey = 'ALL';

  static const List<_ApprovalCategoryDef> _categories = [
    _ApprovalCategoryDef(
      apiCategory: 'TP',
      countKey: 'tp',
      label: 'Tour Plans',
      icon: Icons.map_outlined,
    ),
    _ApprovalCategoryDef(
      apiCategory: 'DCR',
      countKey: 'dcr',
      label: 'DCR Unlocks',
      icon: Icons.lock_open_outlined,
    ),
    _ApprovalCategoryDef(
      apiCategory: 'EXPENSE',
      countKey: 'expense',
      label: 'Expenses',
      icon: Icons.receipt_long_outlined,
    ),
    _ApprovalCategoryDef(
      apiCategory: 'MCL',
      countKey: 'mcl',
      label: 'MCL Updation',
      icon: Icons.medical_services_outlined,
    ),
    _ApprovalCategoryDef(
      apiCategory: 'CHEMIST_APPROVAL',
      countKey: 'chemist_approval',
      label: 'Chemists',
      icon: Icons.local_pharmacy_outlined,
    ),
    _ApprovalCategoryDef(
      apiCategory: 'BRAND_PATHFINDER',
      countKey: 'brand_pathfinder',
      label: 'Pathfinder',
      icon: Icons.campaign_outlined,
    ),
    _ApprovalCategoryDef(
      apiCategory: 'DOC_SEL',
      countKey: 'doc_sel',
      label: 'Campaigns',
      icon: Icons.medication_outlined,
    ),
    _ApprovalCategoryDef(
      apiCategory: 'BRAND_DR',
      countKey: 'brand_dr',
      label: 'Zorberry Rxn',
      icon: Icons.star_outline_rounded,
    ),
  ];

  static const List<_ApprovalCategoryDef> _filterTabs = [
    _ApprovalCategoryDef(
      apiCategory: _allCategoryKey,
      countKey: 'total',
      label: 'All',
      icon: Icons.apps_rounded,
    ),
    ..._categories,
  ];

  late final TabController _tabController;
  final ScrollController _notifScrollCtrl = ScrollController();
  final ScrollController _approvalScrollCtrl = ScrollController();

  // Notifications state
  final List<Map<String, dynamic>> _notifications = [];
  int _notifCurrentPage = 0;
  int _notifLastPage = 1;
  bool _isLoadingNotifs = false;
  bool _isLoadingMoreNotifs = false;
  bool _isMarkingAllRead = false;
  String? _notifError;
  late int _unreadCount;

  // Category approvals state
  String _selectedCategory = _allCategoryKey;
  final Map<String, _CategoryPageState> _categoryStates = {};
  bool _isLoadingAll = false;
  bool _isLoadingMoreAll = false;
  bool _hasLoadedAll = false;
  String? _allError;

  @override
  void initState() {
    super.initState();
    _unreadCount = widget.initialUnreadCount;
    _selectedCategory = _allCategoryKey;

    for (final cat in _categories) {
      _categoryStates[cat.apiCategory] = _CategoryPageState();
    }

    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);

    _notifScrollCtrl.addListener(_onNotifScroll);
    _approvalScrollCtrl.addListener(_onApprovalScroll);

    // Lazy-load notifications when the Bell sheet opens
    _loadNotifications(page: 1, refresh: true);
  }

  int get _totalPendingCount {
    if (widget.pendingCounts.containsKey('total')) {
      return widget.pendingCounts['total'] ?? 0;
    }
    int sum = 0;
    for (final cat in _categories) {
      sum += widget.pendingCounts[cat.countKey] ?? 0;
    }
    return sum;
  }

  List<_ApprovalCategoryDef> get _activeCategoriesForAll {
    final nonZero = _categories
        .where((c) => (widget.pendingCounts[c.countKey] ?? 0) > 0)
        .toList();
    if (nonZero.isNotEmpty) return nonZero;
    // If summary counts weren't provided, fall back to all categories;
    // if summary explicitly reported total == 0, return empty.
    if (widget.pendingCounts.isEmpty) return _categories;
    return const [];
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _notifScrollCtrl.dispose();
    _approvalScrollCtrl.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    if (_tabController.index == 1) {
      if (_selectedCategory == _allCategoryKey) {
        if (!_hasLoadedAll && !_isLoadingAll) {
          _loadAllApprovals();
        }
      } else {
        final state = _categoryStates[_selectedCategory]!;
        if (!state.hasLoaded && !state.isLoading) {
          _loadCategoryApprovals(_selectedCategory, page: 1, refresh: true);
        }
      }
    }
  }

  void _onNotifScroll() {
    if (!_notifScrollCtrl.hasClients) return;
    final pos = _notifScrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 180 &&
        !_isLoadingNotifs &&
        !_isLoadingMoreNotifs &&
        _notifCurrentPage < _notifLastPage) {
      _loadNotifications(page: _notifCurrentPage + 1);
    }
  }

  void _onApprovalScroll() {
    if (!_approvalScrollCtrl.hasClients) return;
    final pos = _approvalScrollCtrl.position;
    if (pos.pixels < pos.maxScrollExtent - 180) return;

    if (_selectedCategory == _allCategoryKey) {
      if (!_isLoadingAll && !_isLoadingMoreAll) {
        _loadMoreForAll();
      }
      return;
    }

    final state = _categoryStates[_selectedCategory]!;
    if (!state.isLoading &&
        !state.isLoadingMore &&
        state.currentPage < state.lastPage) {
      _loadCategoryApprovals(_selectedCategory, page: state.currentPage + 1);
    }
  }

  Future<void> _loadNotifications({int page = 1, bool refresh = false}) async {
    if (refresh && _isLoadingNotifs) return;
    if (!refresh && _isLoadingMoreNotifs) return;

    setState(() {
      if (refresh || page == 1) {
        _isLoadingNotifs = true;
        _notifError = null;
      } else {
        _isLoadingMoreNotifs = true;
      }
    });

    try {
      final res = await ApiService().fetchNotifications(page: page);
      if (!mounted) return;

      final List<Map<String, dynamic>> fetched =
          List<Map<String, dynamic>>.from(res['notifications'] ?? const []);
      final int currentPage = res['current_page'] as int? ?? page;
      final int lastPage = res['last_page'] as int? ?? currentPage;
      final int? serverUnread = res['unread_notification_count'] as int?;

      setState(() {
        if (refresh || page == 1) {
          _notifications
            ..clear()
            ..addAll(fetched);
        } else {
          _notifications.addAll(fetched);
        }
        _notifCurrentPage = currentPage;
        _notifLastPage = lastPage;
        if (serverUnread != null) {
          _unreadCount = serverUnread;
          widget.onUnreadCountChanged(serverUnread);
        }
        _isLoadingNotifs = false;
        _isLoadingMoreNotifs = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (refresh || page == 1) {
          _notifError = e.toString().replaceFirst('Exception: ', '').trim();
        }
        _isLoadingNotifs = false;
        _isLoadingMoreNotifs = false;
      });
    }
  }

  Future<void> _loadAllApprovals({bool refresh = false}) async {
    if (_isLoadingAll) return;

    final catsToFetch = refresh && _activeCategoriesForAll.isEmpty
        ? _categories
        : _activeCategoriesForAll;

    if (catsToFetch.isEmpty) {
      setState(() {
        _hasLoadedAll = true;
        _isLoadingAll = false;
        _allError = null;
      });
      return;
    }

    final pendingCats = catsToFetch.where((cat) {
      final st = _categoryStates[cat.apiCategory]!;
      return refresh || (!st.hasLoaded && !st.isLoading);
    }).toList();

    if (pendingCats.isEmpty) {
      setState(() {
        _hasLoadedAll = true;
        _allError = null;
      });
      return;
    }

    setState(() {
      _isLoadingAll = true;
      _allError = null;
    });

    await Future.wait(
      pendingCats.map(
        (cat) => _loadCategoryApprovals(
          cat.apiCategory,
          page: 1,
          refresh: refresh,
        ),
      ),
    );

    if (!mounted) return;
    final bool anyItems = _combinedAllItems().isNotEmpty;
    final String? firstError = pendingCats
        .map((c) => _categoryStates[c.apiCategory]!.error)
        .firstWhere((e) => e != null, orElse: () => null);
    final bool allFailed =
        pendingCats.every((c) => _categoryStates[c.apiCategory]!.error != null);

    setState(() {
      _hasLoadedAll = true;
      _isLoadingAll = false;
      _allError = (!anyItems && allFailed) ? firstError : null;
    });
  }

  Future<void> _loadMoreForAll() async {
    final catsWithMore = _categories.where((c) {
      final st = _categoryStates[c.apiCategory]!;
      return st.hasLoaded &&
          !st.isLoading &&
          !st.isLoadingMore &&
          st.currentPage < st.lastPage;
    }).toList();

    if (catsWithMore.isEmpty) return;

    setState(() => _isLoadingMoreAll = true);
    await Future.wait(
      catsWithMore.map(
        (c) => _loadCategoryApprovals(
          c.apiCategory,
          page: _categoryStates[c.apiCategory]!.currentPage + 1,
        ),
      ),
    );
    if (mounted) {
      setState(() => _isLoadingMoreAll = false);
    }
  }

  List<Map<String, dynamic>> _combinedAllItems() {
    final List<Map<String, dynamic>> combined = [];
    for (final cat in _categories) {
      final st = _categoryStates[cat.apiCategory]!;
      for (final raw in st.items) {
        final item = Map<String, dynamic>.from(raw);
        item['category'] ??= cat.apiCategory;
        combined.add(item);
      }
    }
    combined.sort((a, b) {
      final aStr = (a['requested_at'] ?? '').toString();
      final bStr = (b['requested_at'] ?? '').toString();
      return bStr.compareTo(aStr);
    });
    return combined;
  }

  Future<void> _loadCategoryApprovals(
    String category, {
    int page = 1,
    bool refresh = false,
  }) async {
    final state = _categoryStates[category]!;
    if (refresh && state.isLoading) return;
    if (!refresh && state.isLoadingMore) return;

    setState(() {
      if (refresh || page == 1) {
        state.isLoading = true;
        state.error = null;
      } else {
        state.isLoadingMore = true;
      }
    });

    try {
      final res = await ApiService().fetchDcrRequestsByCategory(
        employeeId: widget.employeeId,
        category: category,
        page: page,
        perPage: 20,
      );
      if (!mounted) return;

      final List<Map<String, dynamic>> fetched =
          List<Map<String, dynamic>>.from(res['requests'] ?? const [])
              .map((r) {
                final copy = Map<String, dynamic>.from(r);
                copy['category'] ??= category;
                return copy;
              })
              .toList();
      final pagination = res['pagination'] is Map
          ? Map<String, dynamic>.from(res['pagination'] as Map)
          : const <String, dynamic>{};

      final int currentPage =
          int.tryParse(pagination['current_page']?.toString() ?? '') ?? page;
      final int lastPage =
          int.tryParse(pagination['last_page']?.toString() ?? '') ?? currentPage;

      setState(() {
        if (refresh || page == 1) {
          state.items = fetched;
        } else {
          state.items.addAll(fetched);
        }
        state.currentPage = currentPage;
        state.lastPage = lastPage;
        state.hasLoaded = true;
        state.isLoading = false;
        state.isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (refresh || page == 1) {
          state.error = e.toString().replaceFirst('Exception: ', '').trim();
        }
        state.isLoading = false;
        state.isLoadingMore = false;
      });
    }
  }

  bool _isUnread(Map<String, dynamic> notif) {
    final raw = notif['read_at'];
    return raw == null || raw.toString().trim().isEmpty || raw.toString() == 'null';
  }

  Future<void> _handleNotificationCardTap(Map<String, dynamic> notif) async {
    final bool wasUnread = _isUnread(notif);
    final int? recipientId =
        int.tryParse(notif['recipient_id']?.toString() ?? '');

    if (!wasUnread) {
      // Already read — keep bottom sheet open and tick visible
      return;
    }

    final int prevUnread = _unreadCount;
    final String nowIso = DateTime.now().toIso8601String();

    setState(() {
      notif['read_at'] = nowIso;
      if (_unreadCount > 0) {
        _unreadCount -= 1;
      }
    });
    widget.onUnreadCountChanged(_unreadCount);

    if (recipientId == null || recipientId <= 0) return;

    try {
      final res = await ApiService().markNotificationRead(recipientId);
      if (!mounted) return;
      final rawCount = res['unread_notification_count'];
      final int? updatedCount =
          rawCount != null ? int.tryParse(rawCount.toString()) : null;
      if (updatedCount != null) {
        setState(() => _unreadCount = updatedCount);
        widget.onUnreadCountChanged(updatedCount);
      }
    } catch (e) {
      if (!mounted) return;
      // Revert optimistic read state if API fails
      setState(() {
        notif['read_at'] = null;
        _unreadCount = prevUnread;
      });
      widget.onUnreadCountChanged(prevUnread);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '').trim()),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _handleMarkAllRead() async {
    if (_isMarkingAllRead) return;
    setState(() => _isMarkingAllRead = true);

    try {
      final res = await ApiService().markAllNotificationsRead();
      if (!mounted) return;
      final nowIso = DateTime.now().toIso8601String();
      final int updatedCount = int.tryParse(
            res['unread_notification_count']?.toString() ?? '',
          ) ??
          0;
      setState(() {
        for (final n in _notifications) {
          if (_isUnread(n)) n['read_at'] = nowIso;
        }
        _unreadCount = updatedCount;
        _isMarkingAllRead = false;
      });
      widget.onUnreadCountChanged(updatedCount);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isMarkingAllRead = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '').trim()),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  String _formatDateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw == 'null') return '—';
    try {
      final dt = DateTime.parse(raw.trim()).toLocal();
      return DateFormat('dd MMM yyyy, h:mm a').format(dt);
    } catch (_) {
      try {
        final dt = DateTime.parse(raw.trim());
        return DateFormat('dd MMM yyyy').format(dt);
      } catch (_) {
        return raw;
      }
    }
  }

  String _formatDateOnly(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw == 'null') return '—';
    try {
      final dt = DateTime.parse(raw.trim());
      const months = [
        '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      return '${dt.day} ${months[dt.month]} ${dt.year}';
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasAnyUnread =
        _unreadCount > 0 || _notifications.any(_isUnread);

    return Container(
      height: MediaQuery.of(context).size.height * 0.86,
      decoration: const BoxDecoration(
        color: Color(0xFFF4F6F9),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag handle
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 10, 6),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: widget.primaryColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    color: widget.primaryColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Notifications & Approvals',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.5,
                          color: Colors.black87,
                        ),
                      ),
                      Text(
                        '$_unreadCount unread · $_totalPendingCount pending approvals',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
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
          ),

          // 2-Tab Bar (Notifications | Approvals)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: widget.primaryColor,
                borderRadius: BorderRadius.circular(9),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.grey.shade700,
              labelStyle: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
              tabs: [
                Tab(
                  height: 36,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Notifications'),
                      if (_unreadCount > 0) ...[
                        const SizedBox(width: 6),
                        _tabBadge(_unreadCount),
                      ],
                    ],
                  ),
                ),
                Tab(
                  height: 36,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Approvals'),
                      if (_totalPendingCount > 0) ...[
                        const SizedBox(width: 6),
                        _tabBadge(_totalPendingCount),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 4),

          // Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildNotificationsTab(hasAnyUnread: hasAnyUnread),
                _buildApprovalsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBadge(int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: Colors.red.shade600,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: GoogleFonts.poppins(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Tab 1: Notifications (Paginated + Mark Single/All Read)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildNotificationsTab({required bool hasAnyUnread}) {
    return Column(
      children: [
        if (hasAnyUnread)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$_unreadCount unread',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
                TextButton.icon(
                  onPressed: _isMarkingAllRead ? null : _handleMarkAllRead,
                  style: TextButton.styleFrom(
                    foregroundColor: widget.primaryColor,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: _isMarkingAllRead
                      ? SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: widget.primaryColor,
                          ),
                        )
                      : const Icon(Icons.done_all_rounded, size: 16),
                  label: Text(
                    'Mark all read',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: _isLoadingNotifs && _notifications.isEmpty
              ? Center(
                  child: CircularProgressIndicator(color: widget.primaryColor),
                )
              : _notifError != null && _notifications.isEmpty
                  ? _buildErrorRetry(
                      _notifError!,
                      onRetry: () => _loadNotifications(page: 1, refresh: true),
                    )
                  : _notifications.isEmpty
                      ? _buildEmptyState(
                          icon: Icons.notifications_none_rounded,
                          message: 'No notifications yet',
                        )
                      : RefreshIndicator(
                          color: widget.primaryColor,
                          onRefresh: () =>
                              _loadNotifications(page: 1, refresh: true),
                          child: ListView.separated(
                            controller: _notifScrollCtrl,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: _notifications.length +
                                (_isLoadingMoreNotifs ? 1 : 0),
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              if (index >= _notifications.length) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: widget.primaryColor,
                                    ),
                                  ),
                                );
                              }
                              return _buildNotificationCard(_notifications[index]);
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildNotificationCard(Map<String, dynamic> notif) {
    final bool unread = _isUnread(notif);
    final String title = (notif['title'] ?? 'Notification').toString();
    final String body = (notif['body'] ?? '').toString();
    final String type =
        (notif['type'] ?? notif['target_screen'] ?? '').toString().trim();
    final String? imageUrl = notif['image']?.toString().trim();
    final String timestamp = _formatDateTime(
      (notif['sent_at'] ?? notif['created_at'])?.toString(),
    );

    return Material(
      color: unread ? Colors.white : const Color(0xFFFAFAFC),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _handleNotificationCardTap(notif),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: unread
                  ? widget.primaryColor.withValues(alpha: 0.35)
                  : Colors.grey.shade200,
              width: unread ? 1.3 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 34, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: unread
                                ? widget.primaryColor.withValues(alpha: 0.12)
                                : Colors.grey.shade100,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            unread
                                ? Icons.notifications_active_rounded
                                : Icons.notifications_none_rounded,
                            size: 18,
                            color: unread
                                ? widget.primaryColor
                                : Colors.grey.shade500,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight:
                                      unread ? FontWeight.w700 : FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                              if (body.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  body,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey.shade700,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (imageUrl != null &&
                        imageUrl.isNotEmpty &&
                        imageUrl != 'null' &&
                        imageUrl.startsWith('http')) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          imageUrl,
                          height: 130,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const SizedBox.shrink(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (type.isNotEmpty && type != 'null')
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: widget.primaryColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              type.toUpperCase(),
                              style: GoogleFonts.poppins(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: widget.primaryColor,
                              ),
                            ),
                          )
                        else
                          const SizedBox.shrink(),
                        Text(
                          timestamp,
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: unread
                    ? Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: Colors.red.shade600,
                          shape: BoxShape.circle,
                        ),
                      )
                    : Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF16A34A),
                            width: 1.0,
                          ),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 12,
                          color: Color(0xFF15803D),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Tab 2: Category-Wise Approvals (Lazy-Loaded & Paginated)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildApprovalsTab() {
    final bool isAllSelected = _selectedCategory == _allCategoryKey;
    final _CategoryPageState? activeState =
        isAllSelected ? null : _categoryStates[_selectedCategory];
    final List<Map<String, dynamic>> displayItems =
        isAllSelected ? _combinedAllItems() : activeState!.items;
    final bool isLoading = isAllSelected ? _isLoadingAll : activeState!.isLoading;
    final bool isLoadingMore =
        isAllSelected ? _isLoadingMoreAll : activeState!.isLoadingMore;
    final String? error = isAllSelected ? _allError : activeState!.error;

    return Column(
      children: [
        // Horizontal category tabs with "All" first followed by each category
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            itemCount: _filterTabs.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = _filterTabs[index];
              final bool selected = cat.apiCategory == _selectedCategory;
              final int count = cat.apiCategory == _allCategoryKey
                  ? _totalPendingCount
                  : (widget.pendingCounts[cat.countKey] ?? 0);

              return GestureDetector(
                onTap: () {
                  setState(() => _selectedCategory = cat.apiCategory);
                  if (cat.apiCategory == _allCategoryKey) {
                    if (!_hasLoadedAll && !_isLoadingAll) {
                      _loadAllApprovals();
                    }
                  } else {
                    final st = _categoryStates[cat.apiCategory]!;
                    if (!st.hasLoaded && !st.isLoading) {
                      _loadCategoryApprovals(
                        cat.apiCategory,
                        page: 1,
                        refresh: true,
                      );
                    }
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: selected ? widget.primaryColor : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color:
                          selected ? widget.primaryColor : Colors.grey.shade300,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        cat.icon,
                        size: 14,
                        color: selected ? Colors.white : Colors.grey.shade700,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        cat.label,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: selected ? Colors.white : Colors.grey.shade800,
                        ),
                      ),
                      if (count > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? Colors.white.withValues(alpha: 0.25)
                                : Colors.red.shade50,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$count',
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color:
                                  selected ? Colors.white : Colors.red.shade700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Category approval list
        Expanded(
          child: isLoading && displayItems.isEmpty
              ? Center(
                  child: CircularProgressIndicator(color: widget.primaryColor),
                )
              : error != null && displayItems.isEmpty
                  ? _buildErrorRetry(
                      error,
                      onRetry: () {
                        if (isAllSelected) {
                          _loadAllApprovals(refresh: true);
                        } else {
                          _loadCategoryApprovals(
                            _selectedCategory,
                            page: 1,
                            refresh: true,
                          );
                        }
                      },
                    )
                  : displayItems.isEmpty
                      ? _buildEmptyState(
                          icon: Icons.check_circle_outline_rounded,
                          message: isAllSelected
                              ? 'No pending approvals'
                              : 'No pending approvals in this category',
                        )
                      : RefreshIndicator(
                          color: widget.primaryColor,
                          onRefresh: () => isAllSelected
                              ? _loadAllApprovals(refresh: true)
                              : _loadCategoryApprovals(
                                  _selectedCategory,
                                  page: 1,
                                  refresh: true,
                                ),
                          child: ListView.separated(
                            controller: _approvalScrollCtrl,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount:
                                displayItems.length + (isLoadingMore ? 1 : 0),
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              if (index >= displayItems.length) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: widget.primaryColor,
                                    ),
                                  ),
                                );
                              }
                              final req = Map<String, dynamic>.from(
                                displayItems[index],
                              );
                              if (!isAllSelected) {
                                req['category'] ??= _selectedCategory;
                              }
                              return _buildApprovalCard(req);
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildApprovalCard(Map<String, dynamic> req) {
    final String rawName = (req['first_name'] ?? '').toString().trim();
    final String rawId = (req['employee_id'] ?? '').toString().trim();
    final String employeeName =
        rawName.isNotEmpty ? rawName : (rawId.isNotEmpty ? rawId : 'Unknown');

    final String requestType =
        (req['request_type'] ?? req['category'] ?? _selectedCategory)
            .toString()
            .toUpperCase();
    final String cat =
        (req['category'] ?? _selectedCategory).toString().toUpperCase();

    String typeLabel = 'Approval Request';
    Color typeColor = Colors.grey.shade700;
    Color typeBg = Colors.grey.shade50;
    IconData typeIcon = Icons.notifications_outlined;

    if (cat == 'DCR' || ['ACTION', 'WEB', 'TAB', 'DCR'].contains(requestType)) {
      final isWeb = requestType == 'WEB';
      typeLabel = isWeb ? 'Web DCR Unlock' : 'Tab DCR Unlock';
      typeColor = isWeb ? Colors.orange.shade700 : Colors.blue.shade700;
      typeBg = isWeb ? Colors.orange.shade50 : Colors.blue.shade50;
      typeIcon = isWeb ? Icons.language_outlined : Icons.tablet_android_outlined;
    } else if (cat == 'TP' || ['TP', 'TOUR_PLAN'].contains(requestType)) {
      typeLabel = 'Tour Plan Approval';
      typeColor = Colors.teal.shade700;
      typeBg = Colors.teal.shade50;
      typeIcon = Icons.map_outlined;
    } else if (cat == 'EXP' ||
        cat == 'EXPENSE' ||
        ['EXP', 'EXPENSE'].contains(requestType)) {
      typeLabel = 'Expense Claim';
      typeColor = Colors.green.shade700;
      typeBg = Colors.green.shade50;
      typeIcon = Icons.attach_money;
    } else if (cat == 'MCL' || requestType == 'MCL') {
      typeLabel = 'MCL Updation';
      typeColor = Colors.purple.shade700;
      typeBg = Colors.purple.shade50;
      typeIcon = Icons.medical_services_outlined;
    } else if (cat == 'CHEMIST_APPROVAL' ||
        requestType == 'CHEMIST_APPROVAL') {
      typeLabel = 'Chemist Approval';
      typeColor = Colors.teal.shade700;
      typeBg = Colors.teal.shade50;
      typeIcon = Icons.local_pharmacy_outlined;
    } else if (cat == 'BRAND' ||
        cat == 'BRAND_PATHFINDER' ||
        cat == 'DOC_SEL' ||
        cat == 'BRAND_DR' ||
        ['BRAND', 'BRAND_PATHFINDER', 'BRAND_DR', 'SOBIXO_DR', 'DOC_SEL']
            .contains(requestType)) {
      typeLabel = requestType == 'DOC_SEL'
          ? 'Campaign Selection'
          : requestType == 'BRAND_DR'
              ? 'Zorberry Rxn List'
              : requestType == 'SOBIXO_DR'
                  ? 'SOBIXO Special 3'
                  : 'Brand Pathfinder';
      typeColor = Colors.red.shade700;
      typeBg = Colors.red.shade50;
      typeIcon = Icons.campaign_outlined;
    }

    final String reason = (req['request_reason'] ?? '—').toString();
    final String requestedAt = _formatDateOnly(req['requested_at']?.toString());
    final String rawFrom = (req['from_date'] ?? '').toString().trim();
    final String rawTo = (req['to_date'] ?? '').toString().trim();
    final String? fromDate =
        rawFrom.isNotEmpty && rawFrom != 'null' ? _formatDateOnly(rawFrom) : null;
    final String? toDate =
        rawTo.isNotEmpty && rawTo != 'null' ? _formatDateOnly(rawTo) : null;

    return GestureDetector(
      onTap: () {
        Navigator.pop(context);
        widget.onApprovalTap(req);
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: widget.primaryColor.withValues(alpha: 0.04),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: widget.primaryColor.withValues(alpha: 0.12),
                    child: Text(
                      employeeName.isNotEmpty
                          ? employeeName[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        color: widget.primaryColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      employeeName,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: widget.primaryColor,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: typeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(typeIcon, size: 12, color: typeColor),
                        const SizedBox(width: 4),
                        Text(
                          requestType,
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: typeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.grey.shade400,
                    size: 22,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    typeLabel,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _infoRow(
                    Icons.comment_outlined,
                    'Requested Reason',
                    reason,
                    Colors.grey.shade700,
                  ),
                  if (fromDate != null) ...[
                    const SizedBox(height: 8),
                    _infoRow(
                      Icons.calendar_today_outlined,
                      'From Date',
                      fromDate,
                      Colors.grey.shade700,
                    ),
                  ],
                  if (toDate != null) ...[
                    const SizedBox(height: 8),
                    _infoRow(
                      Icons.event_outlined,
                      'To Date',
                      toDate,
                      Colors.grey.shade700,
                    ),
                  ],
                  const SizedBox(height: 8),
                  _infoRow(
                    Icons.access_time_outlined,
                    'Requested At',
                    requestedAt,
                    Colors.grey.shade500,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value, Color valueColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: Colors.grey.shade400),
        const SizedBox(width: 8),
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: Colors.grey.shade500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState({required IconData icon, required String message}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: Colors.grey.shade500,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorRetry(String error, {required VoidCallback onRetry}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 42, color: Colors.red.shade400),
            const SizedBox(height: 10),
            Text(
              error,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.primaryColor,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(
                'Retry',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
