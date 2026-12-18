import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/models/doctor_brand_priority_models.dart';
import '../../data/services/api_service.dart';
import 'pathfinder_pdf_helper.dart';

class BrandDoctorScreen extends StatefulWidget {
  final Map<String, dynamic> brand;
  final int? targetUserId;
  final bool readOnly;
  final String? doctorCapRule;
  final PathfinderPdfStatus? initialPdfStatus;
  const BrandDoctorScreen({
    super.key,
    required this.brand,
    this.targetUserId,
    this.readOnly = false,
    this.doctorCapRule,
    this.initialPdfStatus,
  });

  @override
  State<BrandDoctorScreen> createState() => _BrandDoctorScreenState();
}

class _BrandDoctorScreenState extends State<BrandDoctorScreen> {
  List<Map<String, dynamic>> _doctors = [];
  bool _isLoading = true;
  String _selectedSpeciality = 'All';
  String? _doctorCapRule;
  PathfinderPdfStatus? _pdfStatus;
  bool _isExportingPdf = false;

  int get _brandId => int.tryParse(widget.brand['id']?.toString() ?? '0') ?? 0;
  String get _brandName => widget.brand['name']?.toString() ?? '';
  int get _quota => int.tryParse(widget.brand['quota']?.toString() ?? '0') ?? 0;
  String? get _restrictionCriteria {
    final v = widget.brand['restriction_criteria']?.toString().trim();
    return (v == null || v.isEmpty) ? null : v;
  }
  bool get _isQuotaFull => _quota > 0 && _doctors.length >= _quota;

