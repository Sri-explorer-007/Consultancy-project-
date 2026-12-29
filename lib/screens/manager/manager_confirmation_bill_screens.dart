import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/constants/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/common_widgets.dart';
import 'bill_file_saver_stub.dart'
    if (dart.library.io) 'bill_file_saver_io.dart';

String _formatInrCurrency(double value) {
  final fmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  return fmt.format(value);
}

(String, String) _splitBookingDateTime(String createdAt) {
  final parts = createdAt.split('•').map((s) => s.trim()).toList();
  if (parts.length >= 2) {
    return (parts.first, parts.last);
  }
  final dotParts = createdAt.split('·').map((s) => s.trim()).toList();
  if (dotParts.length >= 2) {
    return (dotParts.first, dotParts.last);
  }
  return (createdAt.isEmpty ? 'Today' : createdAt, '');
}

String _displayBookedStatus(String status) {
  final lower = status.trim().toLowerCase();
  if (lower == 'order placed' || lower == 'pending') {
    return 'Booked';
  }
  return status;
}

class ManagerParcelConfirmationScreen extends StatefulWidget {
  const ManagerParcelConfirmationScreen({super.key, this.parcelId});

  final String? parcelId;

  @override
  State<ManagerParcelConfirmationScreen> createState() =>
      _ManagerParcelConfirmationScreenState();
}

