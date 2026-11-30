import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:image_picker/image_picker.dart';

import 'loan_sheet_components.dart';

class ReportReturnAssetSheet extends StatefulWidget {
  final String ticketId;
  final String? borrowerName;
  final String? equipmentText;
  final String? scheduleText;
  final Future<bool> Function(
    String? catatan,
    List<XFile> attachments,
  ) onConfirm;

  const ReportReturnAssetSheet({
    super.key,
    required this.ticketId,
    this.borrowerName,
    this.equipmentText,
    this.scheduleText,
    required this.onConfirm,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String ticketId,
    String? borrowerName,
    String? equipmentText,
    String? scheduleText,
    required Future<bool> Function(
      String? catatan,
      List<XFile> attachments,
    ) onConfirm,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ReportReturnAssetSheet(
        ticketId: ticketId,
        borrowerName: borrowerName,
        equipmentText: equipmentText,
        scheduleText: scheduleText,
        onConfirm: onConfirm,
      ),
    );
  }

  @override
  State<ReportReturnAssetSheet> createState() => _ReportReturnAssetSheetState();
}

class _ReportReturnAssetSheetState extends State<ReportReturnAssetSheet> {
  final TextEditingController _catatanController = TextEditingController();
  List<XFile> _attachments = [];
  bool _isLoading = false;

  @override
  void dispose() {
    _catatanController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    final catatan = _catatanController.text.trim();
    final ok = await widget.onConfirm(
      catatan.isEmpty ? null : catatan,
      List<XFile>.from(_attachments),
    );
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (ok) {
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        20 + (bottomInset > 0 ? bottomInset : bottomPadding),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.assignment_return_outlined,
                    color: Color(0xFF4F46E5),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lapor Sudah Mengembalikan Alat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      Text(
                        'Kirim bukti pengembalian untuk dikonfirmasi operator',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.slateGrey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TicketLoanSummaryBox(
              ticketId: widget.ticketId,
              borrowerName: widget.borrowerName,
              equipmentText: widget.equipmentText,
              scheduleText: widget.scheduleText,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFC7D2FE)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Color(0xFF4F46E5),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Status alat akan berubah menjadi Menunggu Konfirmasi Kembali. Operator penangan akan memeriksa fisik alat sebelum status resmi menjadi Dikembalikan.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF3730A3),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Catatan Pengembalian (Opsional)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _catatanController,
              maxLines: 3,
              maxLength: 1000,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText:
                    'Contoh: Alat sudah diletakkan di meja piket GA lengkap dengan tas & kabel HDMI...',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                contentPadding: const EdgeInsets.all(12),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFF4F46E5),
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            LoanAttachmentUploader(
              files: _attachments,
              enabled: !_isLoading,
              onChanged: (next) => setState(() => _attachments = next),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _isLoading
                      ? const SizedBox(
                          key: ValueKey('loading'),
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text(
                          key: ValueKey('label'),
                          'Kirim Laporan Pengembalian',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