  @override
  void initState() {
    super.initState();
    _doctorCapRule = widget.doctorCapRule;
    _pdfStatus = widget.initialPdfStatus;
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final doctorsFuture =
          ApiService().getBrandDoctors(_brandId, userId: widget.targetUserId);
      final pdfStatusFuture =
          ApiService().getPathfinderPdfStatus(userId: widget.targetUserId);
      final data = await doctorsFuture;
      final pdfStatus = await pdfStatusFuture;
      final capRule = data['doctor_cap_rule']?.toString().trim();
      if (mounted) {
        setState(() {
          _doctors = List<Map<String, dynamic>>.from(data['data'] ?? []);
          if (capRule != null && capRule.isNotEmpty) {
            _doctorCapRule = capRule;
          }
          _pdfStatus = pdfStatus;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<String> get _specialities {
    final set = <String>{'All'};
    for (final d in _doctors) {
      final sp = d['specialty_practice_type']?.toString() ?? '';
      if (sp.isNotEmpty) set.add(sp);
    }
    return set.toList();
  }

  List<Map<String, dynamic>> get _filtered {
    if (_selectedSpeciality == 'All') return _doctors;
    return _doctors
        .where((d) => d['specialty_practice_type']?.toString() == _selectedSpeciality)
        .toList();
  }

  Map<String, int> get _summary {
    final map = <String, int>{};
    for (final d in _doctors) {
      final sp = d['specialty_practice_type']?.toString() ?? 'Unknown';
      map[sp] = (map[sp] ?? 0) + 1;
    }
    return Map.fromEntries(
        map.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  }

  Future<void> _removeDoctor(int doctorId) async {
    if (widget.readOnly) return;
    try {
      await ApiService().removeDoctorFromBrand(_brandId, doctorId);
      setState(() => _doctors.removeWhere(
          (d) => int.tryParse(d['id']?.toString() ?? '0') == doctorId));
      final updatedPdfStatus =
          await ApiService().getPathfinderPdfStatus(userId: widget.targetUserId);
      if (mounted) {
        setState(() => _pdfStatus = updatedPdfStatus);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _openAddSheet() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddDoctorSheet(
        brandId: _brandId,
        quotaRemaining: _quota > 0 ? (_quota - _doctors.length) : null,
        alreadyAdded: _doctors
            .map((d) => int.tryParse(d['id']?.toString() ?? '0') ?? 0)
            .toSet(),
        doctorCapRule: _doctorCapRule,
        restrictionCriteria: _restrictionCriteria,
      ),
    );
    if (added == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      appBar: AppBar(
        title: Text(_brandName,
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        backgroundColor: const Color(0xFF4A148C),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (_pdfStatus?.canExportPdf == true)
            IconButton(
              tooltip: 'Print / Export PDF',
              onPressed: _isExportingPdf
                  ? null
                  : () => openPathfinderPdfActionSheet(
                        context: context,
                        status: _pdfStatus!,
                        setExporting: (v) => setState(() => _isExportingPdf = v),
                        brandId: _brandId,
                        speciality: _selectedSpeciality,
                        userId: widget.targetUserId,
                      ),
              icon: _isExportingPdf
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
            ),
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('${_doctors.length} Drs',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ),
          ),
        ],
      ),
      floatingActionButton: widget.readOnly
          ? null
          : FloatingActionButton.extended(
              onPressed: _openAddSheet,
              backgroundColor: const Color(0xFF4A148C),
              icon: const Icon(Icons.person_add, color: Colors.white),
              label: const Text('Add Doctor',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_doctorCapRule != null && _doctorCapRule!.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.indigo.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.indigo.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(Icons.rule_folder_outlined,
                              size: 18, color: Colors.indigo.shade700),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _doctorCapRule!,
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                              color: Colors.indigo.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_restrictionCriteria != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.purple.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.purple.shade200),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(Icons.info_outline,
                              size: 18, color: Colors.purple.shade700),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _restrictionCriteria!,
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                              color: Colors.purple.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_quota > 0)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: _isQuotaFull ? Colors.green.shade50 : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isQuotaFull ? Colors.green.shade200 : Colors.orange.shade200,
                      ),
                    ),
                    child: Row(children: [
                      Icon(
                        _isQuotaFull ? Icons.check_circle_outline : Icons.track_changes,
                        color: _isQuotaFull ? Colors.green.shade700 : Colors.orange.shade700,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _isQuotaFull
                              ? 'Brand quota fulfilled ($_quota/$_quota)'
                              : '${_doctors.length}/$_quota doctors added',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _isQuotaFull ? Colors.green.shade800 : Colors.orange.shade800,
                          ),
                        ),
                      ),
                    ]),
                  ),
                // Speciality filter chips
                if (_specialities.length > 1)
                  Container(
                    height: 48,
                    color: Colors.white,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      children: _specialities.map((sp) {
                        final sel = _selectedSpeciality == sp;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _selectedSpeciality = sp),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 4),
                              decoration: BoxDecoration(
                                color: sel
                                    ? const Color(0xFF4A148C)
                                    : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: sel
                                        ? const Color(0xFF4A148C)
                                        : Colors.grey.shade300),
                              ),
                              child: Text(sp,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: sel
                                          ? Colors.white
                                          : Colors.grey.shade700)),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                // Doctor list
                Expanded(
                  child: _filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.person_search,
                                  size: 64, color: Colors.grey.shade300),
                              const SizedBox(height: 12),
                              Text(
                                _doctors.isEmpty
                                    ? 'No doctors added yet'
                                    : 'No doctors in this speciality',
                                style:
                                    TextStyle(color: Colors.grey.shade500),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
                            itemCount: _filtered.length + 1,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              if (i == _filtered.length) {
                                return _buildSummaryCard();
                              }
                              return _buildDoctorCard(_filtered[i]);
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildDoctorCard(Map<String, dynamic> doctor) {
    final name = doctor['doctor_name']?.toString() ?? '';
    final sp = doctor['specialty_practice_type']?.toString() ?? '';
    final area = doctor['area']?.toString() ?? '';
    final id = int.tryParse(doctor['id']?.toString() ?? '0') ?? 0;
    final linkedBrands = (doctor['already_linked_brands'] is List)
        ? List<String>.from(
            (doctor['already_linked_brands'] as List).map((e) => e.toString()))
        : <String>[];
    final capMessage = doctor['cap_message']?.toString().trim();
    final isMaxReached = doctor['is_max_reached'] == true || doctor['is_max_reached'] == 1;
    final isSameFamily =
        doctor['is_same_family_slot'] == true || doctor['is_same_family_slot'] == 1;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFEDE7F6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.person, color: Color(0xFF4A148C), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (sp.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDE7F6),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(sp,
                            style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                color: const Color(0xFF4A148C),
                                fontWeight: FontWeight.w600)),
                      ),
                    if (area.isNotEmpty)
                      Text(area,
                          style: GoogleFonts.poppins(
                              fontSize: 12, color: Colors.grey.shade600)),
                  ],
                ),
                if (capMessage != null && capMessage.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isMaxReached ? Colors.orange.shade50 : Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isMaxReached ? Colors.orange.shade200 : Colors.blue.shade200,
                          ),
                        ),
                        child: Text(
                          capMessage,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isMaxReached ? Colors.orange.shade900 : Colors.blue.shade900,
                          ),
                        ),
                      ),
                      if (isSameFamily)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Text(
                            'Same family slot',
                            style: GoogleFonts.poppins(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.teal.shade800,
                            ),
                          ),
                        ),
                    ],
                  ),
                ] else if (linkedBrands.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: linkedBrands
                        .map((b) => Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(b,
                                  style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      color: Colors.grey.shade800,
                                      fontWeight: FontWeight.w600)),
                            ))
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
          if (!widget.readOnly)
            IconButton(
              icon: const Icon(Icons.remove_circle_outline,
                  color: Colors.red, size: 20),
              onPressed: () => _confirmRemove(id, name),
              tooltip: 'Remove',
            ),
        ],
      ),
    );
  }

  void _confirmRemove(int id, String name) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Doctor'),
        content: Text('Remove $name from $_brandName?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              _removeDoctor(id);
            },
            child: const Text('Remove',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final s = _summary;
    if (s.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Speciality Summary',
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: Colors.grey.shade700)),
          const SizedBox(height: 10),
          ...s.entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(e.key,
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade700)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE7F6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${e.value}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF4A148C),
                              fontSize: 12)),
                    ),
                  ],
                ),
              )),
          const Divider(height: 16),
          Row(
            children: [
              const Expanded(
                  child: Text('Total',
                      style: TextStyle(fontWeight: FontWeight.bold))),
              Text('${_doctors.length}',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: const Color(0xFF4A148C))),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Add Doctor Bottom Sheet ──────────────────────────────────────────────────

class _AddDoctorSheet extends StatefulWidget {
  final int brandId;
  final int? quotaRemaining;
  final Set<int> alreadyAdded;
  final String? doctorCapRule;
  final String? restrictionCriteria;
  const _AddDoctorSheet({
    required this.brandId,
    required this.alreadyAdded,
    required this.quotaRemaining,
    this.doctorCapRule,
    this.restrictionCriteria,
  });

  @override
  State<_AddDoctorSheet> createState() => _AddDoctorSheetState();
}

class _AddDoctorSheetState extends State<_AddDoctorSheet> {
  List<Map<String, dynamic>> _allDoctors = [];
  List<Map<String, dynamic>> _filtered = [];
  final Set<int> _selected = {};
  bool _isLoading = true;
  bool _isSaving = false;
  bool _availableOnly = false;
  String? _doctorCapRule;
  final _searchCtrl = TextEditingController();
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _doctorCapRule = widget.doctorCapRule;
    _load();
    _searchCtrl.addListener(_filter);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isDocSelectable(Map<String, dynamic> d) {
    final val = d['is_selectable'];
    if (val == null) return true;
    return val == true || val == 1 || val == 'true' || val == '1';
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final resp = await ApiService().getMyDoctorListResponse(
        brandId: widget.brandId,
        availableOnly: _availableOnly,
      );
      final rawDocs = resp['data'];
      final docs = (rawDocs is List)
          ? rawDocs
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final capRule = resp['doctor_cap_rule']?.toString().trim();
      if (mounted) {
        setState(() {
          if (capRule != null && capRule.isNotEmpty) {
            _doctorCapRule = capRule;
          }
          _allDoctors = docs
              .where((d) =>
                  !widget.alreadyAdded
                      .contains(int.tryParse(d['id']?.toString() ?? '0') ?? 0))
              .toList();
          _applyFilterLocked();
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilterLocked() {
    final q = _searchCtrl.text.toLowerCase();
    _filtered = _allDoctors.where((d) {
      if (_availableOnly && !_isDocSelectable(d)) return false;
      if (q.isEmpty) return true;
      return (d['doctor_name'] ?? '').toString().toLowerCase().contains(q) ||
          (d['specialty_practice_type'] ?? '').toString().toLowerCase().contains(q) ||
          (d['area'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  void _filter() {
    setState(_applyFilterLocked);
  }

  Future<void> _save() async {
    if (_selected.isEmpty) return;
    setState(() => _isSaving = true);
    try {
      await ApiService().addDoctorsToBrand(widget.brandId, _selected.toList());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        _scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      key: _scaffoldMessengerKey,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: DraggableScrollableSheet(
          initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollCtrl) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2)),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Row(
                children: [
                  Text('Add Doctors',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600, fontSize: 16)),
                  const Spacer(),
                  if (_selected.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE7F6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text('${_selected.length} selected',
                          style: const TextStyle(
                              color: Color(0xFF4A148C),
                              fontWeight: FontWeight.bold,
                              fontSize: 12)),
                    ),
                  if (widget.quotaRemaining != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${widget.quotaRemaining} left',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Search
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search by name, speciality, area...',
                  prefixIcon:
                      const Icon(Icons.search, color: Color(0xFF4A148C)),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: Color(0xFF4A148C))),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            Container(
              color: const Color(0xFFF8F9FA),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Show Available Doctors Only',
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: _availableOnly,
                    activeTrackColor: const Color(0xFF4A148C),
                    onChanged: (val) {
                      setState(() => _availableOnly = val);
                      _load();
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _filtered.isEmpty &&
                          (_doctorCapRule == null || _doctorCapRule!.isEmpty) &&
                          (widget.restrictionCriteria == null ||
                              widget.restrictionCriteria!.isEmpty)
                      ? Center(
                          child: Text('No doctors available',
                              style: GoogleFonts.poppins(
                                  fontSize: 14, color: Colors.grey.shade500)))
                      : ListView.builder(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          itemCount: (_filtered.isEmpty ? 1 : _filtered.length) + 1,
                          itemBuilder: (_, idx) {
                            if (idx == 0) {
                              final hasCap = _doctorCapRule != null &&
                                  _doctorCapRule!.isNotEmpty;
                              final hasRestr = widget.restrictionCriteria != null &&
                                  widget.restrictionCriteria!.isNotEmpty;
                              if (!hasCap && !hasRestr) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Column(
                                  children: [
                                    if (hasCap)
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 9),
                                        decoration: BoxDecoration(
                                          color: Colors.indigo.shade50,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                              color: Colors.indigo.shade200),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.only(top: 1),
                                              child: Icon(Icons.rule_folder_outlined,
                                                  size: 18,
                                                  color: Colors.indigo.shade700),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _doctorCapRule!,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 12.5,
                                                  height: 1.35,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.indigo.shade900,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (hasCap && hasRestr)
                                      const SizedBox(height: 8),
                                    if (hasRestr)
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 9),
                                        decoration: BoxDecoration(
                                          color: Colors.purple.shade50,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                              color: Colors.purple.shade200),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.only(top: 1),
                                              child: Icon(Icons.info_outline,
                                                  size: 18,
                                                  color: Colors.purple.shade700),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                widget.restrictionCriteria!,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 12.5,
                                                  height: 1.35,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.purple.shade900,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }

                            if (_filtered.isEmpty) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 48),
                                child: Center(
                                  child: Text('No doctors available',
                                      style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          color: Colors.grey.shade500)),
                                ),
                              );
                            }

                            final doc = _filtered[idx - 1];
                            final id = int.tryParse(
                                    doc['id']?.toString() ?? '0') ??
                                0;
                            final name =
                                doc['doctor_name']?.toString() ?? '';
                            final sp =
                                doc['specialty_practice_type']
                                        ?.toString() ??
                                    '';
                            final area = doc['area']?.toString() ?? '';
                            final sel = _selected.contains(id);
                            final isSelectable = _isDocSelectable(doc);
                            final isMaxReached = doc['is_max_reached'] == true ||
                                doc['is_max_reached'] == 1;
                            final isSameFamily =
                                doc['is_same_family_slot'] == true ||
                                    doc['is_same_family_slot'] == 1;
                            final capMessage =
                                doc['cap_message']?.toString().trim();
                            final linkedBrands =
                                (doc['already_linked_brands'] is List)
                                    ? List<String>.from(
                                        (doc['already_linked_brands'] as List)
                                            .map((e) => e.toString()))
                                    : <String>[];

                            final capBadgeBg = isMaxReached && !isSelectable
                                ? Colors.red.shade50
                                : Colors.green.shade50;
                            final capBadgeBorder = isMaxReached && !isSelectable
                                ? Colors.red.shade200
                                : Colors.green.shade200;
                            final capBadgeFg = isMaxReached && !isSelectable
                                ? Colors.red.shade800
                                : Colors.green.shade800;

                            return Column(
                              children: [
                                InkWell(
                                  onTap: isSelectable
                                      ? () {
                                          setState(() {
                                            if (sel) {
                                              _selected.remove(id);
                                            } else {
                                              _selected.add(id);
                                            }
                                          });
                                        }
                                      : null,
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 10),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: GoogleFonts.poppins(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  color: isSelectable
                                                      ? Colors.black87
                                                      : Colors.grey.shade500,
                                                ),
                                              ),
                                              if (sp.isNotEmpty ||
                                                  area.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  '$sp${sp.isNotEmpty && area.isNotEmpty ? ' · ' : ''}$area',
                                                  style: GoogleFonts.poppins(
                                                    fontSize: 12.5,
                                                    color: Colors.grey.shade600,
                                                  ),
                                                ),
                                              ],
                                              if ((capMessage != null &&
                                                      capMessage.isNotEmpty) ||
                                                  linkedBrands.isNotEmpty ||
                                                  isSameFamily) ...[
                                                const SizedBox(height: 6),
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 5,
                                                  children: [
                                                    if (capMessage != null &&
                                                        capMessage.isNotEmpty)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 8,
                                                                vertical: 4),
                                                        decoration: BoxDecoration(
                                                          color: capBadgeBg,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                          border: Border.all(
                                                              color:
                                                                  capBadgeBorder),
                                                        ),
                                                        child: Text(
                                                          capMessage,
                                                          style:
                                                              GoogleFonts.poppins(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: capBadgeFg,
                                                          ),
                                                        ),
                                                      ),
                                                    if (isSameFamily)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 8,
                                                                vertical: 4),
                                                        decoration: BoxDecoration(
                                                          color: Colors
                                                              .teal.shade50,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                          border: Border.all(
                                                              color: Colors.teal
                                                                  .shade200),
                                                        ),
                                                        child: Text(
                                                          'Same family slot',
                                                          style:
                                                              GoogleFonts.poppins(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: Colors
                                                                .teal.shade800,
                                                          ),
                                                        ),
                                                      ),
                                                    ...linkedBrands.map(
                                                      (b) => Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 8,
                                                                vertical: 4),
                                                        decoration: BoxDecoration(
                                                          color: const Color(
                                                              0xFFEDE7F6),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                        ),
                                                        child: Text(
                                                          b,
                                                          style:
                                                              GoogleFonts.poppins(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: const Color(
                                                                0xFF4A148C),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Checkbox(
                                          value: sel,
                                          activeColor: const Color(0xFF4A148C),
                                          onChanged: isSelectable
                                              ? (v) {
                                                  setState(() {
                                                    if (v == true) {
                                                      _selected.add(id);
                                                    } else {
                                                      _selected.remove(id);
                                                    }
                                                  });
                                                }
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const Divider(height: 1),
                              ],
                            );
                          },
                        ),
            ),
            // Save button
            Padding(
              padding: EdgeInsets.fromLTRB(
                  16, 10, 16, MediaQuery.of(context).viewInsets.bottom + 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _selected.isEmpty || _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4A148C),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(
                          _selected.isEmpty
                              ? 'Select doctors to add'
                              : 'Add ${_selected.length} Doctor${_selected.length > 1 ? 's' : ''}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }
}
