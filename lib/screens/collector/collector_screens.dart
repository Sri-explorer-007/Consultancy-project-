import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/common_widgets.dart';

class CollectorDashboardScreen extends StatelessWidget {
  const CollectorDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final u = state.currentUser;
    final orders = state.visibleParcels;
    final completed =
        orders.where((p) => p.status.toLowerCase().contains('deliver')).length;
    final pending = orders.length - completed;
    final inTransit = orders
        .where((p) => p.status == 'In Transit' || p.status == 'Dispatched')
        .length;
    final progress = orders.isEmpty ? 0.0 : completed / orders.length;
    final notifs = state.notificationsForRole(UserRole.collector);

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.collector, activeIndex: 0),
      body: MobileFrame(
        child: Column(
          children: [
            // Top Curved Cobalt Header
            Container(
              decoration: const BoxDecoration(
                color: AppColors.primary,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.delivery_dining,
                                color: Colors.white, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(u?.name ?? 'Aravind S.',
                                  style: AppTypography.titleLg(
                                      color: Colors.white)),
                              Text(
                                'Mgr: ${u?.parentManagerName ?? 'Karthik R.'}',
                                style: AppTypography.labelSm(
                                    color: AppColors.primaryContainer),
                              ),
                            ],
                          ),
                        ],
                      ),
                      NotificationBellButton(
                        count: notifs.length,
                        onTap: () => Navigator.of(context)
                            .pushNamed(AppRoutes.collectorNotifications),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            Expanded(
              child: Transform.translate(
                offset: const Offset(0, -14),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    // Progress Card
                    StitchCard(
                      child: Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(9999),
                            child: LinearProgressIndicator(
                              value: progress.clamp(0.15, 1.0),
                              minHeight: 10,
                              backgroundColor: AppColors.surfaceContainerLow,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: KpiTile(
                                  icon: Icons.assignment_outlined,
                                  value: '${orders.length}',
                                  label: 'Assigned',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: KpiTile(
                                  icon: Icons.check_circle_outline,
                                  value: '$completed',
                                  label: 'Completed',
                                  backgroundColor: AppColors.successContainer,
                                  contentColor: AppColors.onSuccessContainer,
                                  iconColor: AppColors.onSuccessContainer,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: KpiTile(
                                  icon: Icons.schedule,
                                  value: '$pending',
                                  label: 'Pending',
                                  backgroundColor: AppColors.warningContainer,
                                  contentColor: AppColors.onWarningContainer,
                                  iconColor: AppColors.onWarningContainer,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // In-Transit & Quick Scan Bar
                    Row(
                      children: [
                        Expanded(
                          child: StitchCard(
                            color: AppColors.surfaceContainerLow,
                            padding: const EdgeInsets.all(14),
                            onTap: () => Navigator.of(context)
                                .pushReplacementNamed(
                                    AppRoutes.collectorMyOrders),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: AppColors.infoContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Icons.local_shipping,
                                      color: AppColors.onInfoContainer),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('$inTransit',
                                          style: AppTypography.headlineMd(
                                              color: AppColors.brandNavy)),
                                      Text('In-Transit Orders',
                                          style: AppTypography.bodySm(
                                              color:
                                                  AppColors.onSurfaceVariant),
                                          overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StitchCard(
                            color: AppColors.primary,
                            borderColor: AppColors.primary,
                            padding: const EdgeInsets.all(14),
                            onTap: () => Navigator.of(context)
                                .pushReplacementNamed(
                                    AppRoutes.collectorQrScanner),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Icons.qr_code_scanner,
                                      color: Colors.white),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Scan QR',
                                          style: AppTypography.titleMd(
                                              color: Colors.white)),
                                      Text('Update Stage',
                                          style: AppTypography.labelSm(
                                              color:
                                                  AppColors.primaryContainer)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // My Assigned Orders
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text('My Assigned Orders',
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.titleMd(
                                  color: AppColors.brandNavy)),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => Navigator.of(context)
                              .pushReplacementNamed(
                                  AppRoutes.collectorMyOrders),
                          child: Row(
                            children: [
                              Text('View All',
                                  style: AppTypography.labelMd(
                                      color: AppColors.primary)),
                              const SizedBox(width: 4),
                              const Icon(Icons.arrow_forward,
                                  size: 16, color: AppColors.primary),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...orders.take(3).map((p) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _CollectorOrderCard(
                            parcel: p,
                            showActions: true,
                          ),
                        )),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectorOrderCard extends StatelessWidget {
  const _CollectorOrderCard({
    required this.parcel,
    this.showActions = false,
  });

  final ParcelModel parcel;
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return StitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(parcel.trackingId,
                      style: AppTypography.monoMd(color: AppColors.brandNavy)),
                  Text('Parcel ID: ${parcel.parcelCode}',
                      style: AppTypography.labelSm(
                          color: AppColors.onSurfaceVariant)),
                ],
              ),
              StatusBadge(label: parcel.status),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniPair('Shop / Sender', parcel.senderName),
              ),
              Expanded(
                child: _MiniPair('Receiver', parcel.receiverName),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MiniPair('Destination', parcel.destinationName),
              ),
              Expanded(
                child: _MiniPair(
                  'Category • Qty • Wt',
                  '${parcel.category.split(' ').first} • ${parcel.quantity} • ${parcel.weightKg} kg',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (showActions)
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () {
                      state.selectParcel(parcel.id);
                      Navigator.of(context)
                          .pushNamed(AppRoutes.collectorOrderDetails);
                    },
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.surfaceContainerLow,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text('View Details',
                        style: AppTypography.labelMd(color: AppColors.primary)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      state.selectParcel(parcel.id);
                      Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.collectorQrScanner);
                    },
                    icon: const Icon(Icons.qr_code_scanner, size: 16),
                    label: Text('Scan QR',
                        style: AppTypography.labelMd(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () {
                  state.selectParcel(parcel.id);
                  Navigator.of(context)
                      .pushNamed(AppRoutes.collectorOrderDetails);
                },
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.surfaceContainerLow,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text('View Details',
                    style: AppTypography.labelMd(color: AppColors.primary)),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniPair extends StatelessWidget {
  const _MiniPair(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppTypography.bodySm(color: AppColors.onSurfaceVariant)),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelMd(color: AppColors.brandNavy),
        ),
      ],
    );
  }
}

class CollectorNotificationsScreen extends StatelessWidget {
  const CollectorNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final items = state.notificationsForRole(UserRole.collector);

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            WhiteAppHeader(
              title: 'Collector Notifications',
              trailing: IconButton(
                onPressed: () => state.clearNotifications(UserRole.collector),
                icon: const Icon(Icons.delete_outline,
                    color: AppColors.brandNavy),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text('All notifications cleared.',
                          style: AppTypography.bodyMd(
                              color: AppColors.onSurfaceVariant)),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final n = items[i];
                        final (bg, fg, icon) = switch (n.category) {
                          'qr' => (
                              AppColors.infoContainer,
                              AppColors.onInfoContainer,
                              Icons.qr_code_scanner
                            ),
                          'success' => (
                              AppColors.successContainer,
                              AppColors.onSuccessContainer,
                              Icons.check_circle
                            ),
                          'warning' => (
                              AppColors.warningContainer,
                              AppColors.onWarningContainer,
                              Icons.schedule
                            ),
                          _ => (
                              AppColors.primaryContainer,
                              AppColors.primary,
                              Icons.assignment_ind
                            ),
                        };
                        return StitchCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () {
                            if (n.trackingId != null) {
                              final p = state
                                  .findParcelByCodeOrTracking(n.trackingId!);
                              if (p != null) {
                                state.selectParcel(p.id);
                                Navigator.of(context)
                                    .pushNamed(AppRoutes.collectorOrderDetails);
                              }
                            }
                          },
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                    color: bg, shape: BoxShape.circle),
                                child: Icon(icon, color: fg, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(n.title,
                                        style: AppTypography.titleMd(
                                            color: AppColors.brandNavy)),
                                    const SizedBox(height: 2),
                                    Text(n.subtitle,
                                        style: AppTypography.bodySm(
                                            color: AppColors.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                              Text(n.timestamp,
                                  style: AppTypography.bodySm(
                                      color: AppColors.onSurfaceVariant)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class CollectorMyOrdersScreen extends StatefulWidget {
  const CollectorMyOrdersScreen({super.key});

  @override
  State<CollectorMyOrdersScreen> createState() =>
      _CollectorMyOrdersScreenState();
}

class _CollectorMyOrdersScreenState extends State<CollectorMyOrdersScreen> {
  String _statusFilter = 'all';
  String _query = '';

  static const _filters = [
    'all',
    'Assigned',
    'Packed',
    'Dispatched',
    'In Transit',
    'Delivered',
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final all = state.visibleParcels;
    final filtered = all.where((p) {
      final q = _query.trim().toLowerCase();
      final matchQ = q.isEmpty ||
          p.trackingId.toLowerCase().contains(q) ||
          p.senderName.toLowerCase().contains(q) ||
          p.receiverName.toLowerCase().contains(q);
      final matchS = _statusFilter == 'all' ||
          p.status.toLowerCase() == _statusFilter.toLowerCase();
      return matchQ && matchS;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.collector, activeIndex: 1),
      body: MobileFrame(
        child: Column(
          children: [
            CobaltHeader(
              title: 'My Assigned Orders',
              leading: const SizedBox.shrink(),
              trailing: IconButton(
                onPressed: () => Navigator.of(context)
                    .pushReplacementNamed(AppRoutes.collectorQrScanner),
                icon: const Icon(Icons.qr_code_scanner, color: Colors.white),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Search Tracking ID, shop, or receiver...',
                      prefixIcon: Icon(Icons.search, color: AppColors.outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _filters.map((f) {
                        final active = f == _statusFilter;
                        final label = f == 'all' ? 'All (${all.length})' : f;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () => setState(() => _statusFilter = f),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: active
                                    ? AppColors.primary
                                    : AppColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(9999),
                              ),
                              child: Text(
                                label,
                                style: AppTypography.labelSm(
                                  color: active
                                      ? Colors.white
                                      : AppColors.brandNavy,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...filtered.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _CollectorOrderCard(parcel: p),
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

class CollectorOrderDetailsScreen extends StatelessWidget {
  const CollectorOrderDetailsScreen({super.key});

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
              title: 'Order Details',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StitchCard(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Tracking ID', style: AppTypography.labelSm()),
                            Text(p.trackingId,
                                style: AppTypography.monoMd(
                                    color: AppColors.brandNavy)),
                            Text('Parcel ID: ${p.parcelCode}',
                                style: AppTypography.bodySm(
                                    color: AppColors.onSurfaceVariant)),
                          ],
                        ),
                        StatusBadge(label: p.status),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sender & Shop Details',
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                                child: _MiniPair('Shop Name', p.senderName)),
                            Expanded(
                                child:
                                    _MiniPair('Sender Mobile', p.senderMobile)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _MiniPair('Sender Address', p.senderAddress),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Receiver & Destination',
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                                child:
                                    _MiniPair('Receiver Name', p.receiverName)),
                            Expanded(
                                child: _MiniPair(
                                    'Receiver Mobile', p.receiverMobile)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _MiniPair('Destination Hub',
                            '${p.destinationName} • ${p.destinationAddress}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Parcel Details',
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                                child: _MiniPair('Description', p.description)),
                            Expanded(child: _MiniPair('Category', p.category)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                                child: _MiniPair('Qty • Weight',
                                    '${p.quantity} Boxes • ${p.weightKg} kg')),
                            Expanded(
                                child: _MiniPair('Dimensions', p.dimensionsCm)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _MiniPair('Bill Amount', '₹${p.totalCharge.toInt()}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  StitchCard(
                    color: AppColors.surfaceContainerLow,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Assignment Details',
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                                child: _MiniPair(
                                    'Assigned Manager', p.managerName)),
                            Expanded(
                                child: _MiniPair(
                                    'Assigned Collector', p.collectorName)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _MiniPair('Assigned Date', p.createdAt),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('QR Scan History',
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        const SizedBox(height: 8),
                        ...p.history.map((h) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    margin: const EdgeInsets.only(top: 4),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(h.status,
                                            style: AppTypography.labelMd(
                                                color: AppColors.brandNavy)),
                                        Text(
                                          '${h.timestamp} • ${h.location} • ${h.actorName}',
                                          style: AppTypography.bodySm(
                                              color:
                                                  AppColors.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  PrimaryButton(
                    label: 'Scan QR to Update Status',
                    icon: Icons.qr_code_scanner,
                    onPressed: () => Navigator.of(context)
                        .pushReplacementNamed(AppRoutes.collectorQrScanner),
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

class CollectorQrScannerScreen extends StatefulWidget {
  const CollectorQrScannerScreen({super.key});

  @override
  State<CollectorQrScannerScreen> createState() =>
      _CollectorQrScannerScreenState();
}

class _CollectorQrScannerScreenState extends State<CollectorQrScannerScreen> {
  MobileScannerController? _scannerCtrl;
  bool _flashOn = false;
  bool _verifying = false;
  bool _submitting = false;
  ParcelModel? _verifiedParcel;
  String? _scannedQrPayload;
  String? _errorMsg;
  bool _toast = false;
  String _nextStage = 'Dispatched';
  final _locCtrl = TextEditingController(text: 'Sivakasi Collection Point');
  final _manualQrCtrl = TextEditingController();

  static const _stages = [
    'Collected / Confirmed',
    'Dispatched',
    'In Transit',
    'Reached Destination',
    'Delivered / Completed',
  ];

  bool get _cameraSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (_cameraSupported) {
      _scannerCtrl = MobileScannerController(
        facing: CameraFacing.back,
        formats: const [BarcodeFormat.qrCode],
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _scannerCtrl?.dispose();
    _locCtrl.dispose();
    _manualQrCtrl.dispose();
    super.dispose();
  }

  List<String> _availableStagesFor(ParcelModel parcel) {
    final cur = parcel.status.toLowerCase();
    return _stages.where((s) {
      final sl = s.toLowerCase();
      if (cur == 'collected' && sl.contains('collected')) return false;
      if (cur == 'dispatched' && sl.contains('dispatched')) return false;
      if (cur == 'in transit' && sl.contains('in transit')) return false;
      if (cur == 'reached destination' && sl.contains('reached')) return false;
      if (cur.contains('deliver')) return false;
      return true;
    }).toList();
  }

  Future<void> _verifyQrCode(String rawQr) async {
    if (_verifying) return;
    setState(() {
      _verifying = true;
      _errorMsg = null;
      _toast = false;
    });
    final res = await context.read<AppState>().verifyQrPayload(rawQr);
    if (!mounted) return;
    if (!res.verified || res.parcel == null) {
      setState(() {
        _verifying = false;
        _verifiedParcel = null;
        _scannedQrPayload = null;
        _errorMsg = res.errorMessage ?? 'QR verification failed.';
      });
      return;
    }
    final nextOptions = _availableStagesFor(res.parcel!);
    setState(() {
      _verifying = false;
      _verifiedParcel = res.parcel;
      _scannedQrPayload = rawQr.trim();
      _manualQrCtrl.text = res.parcel!.trackingId;
      _errorMsg = null;
      if (nextOptions.isNotEmpty && !nextOptions.contains(_nextStage)) {
        _nextStage = nextOptions.first;
      }
    });
  }

  Future<void> _confirmUpdate(ParcelModel parcel) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMsg = null;
      _toast = false;
    });
    final err = await context.read<AppState>().confirmParcelScanAsync(
          parcelId: parcel.id,
          nextStatus: _nextStage,
          location: _locCtrl.text.trim().isEmpty
              ? 'Sivakasi Collection Point'
              : _locCtrl.text.trim(),
          qrPayload: _scannedQrPayload,
        );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _errorMsg = err;
      });
      return;
    }
    final refreshed =
        context.read<AppState>().allParcels.cast<ParcelModel?>().firstWhere(
              (p) => p?.id == parcel.id,
              orElse: () => parcel,
            );
    setState(() {
      _submitting = false;
      _verifiedParcel = refreshed;
      _toast = true;
      final nextOptions =
          refreshed != null ? _availableStagesFor(refreshed) : _stages;
      if (nextOptions.isNotEmpty && !nextOptions.contains(_nextStage)) {
        _nextStage = nextOptions.first;
      }
    });
  }

  Future<void> _restartCamera() async {
    if (_scannerCtrl == null) return;
    try {
      await _scannerCtrl!.stop();
    } catch (_) {}
    try {
      await _scannerCtrl!.start();
    } catch (_) {}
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
    final state = context.watch<AppState>();
    final assignedParcels = state.visibleParcels
        .where((p) => !p.status.toLowerCase().contains('deliver'))
        .toList();
    final parcel = _verifiedParcel;
    final availableStages =
        parcel != null ? _availableStagesFor(parcel) : _stages;

    return Scaffold(
      backgroundColor: AppColors.darkSurface,
      body: MobileFrame(
        backgroundColor: AppColors.darkSurface,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.collectorDashboard),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Cancel'),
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
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      QrCameraViewfinder(
                        controller: _scannerCtrl,
                        isVerifying: _verifying,
                        onCodeDetected: _verifyQrCode,
                        onRetryCamera: _restartCamera,
                      ),
                      const SizedBox(height: 14),
                      StitchCard(
                        radius: 20,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Verify Tracking ID / QR Payload',
                                style: AppTypography.labelMd(
                                    color: AppColors.brandNavy)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _manualQrCtrl,
                                    style: AppTypography.monoSm(
                                        color: AppColors.brandNavy),
                                    decoration: const InputDecoration(
                                      hintText: '#SVK_MPT_000001 or PPS|...',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: _verifying
                                      ? null
                                      : () => _verifyQrCode(
                                          _manualQrCtrl.text.trim()),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text('Verify'),
                                ),
                              ],
                            ),
                            if (assignedParcels.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text('Assigned Pending Orders (Quick Verify)',
                                  style: AppTypography.bodySm(
                                      color: AppColors.onSurfaceVariant)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: assignedParcels
                                    .take(4)
                                    .map(
                                      (p) => ActionChip(
                                        label: Text(p.trackingId,
                                            style: AppTypography.monoSm()),
                                        onPressed: () =>
                                            _verifyQrCode(p.qrPayload),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                            if (_errorMsg != null) ...[
                              const SizedBox(height: 10),
                              InlineBanner(message: _errorMsg!, isError: true),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (parcel != null)
                        StitchCard(
                          radius: 24,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.verified,
                                            color:
                                                AppColors.onSuccessContainer),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'QR Verified Successfully',
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.titleMd(
                                                color: AppColors
                                                    .onSuccessContainer),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusBadge(label: parcel.status),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text('Tracking ID',
                                              style: AppTypography.bodySm()),
                                          Text(parcel.trackingId,
                                              style: AppTypography.monoSm(
                                                  color: AppColors.brandNavy)),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text('Customer',
                                              style: AppTypography.bodySm()),
                                          Text(parcel.receiverName,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.labelMd()),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (availableStages.isNotEmpty) ...[
                                Text('Next Operational Stage',
                                    style: AppTypography.labelMd()),
                                const SizedBox(height: 6),
                                DropdownButtonFormField<String>(
                                  initialValue:
                                      availableStages.contains(_nextStage)
                                          ? _nextStage
                                          : availableStages.first,
                                  isExpanded: true,
                                  items: availableStages
                                      .map((s) => DropdownMenuItem(
                                            value: s,
                                            child: Text(s),
                                          ))
                                      .toList(),
                                  onChanged: (v) => setState(
                                      () => _nextStage = v ?? _nextStage),
                                ),
                                const SizedBox(height: 12),
                                Text('Scan Location / Hub',
                                    style: AppTypography.labelMd()),
                                const SizedBox(height: 6),
                                TextField(controller: _locCtrl),
                              ],
                              if (_toast) ...[
                                const SizedBox(height: 12),
                                const InlineBanner(
                                  message:
                                      'Status updated! Scan logged & SMS/WhatsApp sent to Shopkeeper & Receiver.',
                                ),
                              ],
                              const SizedBox(height: 14),
                              PrimaryButton(
                                label: _submitting
                                    ? 'Updating Status...'
                                    : availableStages.isEmpty
                                        ? 'Parcel Already Delivered'
                                        : 'Confirm & Update Status',
                                onPressed:
                                    (_submitting || availableStages.isEmpty)
                                        ? null
                                        : () => _confirmUpdate(parcel),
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

class CollectorOrderHistoryScreen extends StatefulWidget {
  const CollectorOrderHistoryScreen({super.key});

  @override
  State<CollectorOrderHistoryScreen> createState() =>
      _CollectorOrderHistoryScreenState();
}

class _CollectorOrderHistoryScreenState
    extends State<CollectorOrderHistoryScreen> {
  String _dateChip = 'today';
  bool _showCustomDate = false;
  DateTime _customDate = DateTime(2026, 11, 1);

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final orders = state.visibleParcels;

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.collector, activeIndex: 3),
      body: MobileFrame(
        child: Column(
          children: [
            const CobaltHeader(
              title: 'Order History',
              leading: SizedBox.shrink(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        PillFilterChip(
                          compact: true,
                          label: 'Today',
                          active: _dateChip == 'today',
                          onTap: () => setState(() => _dateChip = 'today'),
                        ),
                        const SizedBox(width: 8),
                        PillFilterChip(
                          compact: true,
                          label: 'Yesterday',
                          active: _dateChip == 'yesterday',
                          onTap: () => setState(() => _dateChip = 'yesterday'),
                        ),
                        const SizedBox(width: 8),
                        PillFilterChip(
                          compact: true,
                          label: 'This Week',
                          active: _dateChip == 'week',
                          onTap: () => setState(() => _dateChip = 'week'),
                        ),
                        const SizedBox(width: 8),
                        PillFilterChip(
                          compact: true,
                          label: 'Custom Date',
                          active: _showCustomDate,
                          onTap: () => setState(
                              () => _showCustomDate = !_showCustomDate),
                        ),
                      ],
                    ),
                  ),
                  if (_showCustomDate) ...[
                    const SizedBox(height: 12),
                    StitchCard(
                      padding: const EdgeInsets.all(12),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _customDate,
                          firstDate: DateTime(2025),
                          lastDate: DateTime(2028),
                        );
                        if (picked != null && mounted) {
                          setState(() => _customDate = picked);
                        }
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Selected: ${_customDate.year}-${_customDate.month.toString().padLeft(2, '0')}-${_customDate.day.toString().padLeft(2, '0')}',
                            style: AppTypography.bodyMd(
                                color: AppColors.brandNavy),
                          ),
                          const Icon(Icons.calendar_today,
                              size: 18, color: AppColors.primary),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  ...orders.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: StitchCard(
                          onTap: () {
                            state.selectParcel(p.id);
                            Navigator.of(context)
                                .pushNamed(AppRoutes.collectorOrderDetails);
                          },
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
                              const SizedBox(height: 6),
                              Text(
                                '${p.senderName} → ${p.receiverName} (${p.destinationName})',
                                style: AppTypography.bodySm(
                                    color: AppColors.brandNavy),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${p.updatedAt} • ${p.history.length} QR Scans',
                                style: AppTypography.labelSm(
                                    color: AppColors.onSurfaceVariant),
                              ),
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

class CollectorProfileScreen extends StatelessWidget {
  const CollectorProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final u = state.currentUser;

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.collector, activeIndex: 4),
      body: MobileFrame(
        child: Column(
          children: [
            CobaltHeader(
              title: 'Collector Profile',
              leading: const SizedBox.shrink(),
              trailing: StatusBadge(label: u?.status ?? 'Active'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StitchCard(
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.person,
                              size: 30, color: AppColors.primary),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u?.name ?? 'Aravind S.',
                                style: AppTypography.titleLg(
                                    color: AppColors.brandNavy)),
                            Text(u?.loginId ?? 'COL-M01-04',
                                style: AppTypography.monoSm(
                                    color: AppColors.onSurfaceVariant)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  StitchCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: _MiniPair(
                              'Assigned Branch', u?.branchName ?? 'MPT OFFICE'),
                        ),
                        Expanded(
                          child: _MiniPair('Assigned Manager',
                              u?.parentManagerName ?? 'Karthik R.'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  StitchCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.collectorEditProfile),
                          leading:
                              const Icon(Icons.edit, color: AppColors.primary),
                          title: Text('Edit Permitted Profile Info',
                              style: AppTypography.titleMd(
                                  color: AppColors.brandNavy)),
                          trailing: const Icon(Icons.chevron_right,
                              color: AppColors.onSurfaceVariant),
                        ),
                        const Divider(),
                        ListTile(
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.collectorChangePassword),
                          leading: const Icon(Icons.lock_outline,
                              color: AppColors.primary),
                          title: Text('Change Password',
                              style: AppTypography.titleMd(
                                  color: AppColors.brandNavy)),
                          trailing: const Icon(Icons.chevron_right,
                              color: AppColors.onSurfaceVariant),
                        ),
                        const Divider(),
                        ListTile(
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.rulesRegulations),
                          leading:
                              const Icon(Icons.gavel, color: AppColors.primary),
                          title: Text('Rules & Regulations',
                              style: AppTypography.titleMd(
                                  color: AppColors.brandNavy)),
                          trailing: const Icon(Icons.chevron_right,
                              color: AppColors.onSurfaceVariant),
                        ),
                        const Divider(),
                        ListTile(
                          onTap: () async {
                            await state.logout();
                            if (context.mounted) {
                              Navigator.of(context).pushNamedAndRemoveUntil(
                                  AppRoutes.login, (_) => false);
                            }
                          },
                          leading:
                              const Icon(Icons.logout, color: AppColors.danger),
                          title: Text('Logout',
                              style: AppTypography.titleMd(
                                  color: AppColors.danger)),
                          trailing: const Icon(Icons.chevron_right,
                              color: AppColors.onSurfaceVariant),
                        ),
                      ],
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

class CollectorEditProfileScreen extends StatefulWidget {
  const CollectorEditProfileScreen({super.key});

  @override
  State<CollectorEditProfileScreen> createState() =>
      _CollectorEditProfileScreenState();
}

class _CollectorEditProfileScreenState
    extends State<CollectorEditProfileScreen> {
  late TextEditingController _emailCtrl;
  late TextEditingController _phoneCtrl;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<AppState>().currentUser;
    _emailCtrl =
        TextEditingController(text: u?.email ?? 'collector@peramman.com');
    _phoneCtrl = TextEditingController(text: u?.phone ?? '+91 98421 77650');
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AppState>().currentUser;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            CobaltHeader(
              title: 'Edit Profile',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StitchCard(
                    child: Row(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.person,
                              size: 34, color: AppColors.primary),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u?.name ?? 'Aravind S.',
                                style: AppTypography.titleLg(
                                    color: AppColors.brandNavy)),
                            const SizedBox(height: 4),
                            const StatusBadge(label: 'Collector'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  StitchCard(
                    child: Column(
                      children: [
                        TextField(
                          controller: _emailCtrl,
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _phoneCtrl,
                          decoration: const InputDecoration(labelText: 'Phone'),
                        ),
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Assigned Branch',
                                style: AppTypography.bodySm()),
                            Text(
                              '${u?.branchName ?? 'MPT OFFICE'} (${u?.branchCode ?? 'SVK_MPT'})',
                              style: AppTypography.labelMd(
                                  color: AppColors.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Access Scope', style: AppTypography.bodySm()),
                            Text('Assigned Branch Only',
                                style: AppTypography.bodySm(
                                    color: AppColors.brandNavy)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_saved) ...[
                    const SizedBox(height: 12),
                    const InlineBanner(message: 'Profile details updated.'),
                  ],
                  const SizedBox(height: 18),
                  PrimaryButton(
                    label: 'Edit My Details',
                    onPressed: () async {
                      await context.read<AppState>().updateProfile(
                            email: _emailCtrl.text,
                            phone: _phoneCtrl.text,
                          );
                      if (mounted) setState(() => _saved = true);
                    },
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

class CollectorChangePasswordScreen extends StatefulWidget {
  const CollectorChangePasswordScreen({super.key});

  @override
  State<CollectorChangePasswordScreen> createState() =>
      _CollectorChangePasswordScreenState();
}

class _CollectorChangePasswordScreenState
    extends State<CollectorChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _curCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confCtrl = TextEditingController();
  String? _msg;
  bool _err = false;

  @override
  void dispose() {
    _curCtrl.dispose();
    _newCtrl.dispose();
    _confCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final err = await context.read<AppState>().changePassword(
          currentPassword: _curCtrl.text,
          newPassword: _newCtrl.text,
          confirmPassword: _confCtrl.text,
        );
    if (!mounted) return;
    setState(() {
      _err = err != null;
      _msg = err ?? 'Password updated and saved.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            CobaltHeader(
              title: 'Change Password',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      StitchCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Current Password',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _curCtrl,
                              obscureText: true,
                              validator: (v) =>
                                  (v == null || v.isEmpty) ? 'Required' : null,
                              decoration: const InputDecoration(
                                  hintText: 'Enter current password'),
                            ),
                            const SizedBox(height: 14),
                            Text('New Password',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _newCtrl,
                              obscureText: true,
                              validator: (v) => (v == null || v.length < 8)
                                  ? 'Minimum 8 characters'
                                  : null,
                              decoration: const InputDecoration(
                                  hintText:
                                      'Use strong password (min 8 chars)'),
                            ),
                            const SizedBox(height: 14),
                            Text('Confirm New Password',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _confCtrl,
                              obscureText: true,
                              validator: (v) => v != _newCtrl.text
                                  ? 'Passwords do not match'
                                  : null,
                              decoration: const InputDecoration(
                                  hintText: 'Re-enter new password'),
                            ),
                          ],
                        ),
                      ),
                      if (_msg != null) ...[
                        const SizedBox(height: 12),
                        InlineBanner(message: _msg!, isError: _err),
                      ],
                      const SizedBox(height: 16),
                      PrimaryButton(
                          label: 'Update Password', onPressed: _submit),
                    ],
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