class _ManagerParcelConfirmationScreenState
    extends State<ManagerParcelConfirmationScreen> {
  ParcelModel? _parcel;
  bool _loading = true;
  bool _navigatingToBill = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadParcel());
  }

  Future<void> _loadParcel() async {
    final state = context.read<AppState>();
    final targetId = widget.parcelId ?? state.selectedParcel.id;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fetched = await state.fetchConfirmedParcelAsync(targetId);
      if (!mounted) return;
      setState(() {
        _parcel = fetched;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openGenerateBill(ParcelModel parcel) async {
    if (_navigatingToBill) return;
    setState(() => _navigatingToBill = true);
    try {
      context.read<AppState>().selectParcel(parcel.id);
      await Navigator.of(context).pushNamed(
        AppRoutes.managerParcelBill,
        arguments: parcel.id,
      );
    } finally {
      if (mounted) {
        setState(() => _navigatingToBill = false);
      }
    }
  }

  void _backToDashboard() {
    final role = context.read<AppState>().currentRole;
    final route = role == UserRole.admin
        ? AppRoutes.adminDashboard
        : AppRoutes.managerDashboard;
    Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final p = _parcel;
    final (bookingDate, bookingTime) =
        _splitBookingDateTime(p?.createdAt ?? '');

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            WhiteAppHeader(
              title: 'Parcel Confirmation',
              onBack: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  _backToDashboard();
                }
              },
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null || p == null
                      ? _ErrorRetryCard(
                          message: _error ?? 'Unable to load parcel details.',
                          onRetry: _loadParcel,
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            // 1. Success Confirmation Card
                            StitchCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 22),
                              child: Column(
                                children: [
                                  Container(
                                    width: 54,
                                    height: 54,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFDCFCE7),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check_circle_outline,
                                      size: 30,
                                      color: Color(0xFF16A34A),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Parcel Successfully Registered',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.titleLg(
                                        color: AppColors.brandNavy),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Your parcel has been registered successfully.',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.bodySm(
                                        color: AppColors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 2. LR / Tracking ID, Status, Booking Date & Time
                            StitchCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'LR Number / Tracking ID',
                                              style: AppTypography.bodySm(
                                                  color: AppColors
                                                      .onSurfaceVariant),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              p.trackingId,
                                              style: AppTypography.monoMd(
                                                  color: AppColors.brandNavy),
                                            ),
                                          ],
                                        ),
                                      ),
                                      _SoftPillBadge(
                                        label: _displayBookedStatus(p.status),
                                        backgroundColor:
                                            const Color(0xFFDCE6FF),
                                        textColor: AppColors.brandNavy,
                                      ),
                                    ],
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(
                                        height: 1,
                                        color: AppColors.outlineVariant),
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Booking Date',
                                              style: AppTypography.bodySm(
                                                  color: AppColors
                                                      .onSurfaceVariant),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              bookingDate,
                                              style: AppTypography.labelLg(
                                                  color: AppColors.brandNavy),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Booking Time',
                                              style: AppTypography.bodySm(
                                                  color: AppColors
                                                      .onSurfaceVariant),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              bookingTime.isEmpty
                                                  ? 'Recorded'
                                                  : bookingTime,
                                              style: AppTypography.labelLg(
                                                  color: AppColors.brandNavy),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 3. Deterministic QR Code Card
                            StitchCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 22),
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF4FF),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: QrImageView(
                                      data: p.qrPayload.isNotEmpty
                                          ? p.qrPayload
                                          : p.trackingId,
                                      size: 176,
                                      backgroundColor: const Color(0xFFEEF4FF),
                                      eyeStyle: const QrEyeStyle(
                                        eyeShape: QrEyeShape.square,
                                        color: AppColors.brandNavy,
                                      ),
                                      dataModuleStyle: const QrDataModuleStyle(
                                        dataModuleShape:
                                            QrDataModuleShape.square,
                                        color: AppColors.brandNavy,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    p.trackingId,
                                    style: AppTypography.monoMd(
                                        color: AppColors.primary),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Scan this QR code to identify and track the parcel.',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.bodySm(
                                        color: AppColors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 4. Parcel Summary Card
                            StitchCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Parcel Summary',
                                    style: AppTypography.titleMd(
                                        color: AppColors.brandNavy),
                                  ),
                                  const SizedBox(height: 12),
                                  SummaryPair(
                                    'From / Sender',
                                    p.sourceName.isNotEmpty
                                        ? p.sourceName
                                        : p.senderName,
                                  ),
                                  SummaryPair('To / Receiver', p.receiverName),
                                  SummaryPair('Total Number of Parcels',
                                      '${p.quantity}'),
                                  SummaryPair(
                                    'Parcel Description',
                                    p.description.isNotEmpty &&
                                            p.description.toLowerCase() !=
                                                p.productType.toLowerCase()
                                        ? '${p.productType} · ${p.description}'
                                        : p.productType,
                                  ),
                                  SummaryPair('Total Weight',
                                      '${p.weightKg.toStringAsFixed(1)} kg'),
                                  SummaryPair(
                                      'Destination / Hub', p.destinationName),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // 5. Generate Bill & Back to Dashboard
                            PrimaryButton(
                              label: 'Generate Bill',
                              icon: Icons.receipt_long_outlined,
                              isLoading: _navigatingToBill,
                              onPressed: _navigatingToBill
                                  ? null
                                  : () => _openGenerateBill(p),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: TextButton(
                                onPressed: _backToDashboard,
                                style: TextButton.styleFrom(
                                  backgroundColor: const Color(0xFFEEF4FF),
                                  foregroundColor: AppColors.brandNavy,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  'Back to Dashboard',
                                  style: AppTypography.labelLg(
                                      color: AppColors.brandNavy),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class ManagerParcelBillScreen extends StatefulWidget {
  const ManagerParcelBillScreen({super.key, this.parcelId});

  final String? parcelId;

  @override
  State<ManagerParcelBillScreen> createState() =>
      _ManagerParcelBillScreenState();
}

class _ManagerParcelBillScreenState extends State<ManagerParcelBillScreen> {
  ParcelBillModel? _bill;
  Uint8List? _cachedPdfBytes;
  bool _loading = true;
  bool _downloading = false;
  bool _printing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBill());
  }

  String get _resolvedParcelId =>
      widget.parcelId ?? context.read<AppState>().selectedParcel.id;

  Future<void> _loadBill({Map<String, dynamic>? updateBody}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bill = await context.read<AppState>().generateOrUpdateParcelBillAsync(
            _resolvedParcelId,
            body: updateBody,
          );
      if (!mounted) return;
      setState(() {
        _bill = bill;
        _cachedPdfBytes = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<Uint8List> _getOrFetchPdfBytes(ParcelBillModel bill) async {
    if (_cachedPdfBytes != null && _cachedPdfBytes!.isNotEmpty) {
      return _cachedPdfBytes!;
    }
    final bytes = await context
        .read<AppState>()
        .downloadParcelBillPdfBytesAsync(bill.parcelId);
    if (bytes.isEmpty) {
      throw Exception('Received an empty PDF document from the server.');
    }
    _cachedPdfBytes = bytes;
    return bytes;
  }

  Future<void> _handleDownloadPdf(ParcelBillModel bill) async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final bytes = await _getOrFetchPdfBytes(bill);
      final savedPath = await trySavePdfToDownloads(bytes, bill.pdfFilename);
      await Printing.sharePdf(bytes: bytes, filename: bill.pdfFilename);
      if (!mounted) return;
      final note = savedPath != null
          ? 'Saved ${bill.pdfFilename} ($savedPath)'
          : 'Downloaded ${bill.pdfFilename}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(note),
          backgroundColor: const Color(0xFF15803D),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF download failed: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  Future<void> _handlePrintBill(ParcelBillModel bill) async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final bytes = await _getOrFetchPdfBytes(bill);
      await Printing.layoutPdf(
        name: bill.pdfFilename,
        format: PdfPageFormat.a4,
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Print failed: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _printing = false);
      }
    }
  }

  void _backToParcelDetails(ParcelBillModel bill) {
    final state = context.read<AppState>();
    state.selectParcel(bill.parcelId);
    final route = state.currentRole == UserRole.admin
        ? AppRoutes.adminParcelDetails
        : AppRoutes.managerParcelDetails;
    Navigator.of(context).pushReplacementNamed(route);
  }

  Future<void> _openAdjustChargesSheet(ParcelBillModel bill) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AdjustBillChargesSheet(bill: bill),
    );
    if (result != null && mounted) {
      await _loadBill(updateBody: result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bill = _bill;
    final isPaid = (bill?.paymentStatus.toUpperCase() ?? 'PAID') == 'PAID';

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            WhiteAppHeader(
              title: 'Parcel Bill',
              trailing: bill == null
                  ? null
                  : IconButton(
                      tooltip: 'Update Charges & Payment Status',
                      icon: const Icon(Icons.tune_outlined,
                          color: AppColors.primary),
                      onPressed: () => _openAdjustChargesSheet(bill),
                    ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null || bill == null
                      ? _ErrorRetryCard(
                          message: _error ?? 'Failed to load parcel bill.',
                          onRetry: () => _loadBill(),
                        )
                      : ListView(
                          padding: const EdgeInsets.all(14),
                          children: [
                            // Main Consignment Bill Card
                            StitchCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // A. Company Header
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                              color: AppColors.outlineVariant),
                                        ),
                                        child: const Icon(
                                          Icons.inventory_2,
                                          color: Color(0xFFE09132),
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              bill.company.companyName,
                                              style: AppTypography.titleMd(
                                                  color: AppColors.brandNavy),
                                            ),
                                            if (bill
                                                .company.gstin.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                'GSTIN: ${bill.company.gstin}',
                                                style: AppTypography.labelSm(
                                                    color: AppColors
                                                        .onSurfaceVariant),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            'Bill Date',
                                            style: AppTypography.labelSm(
                                                color:
                                                    AppColors.onSurfaceVariant),
                                          ),
                                          Text(
                                            bill.billDate,
                                            style: AppTypography.labelMd(
                                                color: AppColors.brandNavy),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Reg. Office: ${bill.company.regOfficeAddress}\n'
                                    'Branch: ${bill.company.branchAddress}\n'
                                    'Ph: ${bill.company.contactNumbers}',
                                    style: AppTypography.bodySm(
                                        color: AppColors.onSurfaceVariant),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(
                                        height: 1,
                                        color: AppColors.outlineVariant),
                                  ),

                                  // B & C. Two-Column FROM & TO Cards
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: _PartyInfoBox(
                                            heading: 'FROM (Sender)',
                                            party: bill.sender,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: _PartyInfoBox(
                                            heading: 'TO (Receiver)',
                                            party: bill.receiver,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(
                                        height: 1,
                                        color: AppColors.outlineVariant),
                                  ),

                                  // D. LR Number, Tracking ID, Date/Time, Status & QR
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        'LR Number',
                                                        style: AppTypography.labelSm(
                                                            color: AppColors
                                                                .onSurfaceVariant),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        bill.lrNumber,
                                                        style: AppTypography
                                                            .titleMd(
                                                                color: AppColors
                                                                    .brandNavy),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        'Tracking ID',
                                                        style: AppTypography.labelSm(
                                                            color: AppColors
                                                                .onSurfaceVariant),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        bill.trackingId,
                                                        style: AppTypography
                                                            .monoSm(
                                                                color: AppColors
                                                                    .primary),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 10),
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        'Booking Date & Time',
                                                        style: AppTypography.labelSm(
                                                            color: AppColors
                                                                .onSurfaceVariant),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        '${bill.bookingDate} · ${bill.bookingTime}',
                                                        style: AppTypography
                                                            .labelMd(
                                                                color: AppColors
                                                                    .brandNavy),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        'Status',
                                                        style: AppTypography.labelSm(
                                                            color: AppColors
                                                                .onSurfaceVariant),
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Wrap(
                                                        spacing: 5,
                                                        runSpacing: 4,
                                                        children: [
                                                          _SoftPillBadge(
                                                            label: bill
                                                                .paymentStatus,
                                                            backgroundColor: isPaid
                                                                ? const Color(
                                                                    0xFFDCFCE7)
                                                                : const Color(
                                                                    0xFFFEF3C7),
                                                            textColor: isPaid
                                                                ? const Color(
                                                                    0xFF15803D)
                                                                : const Color(
                                                                    0xFFB45309),
                                                          ),
                                                          _SoftPillBadge(
                                                            label: bill
                                                                .parcelStatus,
                                                            backgroundColor:
                                                                const Color(
                                                                    0xFFDCE6FF),
                                                            textColor: AppColors
                                                                .brandNavy,
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F6FD),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                              color: AppColors.outlineVariant),
                                        ),
                                        child: Column(
                                          children: [
                                            QrImageView(
                                              data: bill.qrPayload.isNotEmpty
                                                  ? bill.qrPayload
                                                  : bill.trackingId,
                                              size: 64,
                                              eyeStyle: const QrEyeStyle(
                                                eyeShape: QrEyeShape.square,
                                                color: AppColors.brandNavy,
                                              ),
                                              dataModuleStyle:
                                                  const QrDataModuleStyle(
                                                dataModuleShape:
                                                    QrDataModuleShape.square,
                                                color: AppColors.brandNavy,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Scan QR',
                                              style: AppTypography.labelSm(
                                                  color: AppColors.brandNavy),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),

                                  // E. Parcel Details Table
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                          color: AppColors.outlineVariant),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      children: [
                                        Container(
                                          color: const Color(0xFFEBF2FC),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 8),
                                          child: Row(
                                            children: [
                                              SizedBox(
                                                width: 64,
                                                child: Text(
                                                  'Weight\nKg.',
                                                  style: AppTypography.labelMd(
                                                      color:
                                                          AppColors.brandNavy),
                                                ),
                                              ),
                                              SizedBox(
                                                width: 64,
                                                child: Text(
                                                  'No. of\nParcels',
                                                  style: AppTypography.labelMd(
                                                      color:
                                                          AppColors.brandNavy),
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  'Description',
                                                  style: AppTypography.labelMd(
                                                      color:
                                                          AppColors.brandNavy),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        ...bill.items.map(
                                          (it) => Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 9),
                                            decoration: const BoxDecoration(
                                              border: Border(
                                                top: BorderSide(
                                                    color: AppColors
                                                        .outlineVariant),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                SizedBox(
                                                  width: 64,
                                                  child: Text(
                                                    it.weightKg
                                                        .toStringAsFixed(1),
                                                    style: AppTypography.bodySm(
                                                        color: AppColors
                                                            .brandNavy),
                                                  ),
                                                ),
                                                SizedBox(
                                                  width: 64,
                                                  child: Text(
                                                    '${it.quantity}',
                                                    style: AppTypography.bodySm(
                                                        color: AppColors
                                                            .brandNavy),
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    it.description,
                                                    style: AppTypography.bodySm(
                                                        color: AppColors
                                                            .brandNavy),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Total Weight: ${bill.totalWeightKg.toStringAsFixed(1)} kg',
                                        style: AppTypography.labelMd(
                                            color: AppColors.brandNavy),
                                      ),
                                      Text(
                                        'Total Number of Parcels: ${bill.totalParcels}',
                                        style: AppTypography.labelMd(
                                            color: AppColors.brandNavy),
                                      ),
                                    ],
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(
                                        height: 1,
                                        color: AppColors.outlineVariant),
                                  ),

                                  // F. Charges Breakdown
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Charges Breakdown',
                                        style: AppTypography.titleMd(
                                            color: AppColors.brandNavy),
                                      ),
                                      _SoftPillBadge(
                                        label: bill.paymentStatus,
                                        backgroundColor: isPaid
                                            ? const Color(0xFFDCFCE7)
                                            : const Color(0xFFFEF3C7),
                                        textColor: isPaid
                                            ? const Color(0xFF15803D)
                                            : const Color(0xFFB45309),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  _ChargeLineRow('Freight Charges',
                                      bill.charges.freightCharge),
                                  _ChargeLineRow('Loading Charges',
                                      bill.charges.loadingCharge),
                                  _ChargeLineRow('Unloading Charges',
                                      bill.charges.unloadingCharge),
                                  _ChargeLineRow('Pick Up Charges',
                                      bill.charges.pickupCharge),
                                  _ChargeLineRow('Door Delivery Charges',
                                      bill.charges.doorDeliveryCharge),
                                  _ChargeLineRow('Other Charges',
                                      bill.charges.otherCharge),
                                  _ChargeLineRow('Additional Charges',
                                      bill.charges.additionalCharge),
                                  Container(
                                    margin:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F6FD),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Subtotal',
                                          style: AppTypography.labelMd(
                                              color: AppColors.brandNavy),
                                        ),
                                        Text(
                                          _formatInrCurrency(
                                              bill.charges.subtotal),
                                          style: AppTypography.labelMd(
                                              color: AppColors.brandNavy),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _ChargeLineRow(
                                      'Discount', bill.charges.discountAmount),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 11),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCE6FF),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Grand Total',
                                          style: AppTypography.titleMd(
                                              color: AppColors.brandNavy),
                                        ),
                                        Text(
                                          _formatInrCurrency(
                                              bill.charges.grandTotal),
                                          style: AppTypography.titleLg(
                                              color: AppColors.brandNavy),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(
                                        height: 1,
                                        color: AppColors.outlineVariant),
                                  ),

                                  // G. Terms & Conditions
                                  Text(
                                    'Terms & Conditions',
                                    style: AppTypography.labelLg(
                                        color: AppColors.brandNavy),
                                  ),
                                  const SizedBox(height: 6),
                                  ...bill.terms.asMap().entries.map(
                                        (entry) => Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 4),
                                          child: Text(
                                            '${entry.key + 1}. ${entry.value}',
                                            style: AppTypography.bodySm(
                                                color:
                                                    AppColors.onSurfaceVariant),
                                          ),
                                        ),
                                      ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Divider(
                                        height: 1,
                                        color: AppColors.outlineVariant),
                                  ),

                                  // H. Bill Footer
                                  Center(
                                    child: Column(
                                      children: [
                                        Text(
                                          'Total Amount in Words: ${bill.amountInWords}',
                                          textAlign: TextAlign.center,
                                          style: AppTypography.labelMd(
                                              color: AppColors.brandNavy),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Computer Generated Bill',
                                          textAlign: TextAlign.center,
                                          style: AppTypography.labelMd(
                                              color: AppColors.brandNavy),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'This bill does not require a physical signature.',
                                          textAlign: TextAlign.center,
                                          style: AppTypography.bodySm(
                                              color:
                                                  AppColors.onSurfaceVariant),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${bill.company.companyName} · Ph: ${bill.company.contactNumbers}',
                                          textAlign: TextAlign.center,
                                          style: AppTypography.bodySm(
                                              color:
                                                  AppColors.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Bottom Actions: Download PDF & Print Bill
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _downloading
                                        ? null
                                        : () => _handleDownloadPdf(bill),
                                    icon: _downloading
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.picture_as_pdf_outlined,
                                            size: 18),
                                    label: Text(_downloading
                                        ? 'Saving...'
                                        : 'Download PDF'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _printing
                                        ? null
                                        : () => _handlePrintBill(bill),
                                    icon: _printing
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2),
                                          )
                                        : const Icon(Icons.print_outlined,
                                            size: 18),
                                    label: Text(
                                        _printing ? 'Opening...' : 'Print Bill'),
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: const Color(0xFFEEF4FF),
                                      foregroundColor: AppColors.brandNavy,
                                      side: const BorderSide(
                                          color: AppColors.outlineVariant),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: TextButton(
                                onPressed: () => _backToParcelDetails(bill),
                                child: Text(
                                  'Back to Parcel Details',
                                  style: AppTypography.labelLg(
                                      color: AppColors.primary),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SoftPillBadge extends StatelessWidget {
  const _SoftPillBadge({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTypography.labelSm(color: textColor),
      ),
    );
  }
}

class _PartyInfoBox extends StatelessWidget {
  const _PartyInfoBox({
    required this.heading,
    required this.party,
  });

  final String heading;
  final ParcelBillPartyModel party;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F6FD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: AppTypography.labelMd(color: AppColors.primary),
          ),
          const SizedBox(height: 4),
          Text(
            party.primaryName,
            style: AppTypography.labelLg(color: AppColors.brandNavy),
          ),
          const SizedBox(height: 2),
          Text(
            'Contact: ${party.contactPerson}',
            style: AppTypography.labelSm(color: AppColors.brandNavy),
          ),
          const SizedBox(height: 2),
          Text(
            'Ph: ${party.phone}',
            style: AppTypography.bodySm(color: AppColors.onSurfaceVariant),
          ),
          if (party.address.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              party.address,
              style: AppTypography.bodySm(color: AppColors.onSurfaceVariant),
            ),
          ],
          const Spacer(),
          const SizedBox(height: 4),
          Text(
            party.hubOrBranch,
            style: AppTypography.labelSm(color: AppColors.brandNavy),
          ),
        ],
      ),
    );
  }
}

class _ChargeLineRow extends StatelessWidget {
  const _ChargeLineRow(this.label, this.amount);

  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTypography.bodySm(color: AppColors.onSurfaceVariant),
          ),
          Text(
            _formatInrCurrency(amount),
            style: AppTypography.labelMd(color: AppColors.brandNavy),
          ),
        ],
      ),
    );
  }
}

class _ErrorRetryCard extends StatelessWidget {
  const _ErrorRetryCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: StitchCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.danger, size: 36),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMd(color: AppColors.brandNavy),
              ),
              const SizedBox(height: 14),
              PrimaryButton(
                label: 'Retry',
                icon: Icons.refresh,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdjustBillChargesSheet extends StatefulWidget {
  const _AdjustBillChargesSheet({required this.bill});

  final ParcelBillModel bill;

  @override
  State<_AdjustBillChargesSheet> createState() =>
      _AdjustBillChargesSheetState();
}

class _AdjustBillChargesSheetState extends State<_AdjustBillChargesSheet> {
  late String _paymentStatus;
  late final TextEditingController _freightCtrl;
  late final TextEditingController _loadingCtrl;
  late final TextEditingController _unloadingCtrl;
  late final TextEditingController _pickupCtrl;
  late final TextEditingController _doorCtrl;
  late final TextEditingController _otherCtrl;
  late final TextEditingController _additionalCtrl;
  late final TextEditingController _discountCtrl;

  @override
  void initState() {
    super.initState();
    final c = widget.bill.charges;
    _paymentStatus = widget.bill.paymentStatus.toUpperCase();
    if (!const ['PAID', 'TO PAY', 'UNPAID'].contains(_paymentStatus)) {
      _paymentStatus = 'PAID';
    }
    _freightCtrl =
        TextEditingController(text: c.freightCharge.toStringAsFixed(2));
    _loadingCtrl =
        TextEditingController(text: c.loadingCharge.toStringAsFixed(2));
    _unloadingCtrl =
        TextEditingController(text: c.unloadingCharge.toStringAsFixed(2));
    _pickupCtrl =
        TextEditingController(text: c.pickupCharge.toStringAsFixed(2));
    _doorCtrl =
        TextEditingController(text: c.doorDeliveryCharge.toStringAsFixed(2));
    _otherCtrl = TextEditingController(text: c.otherCharge.toStringAsFixed(2));
    _additionalCtrl =
        TextEditingController(text: c.additionalCharge.toStringAsFixed(2));
    _discountCtrl =
        TextEditingController(text: c.discountAmount.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _freightCtrl.dispose();
    _loadingCtrl.dispose();
    _unloadingCtrl.dispose();
    _pickupCtrl.dispose();
    _doorCtrl.dispose();
    _otherCtrl.dispose();
    _additionalCtrl.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  double _parseNonNeg(TextEditingController c) {
    final v = double.tryParse(c.text.trim()) ?? 0.0;
    return v < 0 ? 0.0 : v;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Update Bill Charges & Payment',
                style: AppTypography.titleMd(color: AppColors.brandNavy)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _paymentStatus,
              decoration: const InputDecoration(labelText: 'Payment Status'),
              items: const [
                DropdownMenuItem(value: 'PAID', child: Text('PAID')),
                DropdownMenuItem(value: 'TO PAY', child: Text('TO PAY')),
                DropdownMenuItem(value: 'UNPAID', child: Text('UNPAID')),
              ],
              onChanged: (v) =>
                  setState(() => _paymentStatus = v ?? _paymentStatus),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _numField('Freight (₹)', _freightCtrl)),
                const SizedBox(width: 10),
                Expanded(child: _numField('Loading (₹)', _loadingCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _numField('Unloading (₹)', _unloadingCtrl)),
                const SizedBox(width: 10),
                Expanded(child: _numField('Pick Up (₹)', _pickupCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _numField('Door Delivery (₹)', _doorCtrl)),
                const SizedBox(width: 10),
                Expanded(child: _numField('Other (₹)', _otherCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _numField('Additional (₹)', _additionalCtrl)),
                const SizedBox(width: 10),
                Expanded(child: _numField('Discount (₹)', _discountCtrl)),
              ],
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Recalculate & Save Bill',
              icon: Icons.check,
              onPressed: () {
                Navigator.of(context).pop(<String, dynamic>{
                  'updateCharges': true,
                  'paymentStatus': _paymentStatus,
                  'freightCharge': _parseNonNeg(_freightCtrl),
                  'loadingCharge': _parseNonNeg(_loadingCtrl),
                  'unloadingCharge': _parseNonNeg(_unloadingCtrl),
                  'pickupCharge': _parseNonNeg(_pickupCtrl),
                  'doorDeliveryCharge': _parseNonNeg(_doorCtrl),
                  'otherCharge': _parseNonNeg(_otherCtrl),
                  'additionalCharge': _parseNonNeg(_additionalCtrl),
                  'discountAmount': _parseNonNeg(_discountCtrl),
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _numField(String label, TextEditingController ctrl) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
    );
  }
}
