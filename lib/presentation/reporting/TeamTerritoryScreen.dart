import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../providers/report_provider.dart';
import '../../data/services/api_service.dart';
import '../../data/models/doctor.dart';
import '../../data/models/chemist.dart';
import '../reporting/reporting_screen.dart';
import '../reporting/chemist_reporting_screen.dart';
import '../doctor_list/add_doctor_screen.dart';
import '../doctor_list/add_chemist_screen.dart';
import '../doctor_list/doctor_history_screen.dart';
import '../doctor_list/chemist_history_screen.dart';
import '../widgets/subordinate_search_sheet.dart';

class TeamTerritoryScreen extends StatefulWidget {
  const TeamTerritoryScreen({super.key});

  @override
  State<TeamTerritoryScreen> createState() => _TeamTerritoryScreenState();
}

class _TeamTerritoryScreenState extends State<TeamTerritoryScreen> {
  static const Color _primaryColor = Color(0xFF0B8482);

  // Data Lists
  List<dynamic> _allSubordinates = [];
  List<Doctor> _allMrDoctors = [];
  List<Doctor> _filteredDoctors = [];
  List<Chemist> _allMrChemists = [];
  List<Chemist> _filteredChemists = [];

  // Selection & State
  dynamic _selectedMr;
  bool _isLoading = false;
  int _selectedTabIndex = 0; // 0 = Doctors, 1 = Chemists

  // Controllers
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSubordinates();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<ReportProvider>(context, listen: false);
      provider.fetchTodayData();
      provider.fetchTodayChemistData();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // --- LOGIC: SUBORDINATES (MRs) ---

  void _loadSubordinates() async {
    try {
      final data = await ApiService().getSubordinates();
      if (!mounted) return;
      setState(() {
        _allSubordinates = data;
      });
    } catch (e) {
      debugPrint("Error loading subordinates: $e");
    }
  }

  // --- LOGIC: TERRITORY DOCTORS & CHEMISTS ---

  int? _parseSubordinateId(dynamic mr) {
    final rawId = mr?['id'];
    if (rawId is int) return rawId;
    return int.tryParse(rawId?.toString() ?? '');
  }

