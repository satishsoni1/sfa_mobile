import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Searchable joint-work picker sheet with optional top-pinned highlighting
/// for a subordinate opened from Team Territory without auto-selecting them.
class JointWorkSearchSheet extends StatefulWidget {
  final List<Map<String, dynamic>> colleagues;
  final int? highlightSubordinateId;
  final VoidCallback onApply;
  final Color primaryColor;

  const JointWorkSearchSheet({
    super.key,
    required this.colleagues,
    this.highlightSubordinateId,
    required this.onApply,
    this.primaryColor = const Color(0xFF4A148C),
  });

  @override
  State<JointWorkSearchSheet> createState() => _JointWorkSearchSheetState();
}

class _JointWorkSearchSheetState extends State<JointWorkSearchSheet> {
  late List<Map<String, dynamic>> _filteredList;

  @override
  void initState() {
    super.initState();
    _filteredList = _orderForHighlight(widget.colleagues);
  }

  bool _isHighlightedSubordinate(Map<String, dynamic> person) {
    final highlightId = widget.highlightSubordinateId;
    if (highlightId == null) return false;
    return person['id']?.toString().trim() == highlightId.toString();
  }

  List<Map<String, dynamic>> _orderForHighlight(
    List<Map<String, dynamic>> list,
  ) {
    if (widget.highlightSubordinateId == null) return list;
    final highlighted = <Map<String, dynamic>>[];
    final others = <Map<String, dynamic>>[];
    for (final person in list) {
      if (_isHighlightedSubordinate(person)) {
        highlighted.add(person);
      } else {
        others.add(person);
      }
    }
    if (highlighted.isEmpty) return list;
    return [...highlighted, ...others];
  }

  void _filter(String query) {
    setState(() {
      final matched = widget.colleagues.where((c) {
        final name = c['name']?.toString().toLowerCase() ?? '';
        return name.contains(query.toLowerCase());
      }).toList();
      _filteredList = _orderForHighlight(matched);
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Select Joint Work",
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        widget.onApply();
                        Navigator.pop(context);
                      },
                      child: Text(
                        "Done",
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          color: widget.primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: _filter,
                  decoration: InputDecoration(
                    hintText: "Search colleagues...",
                    prefixIcon: Icon(Icons.search, color: widget.primaryColor),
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
          Expanded(
            child: _filteredList.isEmpty
                ? Center(
                    child: Text(
                      "No colleagues found",
                      style: GoogleFonts.poppins(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _filteredList.length,
                    itemBuilder: (context, index) {
                      final person = _filteredList[index];
                      final bool isSelected = person['isSelected'] == true;
                      final bool isHighlighted =
                          _isHighlightedSubordinate(person);

                      final tile = CheckboxListTile(
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: isHighlighted ? 12 : 20,
                          vertical: 0,
                        ),
                        activeColor: widget.primaryColor,
                        title: Text(
                          person['name']?.toString() ?? '',
                          style: GoogleFonts.poppins(
                            fontWeight: (isSelected || isHighlighted)
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: isHighlighted
                                ? widget.primaryColor
                                : Colors.black87,
                          ),
                        ),
                        subtitle: person['role'] != null
                            ? Text(
                                person['role'].toString(),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              )
                            : null,
                        value: isSelected,
                        onChanged: (bool? val) {
                          setState(() {
                            person['isSelected'] = val ?? false;
                          });
                        },
                      );

                      if (!isHighlighted) return tile;

                      return Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3E5F5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: widget.primaryColor,
                            width: 1.4,
                          ),
                        ),
                        child: tile,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
