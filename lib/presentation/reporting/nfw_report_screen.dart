import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/api_service.dart';

// ==========================================
// 1. MAIN SCREEN: LIST OF REPORTS
// ==========================================
class NfwReportScreen extends StatefulWidget {
  const NfwReportScreen({super.key});

  @override
  State<NfwReportScreen> createState() => _NfwReportScreenState();
}

class _NfwReportScreenState extends State<NfwReportScreen> {
  List<dynamic> _reports = [];
  bool _isLoading = true;
  final ApiService _api = ApiService();

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  // Fetch data from API
  Future<void> _fetchHistory() async {
    setState(() => _isLoading = true);
    try {
      final data = await _api.getNfwHistory();
      setState(() => _reports = data);
    } catch (e) {
      debugPrint("Error fetching NFW history: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToAddScreen() async {
    // Wait for result from Add Screen
    final bool? result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddNfwReportScreen()),
    );

    // If report was submitted successfully (returned true), refresh list
    if (result == true) {
      _fetchHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FD),
      appBar: AppBar(
        title: Text(
          "Non-Field Work",
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        backgroundColor: const Color(0xFF4A148C),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _reports.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.history_toggle_off,
                    size: 60,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "No reports found",
                    style: GoogleFonts.poppins(color: Colors.grey),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _reports.length,
              itemBuilder: (context, index) {
                final item = _reports[index];
                return _buildReportCard(item);
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _navigateToAddScreen,
        backgroundColor: const Color(0xFF4A148C),
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          "NEW REPORT",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildReportCard(dynamic item) {
    // Parse Date safely
    DateTime date = DateTime.now();
    try {
      date = DateTime.parse(item['report_date'] ?? item['visit_time']);
    } catch (e) {
      /* ignore */
    }

    final String locationDisplay = item['location']?.toString() ??
        item['area_name']?.toString() ??
        (item['area'] is Map ? item['area']['name']?.toString() : null) ??
        "No Location";

    return Card(
      elevation: 0,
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
            // Date Box
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF4A148C).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Text(
                    DateFormat('dd').format(date),
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF4A148C),
                    ),
                  ),
                  Text(
                    DateFormat('MMM').format(date).toUpperCase(),
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF4A148C),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),

            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['activity'] ??
                        item['doctor_name'] ??
                        "Activity", // Handle varied API keys
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          locationDisplay,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (item['remarks'] != null &&
                      item['remarks'].toString().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      item['remarks'],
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

            // Status Icon (Optional)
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

// ==========================================
// 2. ADD FORM SCREEN
// ==========================================
class AddNfwReportScreen extends StatefulWidget {
  const AddNfwReportScreen({super.key});

  @override
  State<AddNfwReportScreen> createState() => _AddNfwReportScreenState();
}

class _AddNfwReportScreenState extends State<AddNfwReportScreen> {
  static const Color _primaryColor = Color(0xFF4A148C);

  final _remarksController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  String? _selectedActivity;
  bool _isLoading = false;

  List<dynamic> _subordinates = [];
  bool _isLoadingSubordinates = false;
  dynamic _selectedRouteOwner;

  List<Map<String, dynamic>> _areas = [];
  bool _isLoadingAreas = false;
  int _areaFetchRequestId = 0;
  dynamic _selectedAreaId;
  Map<String, dynamic>? _selectedArea;

  final List<String> _activities = [
    "Head Office Meeting",
    "Cycle Meeting",
    "Training",
    "Admin Work",
    "Transit / Traveling",
    "Conference",
    "Meeting",
    "Closing",
  ];

  @override
  void initState() {
    super.initState();
    _fetchSubordinates();
    _fetchAreas();
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _fetchSubordinates() async {
    setState(() => _isLoadingSubordinates = true);
    try {
      final subs = await ApiService().getSubordinates();
      if (!mounted) return;
      setState(() {
        _subordinates = subs;
        _isLoadingSubordinates = false;
      });
    } catch (e) {
      debugPrint("Error loading subordinates in NFW: $e");
      if (mounted) {
        setState(() => _isLoadingSubordinates = false);
      }
    }
  }

  Future<void> _fetchAreas() async {
    final int requestId = ++_areaFetchRequestId;
    final dynamic owner = _selectedRouteOwner;
    final int? targetUserId = owner is Map
        ? int.tryParse(owner['id']?.toString() ?? '')
        : null;

    if (owner != null && targetUserId == null) {
      setState(() {
        _areas = [];
        _isLoadingAreas = false;
      });
      return;
    }

    setState(() => _isLoadingAreas = true);
    try {
      final areas = await ApiService().fetchUserAreas(userId: targetUserId);
      if (!mounted || requestId != _areaFetchRequestId) return;

      // Deduplicate by ID to guarantee unique dropdown items
      final seenIds = <String>{};
      final uniqueAreas = <Map<String, dynamic>>[];
      for (final a in areas) {
        final idStr = a['id']?.toString() ?? '';
        if (idStr.isNotEmpty && !seenIds.contains(idStr)) {
          seenIds.add(idStr);
          uniqueAreas.add(a);
        }
      }

      setState(() {
        _areas = uniqueAreas;
        _isLoadingAreas = false;
      });
    } catch (e) {
      debugPrint("Error fetching areas: $e");
      if (mounted && requestId == _areaFetchRequestId) {
        setState(() => _isLoadingAreas = false);
      }
    }
  }

  void _onRouteOwnerSelected(dynamic owner) {
    final int? prevId = _selectedRouteOwner is Map
        ? int.tryParse(_selectedRouteOwner['id']?.toString() ?? '')
        : null;
    final int? nextId = owner is Map
        ? int.tryParse(owner['id']?.toString() ?? '')
        : null;
    if (prevId == nextId && (_areas.isNotEmpty || _isLoadingAreas)) return;

    setState(() {
      _selectedRouteOwner = owner;
      _selectedAreaId = null;
      _selectedArea = null;
      _areas = [];
    });
    _fetchAreas();
  }

  String _routeOwnerDisplayName() {
    if (_selectedRouteOwner is! Map) return "Own (My Routes)";
    return (_selectedRouteOwner['name'] ??
            _selectedRouteOwner['full_name'] ??
            'Subordinate')
        .toString();
  }

  String? _routeOwnerSubtitle() {
    if (_selectedRouteOwner is! Map) return "Default";
    final desig = _selectedRouteOwner['designation']?.toString().trim() ?? '';
    final hq = _selectedRouteOwner['head_qtr']?.toString().trim() ?? '';
    final parts = [desig, hq].where((s) => s.isNotEmpty).toList();
    return parts.isNotEmpty ? parts.join(' • ') : null;
  }

  void _showRouteOwnerPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _NfwRouteOwnerSearchSheet(
        subordinates: _subordinates,
        selectedOwner: _selectedRouteOwner,
        primaryColor: _primaryColor,
        onSelect: _onRouteOwnerSelected,
      ),
    );
  }

  Future<void> _submit() async {
    if (_selectedActivity == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please select an activity"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_selectedAreaId == null || _selectedArea == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please select an route"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    final areaId = _selectedArea!['id'];
    final String areaName = _selectedArea!['name']?.toString() ?? '';

    try {
      // Call API with date, activity, location/area_name, remarks, areaId, and areaName
      await ApiService().submitNfwReport(
        _selectedDate,
        _selectedActivity!,
        areaName,
        _remarksController.text.trim(),
        areaId: areaId,
        areaName: areaName,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Saved Successfully!"),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true); // Return TRUE to refresh list
      }
    } catch (e) {
      if (mounted) {
        String errorMsg = e.toString();
        if (errorMsg.startsWith('Exception: ')) {
          errorMsg = errorMsg.substring(11);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("New Report", style: GoogleFonts.poppins()),
        backgroundColor: const Color(0xFF4A148C),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel("Report Date"),
            InkWell(
              onTap: () async {
                DateTime? picked = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime(2023),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _selectedDate = picked);
              },
              child: _buildInputContainer(
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today, color: Color(0xFF4A148C)),
                    const SizedBox(width: 12),
                    Text(
                      DateFormat('dd MMMM yyyy').format(_selectedDate),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            _buildLabel("Activity Type*"),
            DropdownButtonFormField<String>(
              value: _selectedActivity,
              decoration: _inputDecoration("Select Activity"),
              items: _activities
                  .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                  .toList(),
              onChanged: (val) {
                setState(() {
                  _selectedActivity = val;
                });
              },
            ),
            const SizedBox(height: 24),

            if (_subordinates.isNotEmpty || _isLoadingSubordinates) ...[
              _buildLabel("Route For"),
              InkWell(
                onTap: _subordinates.isNotEmpty ? _showRouteOwnerPicker : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E5F5).withValues(alpha: 0.45),
                    border: Border.all(
                      color: _selectedRouteOwner != null
                          ? _primaryColor
                          : Colors.grey.shade400,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedRouteOwner == null
                            ? Icons.person_pin_circle
                            : Icons.badge_outlined,
                        color: _primaryColor,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _routeOwnerDisplayName(),
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: _primaryColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (_routeOwnerSubtitle() != null)
                              Text(
                                _routeOwnerSubtitle()!,
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: Colors.grey.shade700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      if (_isLoadingSubordinates)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _primaryColor,
                          ),
                        )
                      else if (_subordinates.isNotEmpty)
                        const Icon(
                          Icons.arrow_drop_down_circle_outlined,
                          color: _primaryColor,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],

            _buildLabel(
              _selectedRouteOwner == null
                  ? "Route *"
                  : "Route (${_routeOwnerDisplayName()}) *",
            ),
            if (_isLoadingAreas)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade400),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF4A148C),
                      ),
                    ),
                    SizedBox(width: 12),
                    Text(
                      "Loading routes...",
                      style: TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                  ],
                ),
              )
            else if (_areas.isEmpty)
              InkWell(
                onTap: _subordinates.isNotEmpty ? _showRouteOwnerPicker : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade400),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selectedRouteOwner == null && _subordinates.isNotEmpty
                              ? "No own routes found. Tap to select a subordinate."
                              : "No routes found",
                          style: TextStyle(color: Colors.grey.shade700, fontSize: 13.5),
                        ),
                      ),
                      if (_subordinates.isNotEmpty)
                        const Icon(Icons.swap_horiz, color: _primaryColor, size: 20),
                    ],
                  ),
                ),
              )
            else
              DropdownButtonFormField<dynamic>(
                key: ValueKey(
                  _selectedRouteOwner is Map
                      ? (_selectedRouteOwner['id'] ?? 'sub')
                      : 'own',
                ),
                value: _areas.any((a) => a['id'] == _selectedAreaId)
                    ? _selectedAreaId
                    : null,
                isExpanded: true,
                decoration: _inputDecoration("Select Route ").copyWith(
                  prefixIcon: const Icon(
                    Icons.location_on_outlined,
                    color: Color(0xFF4A148C),
                  ),
                ),
                items: _areas.map((area) {
                  final name = area['name']?.toString() ?? 'Unnamed Area';
                  final territoryType = area['territory_type']?.toString().trim();
                  final display = (territoryType != null && territoryType.isNotEmpty)
                      ? "$name ($territoryType)"
                      : name;
                  return DropdownMenuItem<dynamic>(
                    value: area['id'],
                    child: Text(
                      display,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedAreaId = val;
                    _selectedArea = _areas.firstWhere(
                      (a) => a['id'] == val || a['id'].toString() == val.toString(),
                      orElse: () => {},
                    );
                  });
                },
              ),
            const SizedBox(height: 24),

            _buildLabel("Remarks"),
            TextField(
              controller: _remarksController,
              maxLines: 3,
              decoration: _inputDecoration("Describe details..."),
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4A148C),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        "SUBMIT REPORT",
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

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        text,
        style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 14),
      ),
    );
  }

  Widget _buildInputContainer({required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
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

class _NfwRouteOwnerSearchSheet extends StatefulWidget {
  final List<dynamic> subordinates;
  final dynamic selectedOwner;
  final Color primaryColor;
  final void Function(dynamic owner) onSelect;

  const _NfwRouteOwnerSearchSheet({
    required this.subordinates,
    required this.selectedOwner,
    required this.primaryColor,
    required this.onSelect,
  });

  @override
  State<_NfwRouteOwnerSearchSheet> createState() =>
      _NfwRouteOwnerSearchSheetState();
}

class _NfwRouteOwnerSearchSheetState extends State<_NfwRouteOwnerSearchSheet> {
  String _searchQuery = '';
  late List<dynamic> _filteredSubordinates;

  @override
  void initState() {
    super.initState();
    _filteredSubordinates = widget.subordinates;
  }

  void _filter(String query) {
    final q = query.trim().toLowerCase();
    setState(() {
      _searchQuery = query;
      if (q.isEmpty) {
        _filteredSubordinates = widget.subordinates;
        return;
      }
      _filteredSubordinates = widget.subordinates.where((sub) {
        if (sub is! Map) return false;
        final name =
            (sub['name'] ?? sub['full_name'] ?? '').toString().toLowerCase();
        final desig = (sub['designation'] ?? '').toString().toLowerCase();
        final hq = (sub['head_qtr'] ?? '').toString().toLowerCase();
        return name.contains(q) || desig.contains(q) || hq.contains(q);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchQuery.trim().toLowerCase();
    final bool showOwnTile = q.isEmpty ||
        'own (my routes)'.contains(q) ||
        'default'.contains(q) ||
        'self'.contains(q);

    final selectedOwnerId = widget.selectedOwner is Map
        ? widget.selectedOwner['id']?.toString()
        : null;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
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
                    Text(
                      "Select User for Route",
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: _filter,
                  decoration: InputDecoration(
                    hintText: "Search subordinate by name, designation, HQ...",
                    hintStyle: GoogleFonts.poppins(
                      fontSize: 12.5,
                      color: Colors.grey.shade500,
                    ),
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
            child: (!showOwnTile && _filteredSubordinates.isEmpty)
                ? Center(
                    child: Text(
                      "No matching subordinates found.",
                      style: GoogleFonts.poppins(color: Colors.grey.shade500),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _filteredSubordinates.length + (showOwnTile ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (showOwnTile && index == 0) {
                        final isSelected = widget.selectedOwner == null;
                        return _buildOwnerTile(
                          title: "Own (My Routes)",
                          subtitle: "Default",
                          isSelected: isSelected,
                          isOwn: true,
                          onTap: () {
                            Navigator.pop(context);
                            widget.onSelect(null);
                          },
                        );
                      }

                      final subIndex = showOwnTile ? index - 1 : index;
                      final sub = _filteredSubordinates[subIndex];
                      if (sub is! Map) return const SizedBox.shrink();

                      final subId = sub['id']?.toString();
                      final isSelected =
                          selectedOwnerId != null && subId == selectedOwnerId;
                      final name =
                          (sub['name'] ?? sub['full_name'] ?? 'Subordinate')
                              .toString();
                      final desig =
                          (sub['designation'] ?? '').toString().trim();
                      final hq = (sub['head_qtr'] ?? '').toString().trim();
                      final subtitle = [desig, hq]
                          .where((s) => s.isNotEmpty)
                          .join(' • ');

                      return _buildOwnerTile(
                        title: name,
                        subtitle: subtitle.isNotEmpty ? subtitle : 'Subordinate',
                        imageUrl: sub['photo']?.toString(),
                        isSelected: isSelected,
                        onTap: () {
                          Navigator.pop(context);
                          widget.onSelect(sub);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnerTile({
    required String title,
    required String subtitle,
    String? imageUrl,
    required bool isSelected,
    bool isOwn = false,
    required VoidCallback onTap,
  }) {
    final String? trimmedImageUrl =
        (imageUrl != null && imageUrl.trim().isNotEmpty)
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
        leading: CircleAvatar(
          backgroundColor: isOwn
              ? widget.primaryColor.withValues(alpha: 0.12)
              : Colors.grey.shade100,
          backgroundImage:
              trimmedImageUrl != null ? NetworkImage(trimmedImageUrl) : null,
          child: trimmedImageUrl == null
              ? Icon(
                  isOwn ? Icons.person_pin_circle : Icons.person,
                  color: isOwn ? widget.primaryColor : Colors.grey.shade500,
                )
              : null,
        ),
        title: Text(
          title,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: isSelected ? widget.primaryColor : Colors.black87,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: GoogleFonts.poppins(
            fontSize: 11.5,
            color: Colors.grey.shade600,
          ),
        ),
        trailing: isSelected
            ? Icon(Icons.check_circle, color: widget.primaryColor)
            : null,
      ),
    );
  }
}