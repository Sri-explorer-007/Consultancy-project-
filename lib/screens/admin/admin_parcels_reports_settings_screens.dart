import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/constants/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/common_widgets.dart';

class AdminParcelsScreen extends StatefulWidget {
  const AdminParcelsScreen({super.key});

  @override
  State<AdminParcelsScreen> createState() => _AdminParcelsScreenState();
}

class _AdminParcelsScreenState extends State<AdminParcelsScreen> {
  String _filter = 'all';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final filtered = state.allParcels.where((p) {
      final q = _query.trim().toUpperCase();
      final matchesQuery = q.isEmpty ||
          p.trackingId.toUpperCase().contains(q) ||
          p.senderName.toUpperCase().contains(q) ||
          p.receiverName.toUpperCase().contains(q);
      final lower = p.status.toLowerCase();
      final matchesStatus = switch (_filter) {
        'pending' => lower == 'pending' ||
            lower == 'order placed' ||
            lower == 'assigned' ||
            lower == 'packed',
        'transit' => lower == 'in transit' || lower == 'dispatched',
        'delivered' => lower.contains('deliver'),
        _ => true,
      };
      return matchesQuery && matchesStatus;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.admin, activeIndex: 2),
      body: MobileFrame(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: AppColors.primary,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                  child: Text('Parcels',
                      style: AppTypography.headlineMd(color: Colors.white)),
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
                            onTap: () => setState(() => _filter = 'all')),
                        const SizedBox(width: 8),
                        PillFilterChip(
                            label: 'Pending',
                            active: _filter == 'pending',
                            onTap: () => setState(() => _filter = 'pending')),
                        const SizedBox(width: 8),
                        PillFilterChip(
                            label: 'In Transit',
                            active: _filter == 'transit',
                            onTap: () => setState(() => _filter = 'transit')),
                        const SizedBox(width: 8),
                        PillFilterChip(
                            label: 'Delivered',
                            active: _filter == 'delivered',
                            onTap: () => setState(() => _filter = 'delivered')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (filtered.isEmpty)
                    StitchCard(
                      child: Center(
                        child: Text('No parcels match your filter.',
                            style: AppTypography.bodyMd(
                                color: AppColors.onSurfaceVariant)),
                      ),
                    )
                  else
                    ...filtered.map((p) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: StitchCard(
                            radius: 12,
                            padding: const EdgeInsets.all(14),
                            onTap: () {
                              state.selectParcel(p.id);
                              Navigator.of(context)
                                  .pushNamed(AppRoutes.adminParcelDetails);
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
                                  child: Icon(
                                    p.status == 'Dispatched'
                                        ? Icons.local_shipping_outlined
                                        : Icons.inventory_2_outlined,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(p.trackingId,
                                          style: AppTypography.monoMd(
                                              color: AppColors.brandNavy)),
                                      Text(p.updatedAt,
                                          style: AppTypography.bodySm(
                                              color:
                                                  AppColors.onSurfaceVariant)),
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

class AdminParcelDetailsScreen extends StatelessWidget {
  const AdminParcelDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final p = state.selectedParcel;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            const WhiteAppHeader(title: 'Parcel Details'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(p.trackingId,
                                style: AppTypography.monoMd(
                                    color: AppColors.brandNavy)),
                            StatusBadge(label: p.status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('${p.status} on ${p.updatedAt}',
                            style: AppTypography.bodySm(
                                color: AppColors.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _InfoRowCard(
                    icon: Icons.person,
                    title: 'Sender Details',
                    primary: p.senderName,
                    secondary: p.senderMobile,
                    circle: true,
                  ),
                  const SizedBox(height: 12),
                  _InfoRowCard(
                    icon: Icons.person,
                    title: 'Receiver Details',
                    primary: p.receiverName,
                    secondary: p.receiverMobile,
                    circle: true,
                  ),
                  const SizedBox(height: 12),
                  _InfoRowCard(
                    icon: Icons.inventory_2_outlined,
                    title: 'Parcel Info',
                    primary: '${p.productType} • ${p.weightKg} kg',
                    secondary: p.dimensionsCm,
                    circle: false,
                  ),
                  const SizedBox(height: 12),
                  StitchCard(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: Text(p.trackingId,
                            style: AppTypography.monoMd(
                                color: AppColors.brandNavy)),
                        content: SizedBox(
                          width: 220,
                          height: 220,
                          child: Center(
                            child: QrImageView(
                              data: p.qrPayload,
                              size: 200,
                            ),
                          ),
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
                  const SizedBox(height: 18),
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
                        .pushNamed(AppRoutes.adminTrackParcel),
                    icon: const Icon(Icons.history, color: AppColors.primary),
                    label: Text('View Full History',
                        style: AppTypography.labelLg(color: AppColors.primary)),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.surfaceContainerLow,
                      side: const BorderSide(color: AppColors.outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9999),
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

class _InfoRowCard extends StatelessWidget {
  const _InfoRowCard({
    required this.icon,
    required this.title,
    required this.primary,
    required this.secondary,
    required this.circle,
  });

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
                const SizedBox(height: 2),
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

class AdminTrackParcelScreen extends StatefulWidget {
  const AdminTrackParcelScreen({super.key});

  @override
  State<AdminTrackParcelScreen> createState() => _AdminTrackParcelScreenState();
}

class _AdminTrackParcelScreenState extends State<AdminTrackParcelScreen> {
  final _searchCtrl = TextEditingController();
  ParcelModel? _found;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    _found = context.read<AppState>().selectedParcel;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _track() {
    final p =
        context.read<AppState>().findParcelByCodeOrTracking(_searchCtrl.text);
    setState(() {
      if (p != null) {
        _found = p;
        _notFound = false;
      } else {
        _notFound = _searchCtrl.text.trim().isNotEmpty;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final parcel = _found ?? context.watch<AppState>().selectedParcel;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            const WhiteAppHeader(title: 'Track Parcel'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextField(
                    controller: _searchCtrl,
                    onSubmitted: (_) => _track(),
                    decoration: const InputDecoration(
                      hintText: 'Enter Tracking ID...',
                      prefixIcon: Icon(Icons.search, color: AppColors.outline),
                    ),
                  ),
                  const SizedBox(height: 10),
                  PrimaryButton(label: 'Track', onPressed: _track),
                  if (_notFound) ...[
                    const SizedBox(height: 10),
                    const InlineBanner(
                      message: 'No parcel found for that Tracking ID.',
                      isError: true,
                    ),
                  ],
                  const SizedBox(height: 16),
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

class ParcelTimelineCard extends StatelessWidget {
  const ParcelTimelineCard({super.key, required this.parcel});
  final ParcelModel parcel;

  @override
  Widget build(BuildContext context) {
    return StitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(parcel.trackingId,
                      style: AppTypography.monoMd(color: AppColors.brandNavy)),
                  const SizedBox(height: 4),
                  StatusBadge(label: parcel.status),
                ],
              ),
            ],
          ),
          const Divider(height: 28),
          ...List.generate(parcel.history.length, (i) {
            final step = parcel.history[i];
            final isLast = i == parcel.history.length - 1;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: i == 0
                              ? Border.all(
                                  color: AppColors.surfaceContainerLow,
                                  width: 3)
                              : null,
                        ),
                      ),
                      if (!isLast)
                        Container(
                          width: 2,
                          height: 36,
                          color: AppColors.outlineVariant,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(step.status,
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        Text(
                          '${step.timestamp} • ${step.location}',
                          style: AppTypography.bodySm(
                              color: AppColors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  String _rangeLabel = '01 Nov 2026 – 01 Nov 2026';

  Future<void> _pickDate() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime(2028),
    );
    if (range != null && mounted) {
      setState(() {
        _rangeLabel =
            '${range.start.day.toString().padLeft(2, '0')} Nov 2026 – ${range.end.day.toString().padLeft(2, '0')} Nov 2026';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final total = state.allParcels.length;
    final delivered = state.allParcels
        .where((p) => p.status.toLowerCase().contains('deliver'))
        .length;
    final dispatched = state.allParcels
        .where((p) => p.status == 'Dispatched' || p.status == 'In Transit')
        .length;

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.admin, activeIndex: 3),
      body: MobileFrame(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: AppColors.primary,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                  child: Text('Reports',
                      style: AppTypography.headlineMd(color: Colors.white)),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StitchCard(
                    radius: 12,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    onTap: _pickDate,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_rangeLabel,
                            style: AppTypography.bodyMd(
                                color: AppColors.brandNavy)),
                        const Icon(Icons.calendar_today,
                            size: 18, color: AppColors.primary),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: KpiTile(
                          icon: Icons.inventory_2_outlined,
                          value: '$total',
                          label: 'Total',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: KpiTile(
                          icon: Icons.local_shipping_outlined,
                          value: '$dispatched',
                          label: 'Dispatched',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: KpiTile(
                          icon: Icons.check_circle,
                          value: '$delivered',
                          label: 'Delivered',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StitchCard(
                          radius: 12,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.history,
                                  size: 18, color: AppColors.primary),
                              const SizedBox(width: 6),
                              Text('0',
                                  style: AppTypography.labelMd(
                                      color: AppColors.brandNavy)),
                              const SizedBox(width: 4),
                              Text('Returned', style: AppTypography.bodySm()),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StitchCard(
                          radius: 12,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.schedule,
                                  size: 18, color: AppColors.primary),
                              const SizedBox(width: 6),
                              Text(
                                '${total - delivered - dispatched}',
                                style: AppTypography.labelMd(
                                    color: AppColors.brandNavy),
                              ),
                              const SizedBox(width: 4),
                              Text('Pending', style: AppTypography.bodySm()),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Branch-wise Summary',
                            style: AppTypography.titleMd(
                                color: AppColors.brandNavy)),
                        const SizedBox(height: 16),
                        const Row(
                          children: [
                            BranchDonutChart(
                              segments: [
                                DonutSegment(
                                    'PER OFFICE', 0.45, AppColors.primary),
                                DonutSegment(
                                    'MPT OFFICE', 0.35, AppColors.info),
                                DonutSegment(
                                    'SPT OFFICE', 0.20, AppColors.warning),
                              ],
                            ),
                            SizedBox(width: 20),
                            Expanded(
                              child: Column(
                                children: [
                                  _LegendRow(
                                      color: AppColors.primary,
                                      label: 'PER OFFICE',
                                      pct: '45%'),
                                  SizedBox(height: 10),
                                  _LegendRow(
                                      color: AppColors.info,
                                      label: 'MPT OFFICE',
                                      pct: '35%'),
                                  SizedBox(height: 10),
                                  _LegendRow(
                                      color: AppColors.warning,
                                      label: 'SPT OFFICE',
                                      pct: '20%'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Branch-wise summary report exported (CSV).'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.download, color: AppColors.primary),
                    label: Text('Download Report',
                        style: AppTypography.labelLg(color: AppColors.primary)),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.surfaceContainerLow,
                      side: const BorderSide(color: AppColors.outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9999),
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

class _LegendRow extends StatelessWidget {
  const _LegendRow(
      {required this.color, required this.label, required this.pct});
  final Color color;
  final String label;
  final String pct;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(label,
                style: AppTypography.bodySm(color: AppColors.brandNavy)),
          ],
        ),
        Text(pct, style: AppTypography.labelMd(color: AppColors.brandNavy)),
      ],
    );
  }
}

class AdminSettingsScreen extends StatelessWidget {
  const AdminSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.currentUser;

    return Scaffold(
      backgroundColor: AppColors.surface,
      bottomNavigationBar:
          const RoleBottomNav(role: UserRole.admin, activeIndex: 4),
      body: MobileFrame(
        child: Column(
          children: [
            WhiteAppHeader(
              title: 'Settings',
              onBack: () => Navigator.of(context)
                  .pushReplacementNamed(AppRoutes.adminDashboard),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StitchCard(
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.adminProfile),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.person,
                              size: 28, color: AppColors.primary),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(user?.name ?? 'Admin User',
                                  style: AppTypography.titleMd(
                                      color: AppColors.brandNavy)),
                              Text(user?.email ?? 'admin@peramman.com',
                                  style: AppTypography.bodySm(
                                      color: AppColors.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right,
                            color: AppColors.onSurfaceVariant),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  StitchCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _SettingsRow(
                          icon: Icons.group_outlined,
                          title: 'Manager & Collector Management',
                          subtitle: 'Create, assign & manage accounts',
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.adminUserManagement),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.apartment,
                          title: 'Branch / Office Management',
                          subtitle: '${state.branches.length} Active Branches',
                          onTap: () => Navigator.of(context)
                              .pushReplacementNamed(AppRoutes.adminBranches),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.storefront,
                          title: 'Shop Management',
                          subtitle: '${state.shops.length} Collection Points',
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.adminShopManagement),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.hub_outlined,
                          title: 'Hub Management',
                          subtitle: 'Delivery hubs & active status',
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.adminHubManagement),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.sell_outlined,
                          title: 'Pricing & Configuration',
                          subtitle: 'Base rates & parcel categories',
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.adminPricingConfig),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.mail_outline,
                          title: 'Customer Message Configuration',
                          subtitle: 'SMS & WhatsApp intimation templates',
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.adminMessageConfig),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.receipt_long_outlined,
                          title: 'Bill Header & Terms Configuration',
                          subtitle: 'Company GSTIN, address & 7 legal terms',
                          onTap: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.white,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(20)),
                            ),
                            builder: (_) => const _AdminBillSettingsSheet(),
                          ),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.lock_outline,
                          title: 'Change Password',
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.adminChangePassword),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.gavel,
                          title: 'Rules & Regulations',
                          onTap: () => Navigator.of(context)
                              .pushNamed(AppRoutes.rulesRegulations),
                        ),
                        const Divider(),
                        _SettingsRow(
                          icon: Icons.logout,
                          title: 'Logout',
                          danger: true,
                          onTap: () async {
                            await state.logout();
                            if (context.mounted) {
                              Navigator.of(context).pushNamedAndRemoveUntil(
                                  AppRoutes.login, (_) => false);
                            }
                          },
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

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: danger ? AppColors.danger : AppColors.primary),
      title: Text(
        title,
        style: AppTypography.titleMd(
            color: danger ? AppColors.danger : AppColors.brandNavy),
      ),
      subtitle: subtitle != null
          ? Text(subtitle!,
              style: AppTypography.bodySm(color: AppColors.onSurfaceVariant))
          : null,
      trailing:
          const Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
    );
  }
}

class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  late TextEditingController _nameCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _phoneCtrl;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<AppState>().currentUser;
    _nameCtrl = TextEditingController(text: u?.name ?? 'Admin User');
    _emailCtrl = TextEditingController(text: u?.email ?? 'admin@peramman.com');
    _phoneCtrl = TextEditingController(text: u?.phone ?? '+91 98421 00100');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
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
            const WhiteAppHeader(title: 'Admin Profile'),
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
                            Text(u?.name ?? 'Admin User',
                                style: AppTypography.titleLg(
                                    color: AppColors.brandNavy)),
                            const SizedBox(height: 4),
                            const StatusBadge(label: 'Super Administrator'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Full Name', style: AppTypography.labelMd()),
                        const SizedBox(height: 6),
                        TextField(controller: _nameCtrl),
                        const SizedBox(height: 12),
                        Text('Email Address', style: AppTypography.labelMd()),
                        const SizedBox(height: 6),
                        TextField(controller: _emailCtrl),
                        const SizedBox(height: 12),
                        Text('Phone Number', style: AppTypography.labelMd()),
                        const SizedBox(height: 6),
                        TextField(controller: _phoneCtrl),
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Assigned HQ', style: AppTypography.bodySm()),
                            Text('Sivakasi Main Hub',
                                style: AppTypography.labelMd()),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Last Login', style: AppTypography.bodySm()),
                            Text(u?.lastLoginAt ?? '01 Nov 2026 • 08:15 AM',
                                style: AppTypography.bodySm(
                                    color: AppColors.brandNavy)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_saved) ...[
                    const SizedBox(height: 12),
                    const InlineBanner(
                        message: 'Profile details updated in database.'),
                  ],
                  const SizedBox(height: 16),
                  PrimaryButton(
                    label: 'Save Profile Changes',
                    onPressed: () async {
                      await context.read<AppState>().updateProfile(
                            name: _nameCtrl.text,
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

class AdminChangePasswordScreen extends StatefulWidget {
  const AdminChangePasswordScreen({super.key});

  @override
  State<AdminChangePasswordScreen> createState() =>
      _AdminChangePasswordScreenState();
}

class _AdminChangePasswordScreenState extends State<AdminChangePasswordScreen> {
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
      _msg = err ?? 'Password updated successfully.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            const WhiteAppHeader(title: 'Change Password'),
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
                                  hintText: 'Minimum 8 characters'),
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

class _AdminBillSettingsSheet extends StatefulWidget {
  const _AdminBillSettingsSheet();

  @override
  State<_AdminBillSettingsSheet> createState() =>
      _AdminBillSettingsSheetState();
}

class _AdminBillSettingsSheetState extends State<_AdminBillSettingsSheet> {
  final _nameCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _addrCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final List<TextEditingController> _termCtrls =
      List.generate(7, (_) => TextEditingController());

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _gstinCtrl.dispose();
    _addrCtrl.dispose();
    _phoneCtrl.dispose();
    for (final c in _termCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<AppState>().fetchBillSettingsAsync();
      final comp = (res['company'] as Map<String, dynamic>?) ?? const {};
      final terms = (res['terms'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList();
      _nameCtrl.text = comp['company_name']?.toString() ?? '';
      _gstinCtrl.text = comp['gstin']?.toString() ?? '';
      _addrCtrl.text = comp['reg_office_address']?.toString() ?? '';
      _phoneCtrl.text = comp['contact_numbers']?.toString() ?? '';
      for (int i = 0; i < 7; i++) {
        _termCtrls[i].text = i < terms.length ? terms[i] : '';
      }
      if (mounted) {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<AppState>().updateBillSettingsAsync({
        'companyName': _nameCtrl.text.trim(),
        'gstin': _gstinCtrl.text.trim(),
        'regOfficeAddress': _addrCtrl.text.trim(),
        'contactNumbers': _phoneCtrl.text.trim(),
        'terms': _termCtrls.map((c) => c.text.trim()).toList(),
      });
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bill header & Terms updated successfully.'),
          backgroundColor: Color(0xFF15803D),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return FractionallySizedBox(
      heightFactor: 0.88,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + inset),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bill Header & Terms Configuration',
                      style: AppTypography.titleMd(color: AppColors.brandNavy),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Company Name', isDense: true),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _gstinCtrl,
                      decoration: const InputDecoration(
                          labelText: 'GSTIN', isDense: true),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _addrCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText: 'Registered Office Address',
                          isDense: true),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _phoneCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Contact Numbers', isDense: true),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Terms & Conditions (1 – 7)',
                      style: AppTypography.labelLg(color: AppColors.brandNavy),
                    ),
                    const SizedBox(height: 8),
                    for (int i = 0; i < 7; i++) ...[
                      TextField(
                        controller: _termCtrls[i],
                        maxLines: 2,
                        decoration: InputDecoration(
                            labelText: 'Term ${i + 1}', isDense: true),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 6),
                      InlineBanner(message: _error!, isError: true),
                    ],
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: _saving ? 'Saving...' : 'Save Configuration',
                      isLoading: _saving,
                      onPressed: _saving ? null : _save,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