  void _onMrSelected(dynamic mr) async {
    final subId = _parseSubordinateId(mr);
    if (subId == null) return;

    setState(() {
      _selectedMr = mr;
      _isLoading = true;
      _allMrDoctors = [];
      _filteredDoctors = [];
      _allMrChemists = [];
      _filteredChemists = [];
      _searchController.clear(); // Clear search when MR changes
    });

    try {
      final results = await Future.wait([
        ApiService().getDoctorsForUser(subId),
        ApiService().getChemists(userId: subId),
      ]);
      final doctors = results[0] as List<Doctor>;
      final rawChemists = results[1];
      final chemists = rawChemists
          .whereType<Map>()
          .map((e) => Chemist.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      if (!mounted || _parseSubordinateId(_selectedMr) != subId) return;
      setState(() {
        _allMrDoctors = doctors;
        _filteredDoctors = doctors;
        _allMrChemists = chemists;
        _filteredChemists = chemists;
      });
    } catch (e) {
      if (mounted && _parseSubordinateId(_selectedMr) == subId) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Error loading territory data: $e")));
      }
    } finally {
      if (mounted && _parseSubordinateId(_selectedMr) == subId) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _filterTerritory(String query) {
    final q = query.toLowerCase();
    setState(() {
      _filteredDoctors = _allMrDoctors
          .where(
            (doc) =>
                doc.name.toLowerCase().contains(q) ||
                doc.area.toLowerCase().contains(q),
          )
          .toList();
      _filteredChemists = _allMrChemists
          .where(
            (chemist) =>
                chemist.name.toLowerCase().contains(q) ||
                chemist.area.toLowerCase().contains(q),
          )
          .toList();
    });
  }

  // --- LOGIC: BOTTOM SHEET ---
  void _showSubordinatePicker() {
    // Original inline _SubordinateSearchSheet replaced with reusable SubordinateSearchSheet:
    // showModalBottomSheet(
    //   context: context,
    //   isScrollControlled: true,
    //   backgroundColor: Colors.transparent,
    //   builder: (context) => _SubordinateSearchSheet(
    //     allSubordinates: _allSubordinates,
    //     selectedMr: _selectedMr,
    //     onSelect: (mr) {
    //       _onMrSelected(mr);
    //     },
    //   ),
    // );
    SubordinateSearchSheet.show<dynamic>(
      context,
      items: _allSubordinates,
      nameOf: (s) => SubordinateSearchSheet.extractName(s),
      subtitleOf: (s) => SubordinateSearchSheet.extractSubtitle(s),
      searchTokensOf: (s) => SubordinateSearchSheet.extractSearchTokens(s),
      imageUrlOf: (s) => SubordinateSearchSheet.extractPhoto(s),
      isSelected: (s) =>
          _selectedMr != null &&
          _selectedMr['id']?.toString() == s['id']?.toString(),
      primaryColor: _primaryColor,
      title: 'Select Subordinate',
      emptyText: 'No subordinates found',
      onSelect: (mr) {
        if (mr != null) _onMrSelected(mr);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final reportProvider = Provider.of<ReportProvider>(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text("Team Territory", style: GoogleFonts.poppins()),
        backgroundColor: _primaryColor,
        elevation: 0,
      ),
      body: Column(
        children: [
          // 1. TOP PANEL: NEW SLEEK SUBORDINATE SELECTOR
          _buildSubordinateSelector(),

          // 2. DOCTORS / CHEMISTS SWITCHER & SEARCH BAR (Visible only when MR is selected)
          if (_selectedMr != null && !_isLoading) ...[
            _buildTerritoryTabSwitcher(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: _filterTerritory,
                  decoration: InputDecoration(
                    hintText: _selectedTabIndex == 0
                        ? "Search doctor by name or area..."
                        : "Search chemist by name or area...",
                    hintStyle: GoogleFonts.poppins(
                      color: Colors.grey.shade400,
                      fontSize: 13,
                    ),
                    prefixIcon: const Icon(Icons.search, color: Colors.grey),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, color: Colors.grey),
                            onPressed: () {
                              _searchController.clear();
                              _filterTerritory("");
                            },
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
          ],

          // 3. MAIN CONTENT (DOCTOR / CHEMIST LIST)
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: _primaryColor),
                  )
                : _selectedMr == null
                ? _buildEmptyState(
                    "Tap above to select a subordinate",
                    Icons.groups,
                  )
                : _selectedTabIndex == 0
                ? (_filteredDoctors.isEmpty
                    ? _buildEmptyState(
                        "No doctors found in this territory",
                        Icons.person_off,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _filteredDoctors.length,
                        itemBuilder: (context, index) {
                          final doc = _filteredDoctors[index];
                          final isReported = reportProvider.reports.any(
                            (r) => r.doctorId.toString() == doc.id.toString(),
                          );
                          return _buildDetailedDoctorCard(doc, isReported);
                        },
                      ))
                : (_filteredChemists.isEmpty
                    ? _buildEmptyState(
                        "No chemists found in this territory",
                        Icons.storefront_outlined,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _filteredChemists.length,
                        itemBuilder: (context, index) {
                          final chemist = _filteredChemists[index];
                          final isReported = reportProvider.chemistReports.any(
                            (r) => r.chemistId == chemist.id.toString(),
                          );
                          return _buildDetailedChemistCard(chemist, isReported);
                        },
                      )),
          ),
        ],
      ),
    );
  }

  Widget _buildTerritoryTabSwitcher() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _buildSegmentTab(
            index: 0,
            icon: Icons.medical_services_outlined,
            label: "Doctors (${_allMrDoctors.length})",
          ),
          _buildSegmentTab(
            index: 1,
            icon: Icons.storefront_outlined,
            label: "Chemists (${_allMrChemists.length})",
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentTab({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isSelected = _selectedTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTabIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? _primaryColor : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: _primaryColor.withValues(alpha: 0.22),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : Colors.grey.shade700,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? Colors.white : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- UI COMPONENTS ---

  Widget _buildSubordinateSelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        onTap: _showSubordinatePicker,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: _primaryColor.withValues(alpha: 0.08),
                child: const Icon(
                  Icons.person_search,
                  size: 20,
                  color: _primaryColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Reporting Subordinate (BD)",
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _selectedMr != null
                          ? _selectedMr['name']
                          : "Tap to search & select...",
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: _selectedMr != null
                            ? Colors.black87
                            : Colors.grey.shade400,
                        fontWeight: _selectedMr != null
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.unfold_more_rounded, color: Colors.grey.shade500),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.grey.shade200,
            ),
            child: Icon(icon, size: 60, color: Colors.grey.shade400),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: GoogleFonts.poppins(
              color: Colors.grey.shade600,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedDoctorCard(Doctor doc, bool isReported) {
    final initials = doc.name.isNotEmpty ? doc.name[0].toUpperCase() : "D";
    return _buildTerritoryEntityCard(
      isReported: isReported,
      title: doc.name,
      area: doc.area,
      unreportedLeading: Text(
        initials,
        style: GoogleFonts.poppins(
          color: Colors.grey.shade700,
          fontWeight: FontWeight.bold,
        ),
      ),
      tags: [
        if (doc.specialization.isNotEmpty)
          Text(
            doc.specialization,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: _primaryColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        if (doc.territoryType != null)
          _buildTag(
            doc.territoryType!,
            const Color(0xFFE3F2FD),
            const Color(0xFF1565C0),
          ),
      ],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ReportingScreen(
              doctorId: doc.id.toString(),
              doctorName: doc.name,
              doctorSpeciality: doc.specialization,
            ),
          ),
        ).then((_) {
          if (!mounted) return;
          Provider.of<ReportProvider>(context, listen: false).fetchTodayData();
        });
      },
      onEdit: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddDoctorScreen(doctorToEdit: doc),
          ),
        ).then((_) {
          if (mounted && _selectedMr != null) _onMrSelected(_selectedMr);
        });
      },
      onHistory: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DoctorHistoryScreen(
              doctorId: doc.id.toString(),
              doctorName: doc.name,
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailedChemistCard(Chemist chemist, bool isReported) {
    return _buildTerritoryEntityCard(
      isReported: isReported,
      title: chemist.name,
      area: chemist.area,
      unreportedLeading: Icon(
        Icons.storefront,
        color: Colors.grey.shade700,
      ),
      tags: [
        if (chemist.territoryType != null &&
            chemist.territoryType!.trim().isNotEmpty)
          _buildTag(
            chemist.territoryType!,
            const Color(0xFFE0F2F1),
            const Color(0xFF075E5D),
          ),
      ],
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChemistReportingScreen(
              chemistId: chemist.id.toString(),
              chemistName: chemist.name,
            ),
          ),
        ).then((_) {
          if (!mounted) return;
          Provider.of<ReportProvider>(
            context,
            listen: false,
          ).fetchTodayChemistData();
        });
      },
      onEdit: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddChemistScreen(chemistToEdit: chemist),
          ),
        ).then((result) {
          if (result == true && mounted && _selectedMr != null) {
            _onMrSelected(_selectedMr);
          }
        });
      },
      onHistory: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChemistHistoryScreen(
              chemistId: chemist.id.toString(),
              chemistName: chemist.name,
              targetUserId: _parseSubordinateId(_selectedMr),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTerritoryEntityCard({
    required bool isReported,
    required String title,
    required String area,
    required Widget unreportedLeading,
    required List<Widget> tags,
    required VoidCallback onTap,
    required VoidCallback onEdit,
    required VoidCallback onHistory,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 4,
                color: isReported ? Colors.green : Colors.grey.shade300,
              ),
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: isReported
                              ? Colors.green.shade50
                              : Colors.grey.shade100,
                          child: isReported
                              ? const Icon(Icons.check, color: Colors.green)
                              : unreportedLeading,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Row(
                                children: [
                                  Icon(
                                    Icons.location_on_outlined,
                                    size: 13,
                                    color: Colors.grey.shade500,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      area,
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        color: Colors.grey.shade600,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              if (tags.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: tags,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Action Column
              SizedBox(
                width: 50,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: Colors.blue.shade600,
                      ),
                      onPressed: onEdit,
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.history,
                        size: 20,
                        color: Colors.orange.shade600,
                      ),
                      onPressed: onHistory,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTag(String text, Color bg, Color textCol) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: textCol,
        ),
      ),
    );
  }
}

