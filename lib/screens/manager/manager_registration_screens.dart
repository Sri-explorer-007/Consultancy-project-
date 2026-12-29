import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/constants/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/common_widgets.dart';

class _ParcelRegistrationStepper extends StatelessWidget {
  const _ParcelRegistrationStepper({required this.currentStep});
  final int currentStep; // 1..4

  @override
  Widget build(BuildContext context) {
    const labels = ['Details', 'Charges', 'Collector', 'Place Order'];
    return Row(
      children: List.generate(4, (i) {
        final step = i + 1;
        final done = step < currentStep;
        final current = step == currentStep;
        return Expanded(
          child: Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: done
                      ? AppColors.successContainer
                      : current
                          ? AppColors.primary
                          : AppColors.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: done
                    ? const Icon(Icons.check,
                        size: 16, color: AppColors.onSuccessContainer)
                    : Text(
                        '$step',
                        style: AppTypography.labelMd(
                          color: current
                              ? Colors.white
                              : AppColors.onSurfaceVariant,
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                labels[i],
                style: AppTypography.labelSm(
                  color: done
                      ? AppColors.onSuccessContainer
                      : current
                          ? AppColors.primary
                          : AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class ManagerRegisterParcelScreen extends StatefulWidget {
  const ManagerRegisterParcelScreen({super.key});

  @override
  State<ManagerRegisterParcelScreen> createState() =>
      _ManagerRegisterParcelScreenState();
}

class _ManagerRegisterParcelScreenState
    extends State<ManagerRegisterParcelScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _receiverNameCtrl;
  late TextEditingController _receiverMobileCtrl;
  late TextEditingController _receiverAddrCtrl;
  late TextEditingController _chennaiAddrCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _weightCtrl;
  late TextEditingController _lenCtrl;
  late TextEditingController _widCtrl;
  late TextEditingController _heiCtrl;

  String _destType = 'outside';
  String _hubId = 'h1';
  String? _shopId;
  late String _productType;
  String _category = 'Medium';

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    final d = state.parcelDraft;
    _receiverNameCtrl = TextEditingController(text: d.receiverName);
    _receiverMobileCtrl = TextEditingController(text: d.receiverMobile);
    _receiverAddrCtrl = TextEditingController(text: d.receiverAddress);
    _chennaiAddrCtrl = TextEditingController();
    _descCtrl = TextEditingController(text: d.description);
    _qtyCtrl = TextEditingController(text: d.quantity.toString());
    _weightCtrl = TextEditingController(text: d.weightKg.toString());
    _lenCtrl = TextEditingController(text: '20');
    _widCtrl = TextEditingController(text: '20');
    _heiCtrl = TextEditingController(text: '15');
    _productType = state.pricing.productTypeList.first;
    _hubId = state.activeHubs.isNotEmpty
        ? state.activeHubs.first.id
        : state.hubs.first.id;
    final assignedShops = state.shopsForCurrentManager();
    _shopId = assignedShops.isNotEmpty ? assignedShops.first.id : null;
  }

  @override
  void dispose() {
    _receiverNameCtrl.dispose();
    _receiverMobileCtrl.dispose();
    _receiverAddrCtrl.dispose();
    _chennaiAddrCtrl.dispose();
    _descCtrl.dispose();
    _qtyCtrl.dispose();
    _weightCtrl.dispose();
    _lenCtrl.dispose();
    _widCtrl.dispose();
    _heiCtrl.dispose();
    super.dispose();
  }

  String _formatSenderName(ShopModel shop) {
    if (shop.ownerName.isNotEmpty && shop.ownerName != shop.name) {
      return '${shop.ownerName} • ${shop.name}';
    }
    return shop.name;
  }

  double _computedCharge(AppState state) {
    final w = double.tryParse(_weightCtrl.text) ?? 1.0;
    return state.calculateBaseCharge(w, _category);
  }

  void _proceed() {
    final state = context.read<AppState>();
    final assignedShops = state.shopsForCurrentManager();
    if (assignedShops.isEmpty || _shopId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No sender shop is assigned to your Manager account. Ask Admin to assign a shop first.',
          ),
        ),
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final weight = double.tryParse(_weightCtrl.text) ?? 1.0;
    if (weight > state.pricing.maxWeightKg) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Weight exceeds Admin max limit (${state.pricing.maxWeightKg} kg).'),
        ),
      );
      return;
    }

    final shop = assignedShops.firstWhere(
      (s) => s.id == _shopId,
      orElse: () => assignedShops.first,
    );
    final hub = state.hubs.firstWhere((h) => h.id == _hubId);
    final branch = state.branches.firstWhere(
      (b) => b.id == (state.currentUser?.branchId ?? 'b2'),
      orElse: () => state.branches.first,
    );
    final rate = state.pricing.rateForCategory(_category);
    final base = state.calculateBaseCharge(weight, _category);

    state.parcelDraft = ParcelDraft(
      entryType: 'Office Entry',
      branchId: branch.id,
      sourceName: '${branch.name} (${branch.code})',
      shopId: shop.id,
      shopCode: shop.shopCode,
      shopName: shop.name,
      senderName: _formatSenderName(shop),
      senderMobile: shop.phone,
      senderAddress: shop.address,
      receiverName: _receiverNameCtrl.text.trim(),
      receiverMobile: _receiverMobileCtrl.text.trim(),
      receiverAddress: _receiverAddrCtrl.text.trim(),
      destinationType: _destType,
      destinationName: _destType == 'outside' ? hub.name : 'Chennai Direct',
      destinationAddress: _destType == 'outside'
          ? '${hub.address} • ${hub.phone}'
          : _chennaiAddrCtrl.text.trim(),
      productType: _productType,
      description: _descCtrl.text.trim(),
      quantity: int.tryParse(_qtyCtrl.text) ?? 1,
      weightKg: weight,
      dimensionsCm:
          '${_lenCtrl.text.trim()} × ${_widCtrl.text.trim()} × ${_heiCtrl.text.trim()} cm',
      category: '$_category (₹${rate.toInt()}/kg)',
      baseCharge: base,
      additionalCharge: 0,
      totalCharge: base,
      collectorId: state.parcelDraft.collectorId,
      collectorName: state.parcelDraft.collectorName,
      collectorPhone: state.parcelDraft.collectorPhone,
    );

    Navigator.of(context).pushNamed(AppRoutes.managerRegisterCharges);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final assignedShops = state.shopsForCurrentManager();
    final ShopModel? selectedShop = assignedShops.isEmpty
        ? null
        : assignedShops.firstWhere(
            (s) => s.id == _shopId,
            orElse: () => assignedShops.first,
          );
    if (selectedShop != null && _shopId != selectedShop.id) {
      _shopId = selectedShop.id;
    } else if (selectedShop == null) {
      _shopId = null;
    }

    final hubs = state.activeHubs.isNotEmpty ? state.activeHubs : state.hubs;
    if (!hubs.any((h) => h.id == _hubId)) {
      _hubId = hubs.first.id;
    }
    final selectedHub = hubs.firstWhere((h) => h.id == _hubId);
    final branch = state.branches.firstWhere(
      (b) => b.id == (state.currentUser?.branchId ?? 'b2'),
      orElse: () => state.branches.first,
    );
    final destSummary = _destType == 'outside'
        ? '${selectedHub.name} (${selectedHub.phone})'
        : (_chennaiAddrCtrl.text.trim().isNotEmpty
            ? 'Chennai • ${_chennaiAddrCtrl.text.trim()}'
            : 'Chennai (Enter delivery address)');

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            const WhiteAppHeader(title: 'Register Parcel'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      const _ParcelRegistrationStepper(currentStep: 1),
                      const SizedBox(height: 16),

                      // Section A: Office & Sender Details
                      StitchCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Office & Sender Details',
                                    style: AppTypography.titleMd(
                                        color: AppColors.brandNavy),
                                  ),
                                ),
                                const StatusBadge(label: 'Office Entry'),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text('Parcel Office (Assigned)',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: ValueKey('office_${branch.id}'),
                              initialValue: '${branch.name} (${branch.code})',
                              readOnly: true,
                              decoration: const InputDecoration(
                                  fillColor: AppColors.surfaceContainerLow),
                            ),
                            const SizedBox(height: 12),
                            Text('Select Sender Shop',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            if (assignedShops.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.warningContainer,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: AppColors.outlineVariant),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.store_mall_directory_outlined,
                                      color: AppColors.onWarningContainer,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'No Sender Shops Assigned',
                                            style: AppTypography.labelLg(
                                                color: AppColors
                                                    .onWarningContainer),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'No shops created by Admin are assigned to your account. Contact Admin to assign a shop before registering parcels.',
                                            style: AppTypography.bodySm(
                                                color: AppColors
                                                    .onWarningContainer),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else ...[
                              DropdownButtonFormField<String>(
                                initialValue: selectedShop!.id,
                                isExpanded: true,
                                items: assignedShops
                                    .map((s) => DropdownMenuItem(
                                          value: s.id,
                                          child: Text(
                                            '${s.name} (${s.shopCode})',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ))
                                    .toList(),
                                validator: (v) =>
                                    v == null ? 'Select a sender shop' : null,
                                onChanged: (v) =>
                                    setState(() => _shopId = v ?? _shopId),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('Sender / Shop Name',
                                            style: AppTypography.labelMd()),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key:
                                              ValueKey('sn_${selectedShop.id}'),
                                          initialValue:
                                              _formatSenderName(selectedShop),
                                          readOnly: true,
                                          decoration: const InputDecoration(
                                            fillColor:
                                                AppColors.surfaceContainerLow,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('Shop ID',
                                            style: AppTypography.labelMd()),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key:
                                              ValueKey('sc_${selectedShop.id}'),
                                          initialValue: selectedShop.shopCode,
                                          readOnly: true,
                                          decoration: const InputDecoration(
                                            fillColor:
                                                AppColors.surfaceContainerLow,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text('Sender Mobile Number',
                                  style: AppTypography.labelMd()),
                              const SizedBox(height: 6),
                              TextFormField(
                                key: ValueKey('sp_${selectedShop.id}'),
                                initialValue: selectedShop.phone,
                                readOnly: true,
                                decoration: const InputDecoration(
                                    fillColor: AppColors.surfaceContainerLow),
                              ),
                              const SizedBox(height: 10),
                              Text('Sender Address',
                                  style: AppTypography.labelMd()),
                              const SizedBox(height: 6),
                              TextFormField(
                                key: ValueKey('sa_${selectedShop.id}'),
                                initialValue: selectedShop.address,
                                readOnly: true,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                    fillColor: AppColors.surfaceContainerLow),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section B: Receiver & Destination Details
                      StitchCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Receiver & Destination',
                                style: AppTypography.titleMd(
                                    color: AppColors.brandNavy)),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Receiver Name',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        controller: _receiverNameCtrl,
                                        onChanged: (_) => setState(() {}),
                                        decoration: const InputDecoration(
                                          hintText: 'Enter receiver name',
                                        ),
                                        validator: (v) =>
                                            (v == null || v.trim().isEmpty)
                                                ? 'Required'
                                                : null,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Receiver Mobile',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        controller: _receiverMobileCtrl,
                                        keyboardType: TextInputType.phone,
                                        onChanged: (_) => setState(() {}),
                                        decoration: const InputDecoration(
                                          hintText: '+91 98765 43210',
                                        ),
                                        validator: (v) =>
                                            (v == null || v.trim().isEmpty)
                                                ? 'Required'
                                                : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text('Receiver Address',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            TextFormField(
                              controller: _receiverAddrCtrl,
                              maxLines: 2,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                hintText: 'Enter receiver complete address',
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Enter receiver address'
                                  : null,
                            ),
                            const SizedBox(height: 10),
                            Text('Destination Selection',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: _destType,
                              items: const [
                                DropdownMenuItem(
                                    value: 'chennai',
                                    child: Text('Chennai (Direct Address)')),
                                DropdownMenuItem(
                                    value: 'outside',
                                    child:
                                        Text('Outside Chennai (Select Hub)')),
                              ],
                              onChanged: (v) =>
                                  setState(() => _destType = v ?? 'outside'),
                            ),
                            const SizedBox(height: 10),
                            if (_destType == 'chennai') ...[
                              Text('Full Chennai Address',
                                  style: AppTypography.labelMd()),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _chennaiAddrCtrl,
                                maxLines: 2,
                                onChanged: (_) => setState(() {}),
                                validator: (v) => (_destType == 'chennai' &&
                                        (v == null || v.trim().isEmpty))
                                    ? 'Enter complete Chennai delivery address'
                                    : null,
                                decoration: const InputDecoration(
                                  hintText:
                                      'Enter complete Chennai delivery address',
                                ),
                              ),
                            ] else ...[
                              Text('Destination Hub (Admin-Created)',
                                  style: AppTypography.labelMd()),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: _hubId,
                                items: hubs
                                    .map((h) => DropdownMenuItem(
                                          value: h.id,
                                          child: Text(
                                            h.name,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (v) =>
                                    setState(() => _hubId = v ?? _hubId),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${selectedHub.address} • ${selectedHub.phone}',
                                  style: AppTypography.bodySm(
                                      color: AppColors.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section C: Parcel Details
                      StitchCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Parcel Details',
                                style: AppTypography.titleMd(
                                    color: AppColors.brandNavy)),
                            const SizedBox(height: 10),
                            Text('Product Type',
                                style: AppTypography.labelMd()),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: state.pricing.productTypeList
                                      .contains(_productType)
                                  ? _productType
                                  : state.pricing.productTypeList.first,
                              items: state.pricing.productTypeList
                                  .map((t) => DropdownMenuItem(
                                      value: t, child: Text(t)))
                                  .toList(),
                              onChanged: (v) => setState(
                                  () => _productType = v ?? _productType),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Product / Parcel Description',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        controller: _descCtrl,
                                        onChanged: (_) => setState(() {}),
                                        validator: (v) =>
                                            (v == null || v.trim().isEmpty)
                                                ? 'Required'
                                                : null,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Quantity',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        controller: _qtyCtrl,
                                        keyboardType: TextInputType.number,
                                        onChanged: (_) => setState(() {}),
                                        validator: (v) {
                                          final q = int.tryParse(v ?? '');
                                          if (q == null || q <= 0) {
                                            return 'Invalid';
                                          }
                                          return null;
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Weight (kg)',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      TextFormField(
                                        controller: _weightCtrl,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                        onChanged: (_) => setState(() {}),
                                        validator: (v) {
                                          final w = double.tryParse(v ?? '');
                                          if (w == null || w <= 0) {
                                            return 'Invalid';
                                          }
                                          if (w > state.pricing.maxWeightKg) {
                                            return 'Max ${state.pricing.maxWeightKg.toInt()}kg';
                                          }
                                          return null;
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 2,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Dimensions (L × W × H cm)',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextFormField(
                                              controller: _lenCtrl,
                                              textAlign: TextAlign.center,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                  hintText: 'L'),
                                              onChanged: (_) => setState(() {}),
                                              validator: (v) =>
                                                  (double.tryParse(v ?? '') ??
                                                              0) <=
                                                          0
                                                      ? 'Req'
                                                      : null,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: TextFormField(
                                              controller: _widCtrl,
                                              textAlign: TextAlign.center,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                  hintText: 'W'),
                                              onChanged: (_) => setState(() {}),
                                              validator: (v) =>
                                                  (double.tryParse(v ?? '') ??
                                                              0) <=
                                                          0
                                                      ? 'Req'
                                                      : null,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: TextFormField(
                                              controller: _heiCtrl,
                                              textAlign: TextAlign.center,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                  hintText: 'H'),
                                              onChanged: (_) => setState(() {}),
                                              validator: (v) =>
                                                  (double.tryParse(v ?? '') ??
                                                              0) <=
                                                          0
                                                      ? 'Req'
                                                      : null,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Parcel Category',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      DropdownButtonFormField<String>(
                                        initialValue: _category,
                                        isExpanded: true,
                                        items: [
                                          DropdownMenuItem(
                                              value: 'Small',
                                              child: Text(
                                                  'Small (₹${state.pricing.smallRate.toInt()}/kg)')),
                                          DropdownMenuItem(
                                              value: 'Medium',
                                              child: Text(
                                                  'Medium (₹${state.pricing.mediumRate.toInt()}/kg)')),
                                          DropdownMenuItem(
                                              value: 'Large',
                                              child: Text(
                                                  'Large (₹${state.pricing.largeRate.toInt()}/kg)')),
                                        ],
                                        onChanged: (v) => setState(
                                            () => _category = v ?? 'Medium'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('Calculated Charge',
                                          style: AppTypography.labelMd()),
                                      const SizedBox(height: 6),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 13),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                              color: AppColors.outlineVariant),
                                        ),
                                        child: Text(
                                          '₹${_computedCharge(state).toInt()}',
                                          style: AppTypography.labelLg(
                                              color:
                                                  AppColors.onPrimaryContainer),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section D: Parcel Summary
                      StitchCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Parcel Summary',
                                style: AppTypography.titleMd(
                                    color: AppColors.brandNavy)),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  SummaryPair('Selected Office',
                                      '${branch.name} (${branch.code})'),
                                  SummaryPair(
                                    'Sender Shop',
                                    selectedShop != null
                                        ? '${selectedShop.name} (${selectedShop.shopCode})'
                                        : 'Not Assigned',
                                  ),
                                  SummaryPair(
                                    'Sender Details',
                                    selectedShop != null
                                        ? '${_formatSenderName(selectedShop)} • ${selectedShop.phone}\n${selectedShop.address}'
                                        : 'No assigned shop',
                                  ),
                                  SummaryPair(
                                    'Receiver Details',
                                    _receiverNameCtrl.text.trim().isEmpty &&
                                            _receiverMobileCtrl.text
                                                .trim()
                                                .isEmpty
                                        ? 'Enter receiver details'
                                        : '${_receiverNameCtrl.text.trim()} • ${_receiverMobileCtrl.text.trim()}\n${_receiverAddrCtrl.text.trim()}',
                                  ),
                                  SummaryPair('Destination / Hub', destSummary),
                                  SummaryPair(
                                    'Description',
                                    '$_productType • ${_descCtrl.text.trim().isEmpty ? '-' : _descCtrl.text.trim()}',
                                  ),
                                  SummaryPair('Quantity',
                                      '${_qtyCtrl.text.trim()} pcs'),
                                  SummaryPair('Weight',
                                      '${_weightCtrl.text.trim()} kg'),
                                  SummaryPair(
                                    'Dimensions',
                                    '${_lenCtrl.text.trim()} × ${_widCtrl.text.trim()} × ${_heiCtrl.text.trim()} cm',
                                  ),
                                  SummaryPair(
                                    'Selected Category',
                                    '$_category (₹${state.pricing.rateForCategory(_category).toInt()}/kg)',
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      PrimaryButton(
                        label: 'Next: Review Bill',
                        icon: Icons.arrow_forward,
                        onPressed: assignedShops.isEmpty ? null : _proceed,
                      ),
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

class ManagerRegisterChargesScreen extends StatelessWidget {
  const ManagerRegisterChargesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final d = context.watch<AppState>().parcelDraft;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            const WhiteAppHeader(title: 'Charges & Bill'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const _ParcelRegistrationStepper(currentStep: 2),
                  const SizedBox(height: 18),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Parcel Summary',
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.titleMd(
                                    color: AppColors.brandNavy),
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(label: d.entryType),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              SummaryPair('Selected Office', d.sourceName),
                              SummaryPair(
                                'Sender Shop',
                                d.shopCode != null
                                    ? '${d.shopName} (${d.shopCode})'
                                    : d.shopName,
                              ),
                              SummaryPair('Sender Details',
                                  '${d.senderName} • ${d.senderMobile}'),
                              SummaryPair('Receiver Details',
                                  '${d.receiverName} • ${d.receiverMobile}'),
                              SummaryPair(
                                  'Destination / Hub', d.destinationName),
                              SummaryPair('Product',
                                  '${d.productType} • ${d.description}'),
                              SummaryPair('Quantity & Weight',
                                  '${d.quantity} pcs • ${d.weightKg} kg'),
                              SummaryPair('Dimensions', d.dimensionsCm),
                              SummaryPair('Selected Category', d.category),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  StitchCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Admin-Approved Bill',
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.titleMd(
                                    color: AppColors.brandNavy),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('Rate Locked', style: AppTypography.labelSm()),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SummaryPair('Base Charge', '₹${d.baseCharge.toInt()}'),
                        SummaryPair('Additional Charge',
                            '₹${d.additionalCharge.toInt()}'),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Total Calculated Charge',
                                        style: AppTypography.labelMd(
                                            color:
                                                AppColors.onPrimaryContainer)),
                                    Text('Admin-configured pricing',
                                        style: AppTypography.bodySm(
                                            color:
                                                AppColors.onPrimaryContainer)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('₹${d.totalCharge.toInt()}',
                                  style: AppTypography.headlineMd(
                                      color: AppColors.onPrimaryContainer)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  PrimaryButton(
                    label: 'Next: Assign Collector',
                    icon: Icons.arrow_forward,
                    onPressed: () => Navigator.of(context)
                        .pushNamed(AppRoutes.managerAssignCollectorStep3),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.surfaceContainerLow,
                      side: const BorderSide(color: AppColors.outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text('Back to Details',
                        style:
                            AppTypography.labelLg(color: AppColors.brandNavy)),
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

class ManagerAssignCollectorScreen extends StatefulWidget {
  const ManagerAssignCollectorScreen({super.key});

  @override
  State<ManagerAssignCollectorScreen> createState() =>
      _ManagerAssignCollectorScreenState();
}

class _ManagerAssignCollectorScreenState
    extends State<ManagerAssignCollectorScreen> {
  String? _selectedColId;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    final cols = state.collectorsForCurrentManager();
    _selectedColId = state.parcelDraft.collectorId ??
        (cols.isNotEmpty ? cols.first.id : state.collectors.first.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final d = state.parcelDraft;
    final cols = state.collectorsForCurrentManager().isNotEmpty
        ? state.collectorsForCurrentManager()
        : state.collectors;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            const WhiteAppHeader(title: 'Assign Collector'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const _ParcelRegistrationStepper(currentStep: 3),
                  const SizedBox(height: 16),
                  StitchCard(
                    color: AppColors.surfaceContainerLow,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${d.sourceName} → ${d.destinationName}',
                                  style: AppTypography.titleMd(
                                      color: AppColors.brandNavy)),
                              Text(
                                '${d.entryType} • ${d.quantity} pcs • ${d.weightKg} kg',
                                style: AppTypography.bodySm(
                                    color: AppColors.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text('₹${d.totalCharge.toInt()}',
                              style: AppTypography.titleMd(
                                  color: AppColors.onPrimaryContainer)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Select Branch Collector',
                      style: AppTypography.titleMd(color: AppColors.brandNavy)),
                  const SizedBox(height: 10),
                  RadioGroup<String>(
                    groupValue: _selectedColId,
                    onChanged: (v) => setState(() => _selectedColId = v),
                    child: Column(
                      children: cols.map((c) {
                        final assigned = state.parcelsForCollector(c.id).length;
                        final pending = state
                            .parcelsForCollector(c.id)
                            .where((p) =>
                                !p.status.toLowerCase().contains('deliver'))
                            .length;
                        final selected = c.id == _selectedColId;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: StitchCard(
                            color: selected
                                ? AppColors.surfaceContainerLow
                                : AppColors.surfaceContainerLowest,
                            borderColor: selected
                                ? AppColors.primary
                                : AppColors.outlineVariant,
                            onTap: () => setState(() => _selectedColId = c.id),
                            child: Row(
                              children: [
                                Radio<String>(
                                  value: c.id,
                                  activeColor: AppColors.primary,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(c.name,
                                          style: AppTypography.titleMd(
                                              color: AppColors.brandNavy)),
                                      Text(c.phone,
                                          style: AppTypography.monoSm(
                                              color:
                                                  AppColors.onSurfaceVariant)),
                                      Text(
                                        'Workload: $pending Pending • $assigned Assigned',
                                        style: AppTypography.labelSm(
                                            color: selected
                                                ? AppColors.primary
                                                : AppColors.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                                const StatusBadge(label: 'Available'),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 18),
                  PrimaryButton(
                    label: 'Continue to Place Order',
                    icon: Icons.arrow_forward,
                    onPressed: () {
                      final col = cols.firstWhere(
                        (c) => c.id == _selectedColId,
                        orElse: () => cols.first,
                      );
                      state.parcelDraft.collectorId = col.id;
                      state.parcelDraft.collectorName = col.name;
                      state.parcelDraft.collectorPhone = col.phone;
                      Navigator.of(context)
                          .pushNamed(AppRoutes.managerConfirmParcel);
                    },
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.surfaceContainerLow,
                      side: const BorderSide(color: AppColors.outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text('Back to Charges',
                        style:
                            AppTypography.labelLg(color: AppColors.brandNavy)),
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

class ManagerConfirmParcelScreen extends StatefulWidget {
  const ManagerConfirmParcelScreen({super.key});

  @override
  State<ManagerConfirmParcelScreen> createState() =>
      _ManagerConfirmParcelScreenState();
}

class _ManagerConfirmParcelScreenState
    extends State<ManagerConfirmParcelScreen> {
  ParcelModel? _placed;
  bool _placing = false;
  String? _placeError;

  Future<void> _placeOrder() async {
    if (_placing) return;
    setState(() {
      _placing = true;
      _placeError = null;
    });
    try {
      final state = context.read<AppState>();
      final p = await state.placeOrderFromDraftAsync();
      if (!mounted) return;
      state.selectParcel(p.id);
      setState(() {
        _placed = p;
        _placing = false;
      });
      await Navigator.of(context).pushReplacementNamed(
        AppRoutes.managerParcelConfirmation,
        arguments: p.id,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _placing = false;
        _placeError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final d = state.parcelDraft;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: MobileFrame(
        child: Column(
          children: [
            const WhiteAppHeader(title: 'Bill Preview & Place Order'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const _ParcelRegistrationStepper(currentStep: 4),
                  const SizedBox(height: 16),
                  if (_placed == null) ...[
                    StitchCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Office & Sender Details',
                              style: AppTypography.labelMd(
                                  color: AppColors.primary)),
                          const SizedBox(height: 6),
                          SummaryPair('Entry Type', d.entryType),
                          SummaryPair('Selected Office', d.sourceName),
                          SummaryPair(
                            'Sender Shop',
                            d.shopCode != null
                                ? '${d.shopName} (${d.shopCode})'
                                : d.shopName,
                          ),
                          SummaryPair(
                              'Sender', '${d.senderName} • ${d.senderMobile}'),
                          SummaryPair('Sender Address', d.senderAddress),
                          const Divider(height: 22),
                          Text('Receiver & Destination / Hub',
                              style: AppTypography.labelMd(
                                  color: AppColors.primary)),
                          const SizedBox(height: 6),
                          SummaryPair('Receiver',
                              '${d.receiverName} • ${d.receiverMobile}'),
                          SummaryPair('Receiver Address', d.receiverAddress),
                          SummaryPair('Destination / Hub', d.destinationName),
                          SummaryPair('Delivery Address', d.destinationAddress),
                          const Divider(height: 22),
                          Text('Product, Parcel & Collector',
                              style: AppTypography.labelMd(
                                  color: AppColors.primary)),
                          const SizedBox(height: 6),
                          SummaryPair(
                              'Product', '${d.productType} • ${d.description}'),
                          SummaryPair('Qty, Weight & Dims',
                              '${d.quantity} pcs • ${d.weightKg} kg • ${d.dimensionsCm}'),
                          SummaryPair('Category', d.category),
                          SummaryPair('Assigned Collector',
                              '${d.collectorName} • ${d.collectorPhone}'),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text('Final Amount',
                                      style: AppTypography.labelLg(
                                          color: AppColors.onPrimaryContainer)),
                                ),
                                const SizedBox(width: 8),
                                Text('₹${d.totalCharge.toInt()}',
                                    style: AppTypography.headlineMd(
                                        color: AppColors.onPrimaryContainer)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_placeError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _placeError!,
                          style: AppTypography.bodySm(
                              color: AppColors.onErrorContainer),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: _placing ? 'PLACING ORDER...' : 'PLACE ORDER',
                      icon: Icons.qr_code_2,
                      isLoading: _placing,
                      onPressed: _placing ? null : _placeOrder,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).popUntil(
                        (r) =>
                            r.settings.name ==
                                AppRoutes.managerRegisterParcel ||
                            r.isFirst,
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.surfaceContainerLow,
                        side: const BorderSide(color: AppColors.outlineVariant),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text('Edit Details',
                          style: AppTypography.labelLg(
                              color: AppColors.brandNavy)),
                    ),
                  ] else ...[
                    StitchCard(
                      child: Column(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              color: AppColors.successContainer,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.check_circle,
                                size: 28, color: AppColors.onSuccessContainer),
                          ),
                          const SizedBox(height: 10),
                          Text('Order Placed Successfully',
                              style: AppTypography.titleLg(
                                  color: AppColors.brandNavy)),
                          const SizedBox(height: 6),
                          const StatusBadge(label: 'ORDER PLACED'),
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                QrImageView(
                                  data: _placed!.qrPayload,
                                  size: 132,
                                ),
                                const SizedBox(height: 8),
                                Text(_placed!.trackingId,
                                    style: AppTypography.monoMd(
                                        color: AppColors.primary)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.infoContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'SMS & WhatsApp sent to Shopkeeper & Receiver using Manager 01 Template A.',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodySm(
                                  color: AppColors.onInfoContainer),
                            ),
                          ),
                          const SizedBox(height: 14),
                          PrimaryButton(
                            label: 'Back to Dashboard',
                            onPressed: () {
                              final target = state.currentRole == UserRole.admin
                                  ? AppRoutes.adminDashboard
                                  : AppRoutes.managerDashboard;
                              Navigator.of(context).pushNamedAndRemoveUntil(
                                  target, (_) => false);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
