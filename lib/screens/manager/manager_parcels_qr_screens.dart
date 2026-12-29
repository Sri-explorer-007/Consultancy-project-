import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/constants/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/common_widgets.dart';
import '../admin/admin_parcels_reports_settings_screens.dart';

class ManagerParcelsScreen extends StatefulWidget {
  const ManagerParcelsScreen({super.key});

  @override
  State<ManagerParcelsScreen> createState() => _ManagerParcelsScreenState();
}

class _ManagerParcelsScreenState extends State<ManagerParcelsScreen> {
  String _filter = 'all';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final parcels = state.visibleParcels.where((p) {
      final q = _query.trim().toLowerCase();
      final matchQ = q.isEmpty ||
          p.trackingId.toLowerCase().contains(q) ||
          p.senderName.toLowerCase().contains(q) ||
          p.receiverName.toLowerCase().contains(q);
      final lower = p.status.toLowerCase();
      final matchF = switch (_filter) {
        'pending' => lower == 'pending' ||
            lower == 'order placed' ||
            lower == 'assigned' ||
            lower == 'packed' ||
            lower == 'collected',
        'in-transit' => lower == 'in transit' || lower == 'dispatched',
        'delivered' => lower.contains('deliver'),
        _ => true,
      };
      return matchQ && matchF;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.manager, activeIndex: 1),
      body: MobileFrame(
        child: Column(
          children: [
            WhiteAppHeader(
              title: 'Parcels',
              showBack: false,
              trailing: IconButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.managerQrScanner),
                icon:
                    const Icon(Icons.qr_code_scanner, color: AppColors.primary),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Search by Tracking ID...',
                      prefixIcon: Icon(Icons.search, color: AppColors.outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        PillFilterChip(
                          label: 'All',
                          active: _filter == 'all',
                          onTap: () => setState(() => _filter = 'all'),
                        ),
                        const SizedBox(width: 8),
                        PillFilterChip(
                          label: 'Pending',
                          active: _filter == 'pending',
                          onTap: () => setState(() => _filter = 'pending'),
                        ),
                        const SizedBox(width: 8),
                        PillFilterChip(
                          label: 'In Transit',
                          active: _filter == 'in-transit',
                          onTap: () => setState(() => _filter = 'in-transit'),
                        ),
                        const SizedBox(width: 8),
                        PillFilterChip(
                          label: 'Delivered',
                          active: _filter == 'delivered',
                          onTap: () => setState(() => _filter = 'delivered'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...parcels.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: StitchCard(
                          radius: 12,
                          padding: const EdgeInsets.all(14),
                          onTap: () {
                            state.selectParcel(p.id);
                            Navigator.of(context)
                                .pushNamed(AppRoutes.managerParcelDetails);
                          },
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.inventory_2_outlined,
                                    color: AppColors.primary),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.trackingId,
                                        style: AppTypography.monoMd(
                                            color: AppColors.brandNavy)),
                                    Text(p.updatedAt,
                                        style: AppTypography.bodySm(
                                            color: AppColors.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                              StatusBadge(label: p.status),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ManagerParcelDetailsScreen extends StatelessWidget {
  const ManagerParcelDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final p = state.selectedParcel;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            CobaltHeader(
              title: 'Parcel Details',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StitchCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.inventory_2_outlined,
                              color: AppColors.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(p.trackingId,
                                      style: AppTypography.monoMd(
                                          color: AppColors.brandNavy)),
                                  StatusBadge(label: p.status),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('${p.status} on ${p.updatedAt}',
                                  style: AppTypography.bodySm(
                                      color: AppColors.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _CardInfo(Icons.person, 'Sender Details', p.senderName,
                      p.senderMobile, true),
                  const SizedBox(height: 12),
                  _CardInfo(Icons.person, 'Receiver Details', p.receiverName,
                      p.receiverMobile, true),
                  const SizedBox(height: 12),
                  _CardInfo(
                      Icons.inventory_2_outlined,
                      'Parcel Info',
                      '${p.productType} • ${p.weightKg} kg',
                      p.dimensionsCm,
                      false),
                  const SizedBox(height: 12),
                  StitchCard(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title:
                            Text(p.trackingId, style: AppTypography.monoMd()),
                        content: SizedBox(
                          width: 220,
                          height: 220,
                          child: Center(
                              child: QrImageView(data: p.qrPayload, size: 200)),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.successContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.qr_code_2,
                              color: AppColors.onSuccessContainer),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Shop Confirmation & Packing QR',
                                  style: AppTypography.labelMd(
                                      color: AppColors.onSurfaceVariant)),
                              Text('Shop Confirmed Order',
                                  style: AppTypography.titleMd(
                                      color: AppColors.brandNavy)),
                              Text('Packed & QR generated for ${p.trackingId}',
                                  style: AppTypography.bodySm(
                                      color: AppColors.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        const StatusBadge(label: 'QR Ready'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Status History',
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        const SizedBox(height: 10),
                        ...p.history.take(4).map((h) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Icon(
                                          h.qrScanned
                                              ? Icons.qr_code_scanner
                                              : Icons.check_circle,
                                          size: 18,
                                          color: AppColors.success,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(h.status,
                                              style: AppTypography.bodyMd(
                                                  color: AppColors.brandNavy),
                                              overflow: TextOverflow.ellipsis),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    h.timestamp.split('•').last.trim(),
                                    style: AppTypography.bodySm(
                                        color: AppColors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  PrimaryButton(
                    label: 'Generate / View Bill',
                    icon: Icons.receipt_long_outlined,
                    onPressed: () => Navigator.of(context).pushNamed(
                      AppRoutes.managerParcelBill,
                      arguments: p.id,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context)
                        .pushNamed(AppRoutes.managerTrackParcel),
                    icon: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: Text(
                      'Track Parcel',
                      style: AppTypography.labelLg(color: AppColors.brandNavy),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFEEF4FF),
                      foregroundColor: AppColors.brandNavy,
                      side: const BorderSide(color: AppColors.outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardInfo extends StatelessWidget {
  const _CardInfo(
      this.icon, this.title, this.primary, this.secondary, this.circle);
  final IconData icon;
  final String title;
  final String primary;
  final String secondary;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return StitchCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              shape: circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: circle ? null : BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: AppTypography.labelMd(
                        color: AppColors.onSurfaceVariant)),
                Text(primary,
                    style: AppTypography.titleMd(color: AppColors.brandNavy)),
                Text(secondary,
                    style: AppTypography.bodySm(
                        color: AppColors.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ManagerQrScannerScreen extends StatefulWidget {
  const ManagerQrScannerScreen({super.key});

  @override
  State<ManagerQrScannerScreen> createState() => _ManagerQrScannerScreenState();
}

class _ManagerQrScannerScreenState extends State<ManagerQrScannerScreen> {
  MobileScannerController? _scannerCtrl;
  bool _flashOn = false;
  bool _verifying = false;
  final _manualCtrl = TextEditingController();
  String? _error;

  bool get _cameraSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (_cameraSupported) {
      _scannerCtrl = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _scannerCtrl?.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  Future<void> _openParcel([String? code]) async {
    if (_verifying) return;
    final state = context.read<AppState>();
    final query = (code ?? _manualCtrl.text).trim();
    if (query.isEmpty) {
      setState(() => _error = 'Scan a parcel QR code or enter a Tracking ID.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    final res = await state.verifyQrPayload(query);
    if (!mounted) return;
    if (!res.verified || res.parcel == null) {
      setState(() {
        _verifying = false;
        _error = res.errorMessage ?? 'Tracking ID "$query" not found.';
      });
      return;
    }
    setState(() => _verifying = false);
    state.selectParcel(res.parcel!.id);
    Navigator.of(context).pushReplacementNamed(AppRoutes.managerParcelDetails);
  }

  Future<void> _toggleTorch() async {
    if (_scannerCtrl != null) {
      try {
        await _scannerCtrl!.toggleTorch();
      } catch (_) {}
    }
    if (mounted) {
      setState(() => _flashOn = !_flashOn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parcels = context.watch<AppState>().visibleParcels;
    return Scaffold(
      backgroundColor: AppColors.darkSurface,
      body: MobileFrame(
        backgroundColor: AppColors.darkSurface,
        child: SafeArea(
          child: Column(
            children: [
              // Top Camera Bar
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back, size: 18),
                      label: const Text('Back'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.darkSurfaceContainerHigh,
                        foregroundColor: AppColors.darkOnSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9999),
                        ),
                      ),
                    ),
                    Text('Scan Parcel QR',
                        style: AppTypography.titleLg(
                            color: AppColors.darkOnSurface)),
                    IconButton(
                      onPressed: _toggleTorch,
                      icon: Icon(
                        _flashOn ? Icons.flash_on : Icons.flash_off,
                        color: AppColors.darkOnSurface,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.darkSurfaceContainerHigh,
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    children: [
                      QrCameraViewfinder(
                        controller: _scannerCtrl,
                        isVerifying: _verifying,
                        subtitle:
                            'Align parcel QR code within frame to view details',
                        onCodeDetected: _openParcel,
                      ),
                      const SizedBox(height: 16),
                      StitchCard(
                        radius: 24,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Or enter Tracking ID / QR Payload',
                                style: AppTypography.labelMd(
                                    color: AppColors.brandNavy)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _manualCtrl,
                              style: AppTypography.monoMd(
                                  color: AppColors.brandNavy),
                              decoration: const InputDecoration(
                                hintText: 'e.g. #SVK_MPT_000001',
                              ),
                            ),
                            if (parcels.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: parcels
                                    .take(3)
                                    .map(
                                      (p) => ActionChip(
                                        label: Text(p.trackingId,
                                            style: AppTypography.monoSm()),
                                        onPressed: () =>
                                            _openParcel(p.qrPayload),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                            if (_error != null) ...[
                              const SizedBox(height: 8),
                              InlineBanner(message: _error!, isError: true),
                            ],
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: TextButton(
                                onPressed: _verifying
                                    ? null
                                    : () => _openParcel(_manualCtrl.text),
                                style: TextButton.styleFrom(
                                  backgroundColor:
                                      AppColors.surfaceContainerLow,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                    _verifying
                                        ? 'Verifying...'
                                        : 'Verify & View Parcel Details',
                                    style: AppTypography.labelLg(
                                        color: AppColors.brandNavy)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ManagerTrackParcelScreen extends StatelessWidget {
  const ManagerTrackParcelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final parcel = context.watch<AppState>().selectedParcel;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            CobaltHeader(
              title: 'Track Parcel',
              curved: true,
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ParcelTimelineCard(parcel: parcel),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
