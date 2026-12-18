import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import '../../data/models/doctor_brand_priority_models.dart';
import '../../data/services/api_service.dart';

Widget buildPathfinderPdfButton({
  required bool isExporting,
  required VoidCallback onPressed,
}) {
  const purple = Color(0xFF4A148C);
  return SizedBox(
    width: double.infinity,
    child: ElevatedButton.icon(
      onPressed: isExporting ? null : onPressed,
      icon: isExporting
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.picture_as_pdf_outlined, size: 18),
      label: Text(
        isExporting ? 'Preparing PDF...' : 'Print / Export PDF',
        style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: purple,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

/// Opens the Brand Pathfinder PDF action sheet and fetches/opens/shares the PDF bytes.
Future<void> openPathfinderPdfActionSheet({
  required BuildContext context,
  required PathfinderPdfStatus status,
  required ValueChanged<bool> setExporting,
  int? brandId,
  String? search,
  String? speciality,
  String? approvalStatus,
  int? userId,
}) async {
  const purple = Color(0xFF4A148C);
  final action = await showModalBottomSheet<String>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Brand Pathfinder PDF',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (status.listStatusLabel.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: status.isPathfinderApproved
                          ? Colors.green.shade50
                          : const Color(0xFFEDE7F6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      status.listStatusLabel,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: status.isPathfinderApproved
                            ? Colors.green.shade800
                            : purple,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${status.mappedDoctorsCount} Doctors · ${status.mappedBrandsCount} Brands · ${status.totalMappingsCount} Mappings',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.print_outlined, color: purple),
              title: const Text('Print / Preview PDF'),
              subtitle: const Text('Open PDF preview & print dialog'),
              onTap: () => Navigator.pop(ctx, 'print'),
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined, color: purple),
              title: const Text('Export / Download PDF'),
              subtitle: const Text('Save or share the PDF file'),
              onTap: () => Navigator.pop(ctx, 'export'),
            ),
          ],
        ),
      ),
    ),
  );

  if (action == null || !context.mounted) return;

  setExporting(true);
  try {
    final shareOnly = action == 'export';
    final api = ApiService();
    final uri = api.buildPathfinderPdfExportUri(
      pathfinderPdfUrl: status.pathfinderPdfUrl,
      brandId: brandId,
      search: search,
      speciality: speciality,
      approvalStatus: approvalStatus,
      userId: userId,
      download: shareOnly,
    );

    final result = await api.fetchPdfWithFilename(uri);
    final fileName = (result.filename != null && result.filename!.isNotEmpty)
        ? result.filename!
        : 'BrandPathfinder.pdf';

    if (shareOnly) {
      await Printing.sharePdf(bytes: result.bytes, filename: fileName);
    } else {
      await Printing.layoutPdf(
        onLayout: (_) async => result.bytes,
        name: fileName,
        dynamicLayout: false,
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '').trim()),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  } finally {
    if (context.mounted) {
      setExporting(false);
    }
  }
}