// =========================================================================
// CUSTOM SUBORDINATE SEARCH BOTTOM SHEET
// =========================================================================

/* Moved to reusable SubordinateSearchSheet in lib/presentation/widgets/subordinate_search_sheet.dart
class _SubordinateSearchSheet extends StatefulWidget {
  final List<dynamic> allSubordinates;
  final dynamic selectedMr;
  final Function(dynamic) onSelect;

  const _SubordinateSearchSheet({
    required this.allSubordinates,
    this.selectedMr,
    required this.onSelect,
  });

  @override
  State<_SubordinateSearchSheet> createState() =>
      _SubordinateSearchSheetState();
}

class _SubordinateSearchSheetState extends State<_SubordinateSearchSheet> {
  String _searchQuery = "";
  late List<dynamic> _filteredList;

  @override
  void initState() {
    super.initState();
    _filteredList = widget.allSubordinates;
  }

  void _filter(String query) {
    setState(() {
      _searchQuery = query;
      _filteredList = widget.allSubordinates.where((mr) {
        final name = mr['name']?.toString().toLowerCase() ?? '';
        return name.contains(query.toLowerCase());
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Header & Drag Handle
          Container(
            padding: const EdgeInsets.all(16),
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
                const SizedBox(height: 16),
                Text(
                  "Select Subordinate",
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),

                // Search TextField
                TextField(
                  onChanged: _filter,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: "Search by name...",
                    hintStyle: GoogleFonts.poppins(
                      color: Colors.grey.shade400,
                      fontSize: 14,
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      color: Color(0xFF0B8482),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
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

          // List View
          Expanded(
            child: _filteredList.isEmpty
                ? Center(
                    child: Text(
                      "No subordinates found",
                      style: GoogleFonts.poppins(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _filteredList.length,
                    itemBuilder: (context, index) {
                      var mr = _filteredList[index];
                      bool isSelected = widget.selectedMr?['id'] == mr['id'];

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 4,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: isSelected
                              ? const Color(0xFF0B8482)
                              : Colors.grey.shade100,
                          child: Text(
                            mr['name'].toString().substring(0, 1).toUpperCase(),
                            style: GoogleFonts.poppins(
                              color: isSelected
                                  ? Colors.white
                                  : Colors.grey.shade700,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          mr['name'],
                          style: GoogleFonts.poppins(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: isSelected
                                ? const Color(0xFF0B8482)
                                : Colors.black87,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(
                                Icons.check_circle,
                                color: Color(0xFF0B8482),
                              )
                            : null,
                        onTap: () {
                          widget.onSelect(mr);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
*/
