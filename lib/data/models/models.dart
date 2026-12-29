enum UserRole {
  admin,
  manager,
  collector;

  String get label => switch (this) {
        UserRole.admin => 'Admin',
        UserRole.manager => 'Manager',
        UserRole.collector => 'Collector',
      };

  static UserRole fromString(String value) {
    switch (value.toLowerCase()) {
      case 'manager':
        return UserRole.manager;
      case 'collector':
        return UserRole.collector;
      default:
        return UserRole.admin;
    }
  }
}

class AppUser {
  final String id;
  final String name;
  final UserRole role;
  final String loginId;
  final String email;
  final String phone;
  final String? branchId;
  final String? branchName;
  final String? branchCode;
  final String? parentManagerId;
  final String? parentManagerName;
  final String? assignedShopName;
  final String status;
  final String lastLoginAt;
  final String password;

  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    required this.loginId,
    required this.email,
    required this.phone,
    this.branchId,
    this.branchName,
    this.branchCode,
    this.parentManagerId,
    this.parentManagerName,
    this.assignedShopName,
    this.status = 'Active',
    this.lastLoginAt = '01 Nov 2026 • 08:15 AM',
    this.password = 'Peramman@123',
  });

  bool get isActive => status == 'Active';

  AppUser copyWith({
    String? name,
    String? loginId,
    String? email,
    String? phone,
    String? branchId,
    String? branchName,
    String? branchCode,
    String? parentManagerId,
    String? parentManagerName,
    String? assignedShopName,
    String? status,
    String? lastLoginAt,
    String? password,
  }) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      role: role,
      loginId: loginId ?? this.loginId,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      branchId: branchId ?? this.branchId,
      branchName: branchName ?? this.branchName,
      branchCode: branchCode ?? this.branchCode,
      parentManagerId: parentManagerId ?? this.parentManagerId,
      parentManagerName: parentManagerName ?? this.parentManagerName,
      assignedShopName: assignedShopName ?? this.assignedShopName,
      status: status ?? this.status,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      password: password ?? this.password,
    );
  }

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'].toString(),
        name: json['name'] ?? '',
        role: UserRole.fromString(json['role'] ?? 'admin'),
        loginId: json['login_id'] ?? json['loginId'] ?? '',
        email: json['email'] ?? '',
        phone: json['phone'] ?? '',
        branchId: json['branch_id']?.toString(),
        branchName: json['branch_name'],
        branchCode: json['branch_code'],
        parentManagerId: json['parent_manager_id']?.toString(),
        parentManagerName: json['parent_manager_name'],
        assignedShopName:
            json['assigned_shop_name'] ?? json['assignedShopName'],
        status: json['status'] ?? 'Active',
        lastLoginAt: json['last_login_at'] ?? '01 Nov 2026 • 08:15 AM',
      );
}

class BranchModel {
  final String id;
  final String name;
  final String code;
  final String status;
  final String phone;
  final String email;
  final String address;
  final String city;
  final String pincode;
  final String operatingHours;

  const BranchModel({
    required this.id,
    required this.name,
    required this.code,
    this.status = 'Active',
    required this.phone,
    required this.email,
    required this.address,
    required this.city,
    required this.pincode,
    this.operatingHours = '08:00 AM – 09:00 PM',
  });

  bool get isActive => status == 'Active';

  BranchModel copyWith({
    String? name,
    String? code,
    String? status,
    String? phone,
    String? email,
    String? address,
    String? city,
    String? pincode,
  }) {
    return BranchModel(
      id: id,
      name: name ?? this.name,
      code: code ?? this.code,
      status: status ?? this.status,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      city: city ?? this.city,
      pincode: pincode ?? this.pincode,
      operatingHours: operatingHours,
    );
  }

  factory BranchModel.fromJson(Map<String, dynamic> json) => BranchModel(
        id: json['id'].toString(),
        name: json['name'] ?? '',
        code: json['code'] ?? '',
        status: json['status'] ?? 'Active',
        phone: json['phone'] ?? '',
        email: json['email'] ?? '',
        address: json['address'] ?? '',
        city: json['city'] ?? '',
        pincode: json['pincode'] ?? '',
        operatingHours: json['operating_hours'] ?? '08:00 AM – 09:00 PM',
      );
}

class ShopModel {
  final String id;
  final String shopCode;
  final String name;
  final String ownerName;
  final String phone;
  final String address;
  final String pickupHours;
  final String branchId;
  final String branchName;
  final String? managerId;
  final String managerName;
  final bool verified;
  final String status;

  const ShopModel({
    required this.id,
    required this.shopCode,
    required this.name,
    this.ownerName = 'Selvamani K.',
    required this.phone,
    required this.address,
    this.pickupHours = '09:00 AM – 08:00 PM',
    required this.branchId,
    required this.branchName,
    this.managerId,
    this.managerName = 'Karthik R.',
    this.verified = true,
    this.status = 'Active',
  });

  ShopModel copyWith({
    String? name,
    String? ownerName,
    String? phone,
    String? address,
    String? branchId,
    String? branchName,
    String? managerId,
    String? managerName,
    String? status,
  }) {
    return ShopModel(
      id: id,
      shopCode: shopCode,
      name: name ?? this.name,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      pickupHours: pickupHours,
      branchId: branchId ?? this.branchId,
      branchName: branchName ?? this.branchName,
      managerId: managerId ?? this.managerId,
      managerName: managerName ?? this.managerName,
      verified: verified,
      status: status ?? this.status,
    );
  }

  factory ShopModel.fromJson(Map<String, dynamic> json) => ShopModel(
        id: json['id'].toString(),
        shopCode: json['shop_code'] ?? '',
        name: json['name'] ?? '',
        ownerName: json['owner_name'] ?? 'Selvamani K.',
        phone: json['phone'] ?? '',
        address: json['address'] ?? '',
        pickupHours: json['pickup_hours'] ?? '09:00 AM – 08:00 PM',
        branchId: json['branch_id']?.toString() ?? '',
        branchName: json['branch_name'] ?? '',
        managerId: json['manager_id']?.toString(),
        managerName: json['manager_name'] ?? 'Karthik R.',
        verified: json['verified'] ?? true,
        status: json['status'] ?? 'Active',
      );
}

class HubModel {
  final String id;
  final String name;
  final String location;
  final String phone;
  final String address;
  final String status;

  const HubModel({
    required this.id,
    required this.name,
    required this.location,
    required this.phone,
    required this.address,
    this.status = 'Active',
  });

  bool get isActive => status == 'Active';

  HubModel copyWith({String? status}) => HubModel(
        id: id,
        name: name,
        location: location,
        phone: phone,
        address: address,
        status: status ?? this.status,
      );

  factory HubModel.fromJson(Map<String, dynamic> json) => HubModel(
        id: json['id'].toString(),
        name: json['name'] ?? '',
        location: json['location'] ?? '',
        phone: json['phone'] ?? '',
        address: json['address'] ?? '',
        status: json['status'] ?? 'Active',
      );
}

class ReceiverModel {
  final String id;
  final String name;
  final String phone;
  final String defaultAddress;

  const ReceiverModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.defaultAddress,
  });

  factory ReceiverModel.fromJson(Map<String, dynamic> json) => ReceiverModel(
        id: json['id'].toString(),
        name: json['name'] ?? '',
        phone: json['phone'] ?? '',
        defaultAddress: json['default_address'] ?? '',
      );
}

class PricingConfigModel {
  final String productTypes;
  final double smallRate;
  final double mediumRate;
  final double largeRate;
  final double collectionCharge;
  final double maxWeightKg;
  final double minCharge;
  final String maxDimensionsCm;

  const PricingConfigModel({
    this.productTypes = 'Crackers Box, Sparklers Carton, Gift Box',
    this.smallRate = 40,
    this.mediumRate = 55,
    this.largeRate = 75,
    this.collectionCharge = 30,
    this.maxWeightKg = 50,
    this.minCharge = 50,
    this.maxDimensionsCm = '120 × 90 × 90',
  });

  List<String> get productTypeList => productTypes
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  double rateForCategory(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('small')) return smallRate;
    if (lower.contains('large')) return largeRate;
    return mediumRate;
  }

  PricingConfigModel copyWith({
    String? productTypes,
    double? smallRate,
    double? mediumRate,
    double? largeRate,
    double? collectionCharge,
    double? maxWeightKg,
    double? minCharge,
    String? maxDimensionsCm,
  }) {
    return PricingConfigModel(
      productTypes: productTypes ?? this.productTypes,
      smallRate: smallRate ?? this.smallRate,
      mediumRate: mediumRate ?? this.mediumRate,
      largeRate: largeRate ?? this.largeRate,
      collectionCharge: collectionCharge ?? this.collectionCharge,
      maxWeightKg: maxWeightKg ?? this.maxWeightKg,
      minCharge: minCharge ?? this.minCharge,
      maxDimensionsCm: maxDimensionsCm ?? this.maxDimensionsCm,
    );
  }

  factory PricingConfigModel.fromJson(Map<String, dynamic> json) =>
      PricingConfigModel(
        productTypes:
            json['product_types'] ?? 'Crackers Box, Sparklers Carton, Gift Box',
        smallRate: (json['small_rate'] as num?)?.toDouble() ?? 40,
        mediumRate: (json['medium_rate'] as num?)?.toDouble() ?? 55,
        largeRate: (json['large_rate'] as num?)?.toDouble() ?? 75,
        collectionCharge: (json['collection_charge'] as num?)?.toDouble() ?? 30,
        maxWeightKg: (json['max_weight_kg'] as num?)?.toDouble() ?? 50,
        minCharge: (json['min_charge'] as num?)?.toDouble() ?? 50,
        maxDimensionsCm: json['max_dimensions_cm'] ?? '120 × 90 × 90',
      );
}

class MessageTemplateModel {
  final String id;
  final String managerLabel;
  final bool smsWhatsappEnabled;
  final List<String> triggerEvents;
  final String templateBody;

  const MessageTemplateModel({
    required this.id,
    required this.managerLabel,
    this.smsWhatsappEnabled = true,
    required this.triggerEvents,
    required this.templateBody,
  });

  MessageTemplateModel copyWith({
    bool? smsWhatsappEnabled,
    List<String>? triggerEvents,
    String? templateBody,
  }) {
    return MessageTemplateModel(
      id: id,
      managerLabel: managerLabel,
      smsWhatsappEnabled: smsWhatsappEnabled ?? this.smsWhatsappEnabled,
      triggerEvents: triggerEvents ?? this.triggerEvents,
      templateBody: templateBody ?? this.templateBody,
    );
  }

  factory MessageTemplateModel.fromJson(Map<String, dynamic> json) =>
      MessageTemplateModel(
        id: json['id'].toString(),
        managerLabel: json['manager_label'] ?? '',
        smsWhatsappEnabled: json['sms_whatsapp_enabled'] ?? true,
        triggerEvents: (json['trigger_events'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        templateBody: json['template_body'] ?? '',
      );
}

class ParcelStatusEntry {
  final String status;
  final String timestamp;
  final String location;
  final String actorName;
  final bool qrScanned;

  const ParcelStatusEntry({
    required this.status,
    required this.timestamp,
    required this.location,
    required this.actorName,
    this.qrScanned = false,
  });

  factory ParcelStatusEntry.fromJson(Map<String, dynamic> json) =>
      ParcelStatusEntry(
        status: json['status'] ?? '',
        timestamp: json['created_at'] ?? json['timestamp'] ?? '',
        location: json['location'] ?? '',
        actorName: json['actor_name'] ?? '',
        qrScanned: json['qr_scanned'] ?? false,
      );
}

class ParcelModel {
  final String id;
  final String parcelCode;
  final String trackingId;
  final String qrPayload;
  final String entryType;
  final String branchId;
  final String sourceName;
  final String senderName;
  final String senderMobile;
  final String senderAddress;
  final String receiverName;
  final String receiverMobile;
  final String destinationType;
  final String destinationName;
  final String destinationAddress;
  final String productType;
  final String description;
  final int quantity;
  final double weightKg;
  final String dimensionsCm;
  final String category;
  final double baseCharge;
  final double additionalCharge;
  final double totalCharge;
  final String status;
  final String managerId;
  final String managerName;
  final String? collectorId;
  final String collectorName;
  final String collectorPhone;
  final String createdAt;
  final String updatedAt;
  final List<ParcelStatusEntry> history;

  const ParcelModel({
    required this.id,
    required this.parcelCode,
    required this.trackingId,
    required this.qrPayload,
    required this.entryType,
    required this.branchId,
    required this.sourceName,
    required this.senderName,
    required this.senderMobile,
    required this.senderAddress,
    required this.receiverName,
    required this.receiverMobile,
    required this.destinationType,
    required this.destinationName,
    required this.destinationAddress,
    required this.productType,
    required this.description,
    required this.quantity,
    required this.weightKg,
    required this.dimensionsCm,
    required this.category,
    required this.baseCharge,
    required this.additionalCharge,
    required this.totalCharge,
    required this.status,
    required this.managerId,
    required this.managerName,
    this.collectorId,
    this.collectorName = 'Aravind S.',
    this.collectorPhone = '+91 98421 77650',
    required this.createdAt,
    required this.updatedAt,
    required this.history,
  });

  ParcelModel copyWith({
    String? status,
    String? updatedAt,
    String? collectorId,
    String? collectorName,
    String? collectorPhone,
    List<ParcelStatusEntry>? history,
  }) {
    return ParcelModel(
      id: id,
      parcelCode: parcelCode,
      trackingId: trackingId,
      qrPayload: qrPayload,
      entryType: entryType,
      branchId: branchId,
      sourceName: sourceName,
      senderName: senderName,
      senderMobile: senderMobile,
      senderAddress: senderAddress,
      receiverName: receiverName,
      receiverMobile: receiverMobile,
      destinationType: destinationType,
      destinationName: destinationName,
      destinationAddress: destinationAddress,
      productType: productType,
      description: description,
      quantity: quantity,
      weightKg: weightKg,
      dimensionsCm: dimensionsCm,
      category: category,
      baseCharge: baseCharge,
      additionalCharge: additionalCharge,
      totalCharge: totalCharge,
      status: status ?? this.status,
      managerId: managerId,
      managerName: managerName,
      collectorId: collectorId ?? this.collectorId,
      collectorName: collectorName ?? this.collectorName,
      collectorPhone: collectorPhone ?? this.collectorPhone,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      history: history ?? this.history,
    );
  }

  factory ParcelModel.fromJson(Map<String, dynamic> json) => ParcelModel(
        id: json['id'].toString(),
        parcelCode: json['parcel_code'] ?? '',
        trackingId: json['tracking_id'] ?? '',
        qrPayload: json['qr_payload'] ?? '',
        entryType: json['entry_type'] ?? 'Office Entry',
        branchId: json['branch_id']?.toString() ?? '',
        sourceName: json['source_name'] ?? '',
        senderName: json['sender_name'] ?? '',
        senderMobile: json['sender_mobile'] ?? '',
        senderAddress: json['sender_address'] ?? '',
        receiverName: json['receiver_name'] ?? '',
        receiverMobile: json['receiver_mobile'] ?? '',
        destinationType: json['destination_type'] ?? 'outside',
        destinationName: json['destination_name'] ?? '',
        destinationAddress: json['destination_address'] ?? '',
        productType: json['product_type'] ?? '',
        description: json['description'] ?? '',
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 1.0,
        dimensionsCm: json['dimensions_cm'] ?? '',
        category: json['category'] ?? '',
        baseCharge: (json['base_charge'] as num?)?.toDouble() ?? 0,
        additionalCharge: (json['additional_charge'] as num?)?.toDouble() ?? 0,
        totalCharge: (json['total_charge'] as num?)?.toDouble() ?? 0,
        status: json['status'] ?? 'Order Placed',
        managerId: json['manager_id']?.toString() ?? '',
        managerName: json['manager_name'] ?? 'Karthik R.',
        collectorId: json['collector_id']?.toString(),
        collectorName: json['collector_name'] ?? 'Aravind S.',
        collectorPhone: json['collector_phone'] ?? '+91 98421 77650',
        createdAt: json['created_at'] ?? '',
        updatedAt: json['updated_at'] ?? '',
        history: (json['history'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ParcelStatusEntry.fromJson)
            .toList(),
      );
}

class NotificationModel {
  final String id;
  final UserRole targetRole;
  final String title;
  final String subtitle;
  final String timestamp;
  final String category; // info, success, warning, qr, assigned
  final String? trackingId;

  const NotificationModel({
    required this.id,
    required this.targetRole,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.category,
    this.trackingId,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) =>
      NotificationModel(
        id: json['id'].toString(),
        targetRole:
            UserRole.fromString(json['target_role']?.toString() ?? 'admin'),
        title: json['title'] ?? '',
        subtitle: json['subtitle'] ?? '',
        timestamp: json['created_at'] ?? '',
        category: json['category'] ?? 'info',
        trackingId: json['parcel_tracking_id'],
      );
}

class ParcelDraft {
  String entryType;
  String branchId;
  String sourceName;
  String? shopId;
  String? shopCode;
  String shopName;
  String senderName;
  String senderMobile;
  String senderAddress;
  String receiverName;
  String receiverMobile;
  String receiverAddress;
  String destinationType;
  String destinationName;
  String destinationAddress;
  String productType;
  String description;
  int quantity;
  double weightKg;
  String dimensionsCm;
  String category;
  double baseCharge;
  double additionalCharge;
  double totalCharge;
  String? collectorId;
  String collectorName;
  String collectorPhone;

  ParcelDraft({
    this.entryType = 'Office Entry',
    this.branchId = 'b2',
    this.sourceName = 'MPT OFFICE (SVK_MPT)',
    this.shopId = 's1',
    this.shopCode = 'SHP-MPT-01',
    this.shopName = 'Sri Murugan Crackers',
    this.senderName = 'Murugan S. (Sri Murugan Crackers)',
    this.senderMobile = '+91 98421 44510',
    this.senderAddress = '14 Bypass Road, Sivakasi, TN 626123',
    this.receiverName = '',
    this.receiverMobile = '',
    this.receiverAddress = '',
    this.destinationType = 'outside',
    this.destinationName = 'Madurai Point Hub',
    this.destinationAddress = '42 West Masi Street, Madurai • +91 94431 22890',
    this.productType = 'Crackers Box',
    this.description = 'Festival Assorted Pack',
    this.quantity = 2,
    this.weightKg = 4.0,
    this.dimensionsCm = '20 × 20 × 15 cm',
    this.category = 'Medium',
    this.baseCharge = 220,
    this.additionalCharge = 0,
    this.totalCharge = 220,
    this.collectorId = 'u6',
    this.collectorName = 'Aravind S.',
    this.collectorPhone = '+91 98421 77650',
  });
}

class BranchSetupWizardDraft {
  String branchName = 'Coimbatore Point Office';
  String branchCode = 'SVK_CBE';
  String branchStatus = 'Active';
  String branchPhone = '+91 98422 88901';
  String branchEmail = 'cbe.branch@perammanparcel.in';
  String branchAddress = '48 Avinashi Road, Gandhipuram, Coimbatore, TN';
  String branchCity = 'Coimbatore';
  String branchPin = '641012';
  String? createdBranchId;

  String managerName = '';
  String managerPhone = '';
  String managerLogin = '';
  String managerPassword = '';
  String managerStatus = 'Active';
  String? createdManagerId;

  String collectorName = '';
  String collectorPhone = '';
  String collectorLogin = '';
  String collectorPassword = '';
  String collectorStatus = 'Active';
  String? createdCollectorId;
}

class ParcelBillItemModel {
  final double weightKg;
  final int quantity;
  final String description;

  const ParcelBillItemModel({
    required this.weightKg,
    required this.quantity,
    required this.description,
  });

  Map<String, dynamic> toJson() => {
        'weight_kg': weightKg,
        'quantity': quantity,
        'description': description,
      };

  factory ParcelBillItemModel.fromJson(Map<String, dynamic> json) =>
      ParcelBillItemModel(
        weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0.0,
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        description: json['description']?.toString() ?? '',
      );
}

class ParcelBillChargesModel {
  final double freightCharge;
  final double loadingCharge;
  final double unloadingCharge;
  final double pickupCharge;
  final double doorDeliveryCharge;
  final double otherCharge;
  final double additionalCharge;
  final double subtotal;
  final double discountAmount;
  final double grandTotal;

  const ParcelBillChargesModel({
    required this.freightCharge,
    required this.loadingCharge,
    required this.unloadingCharge,
    required this.pickupCharge,
    required this.doorDeliveryCharge,
    required this.otherCharge,
    required this.additionalCharge,
    required this.subtotal,
    required this.discountAmount,
    required this.grandTotal,
  });

  factory ParcelBillChargesModel.fromJson(Map<String, dynamic> json) =>
      ParcelBillChargesModel(
        freightCharge: (json['freight_charge'] as num?)?.toDouble() ?? 0.0,
        loadingCharge: (json['loading_charge'] as num?)?.toDouble() ?? 0.0,
        unloadingCharge: (json['unloading_charge'] as num?)?.toDouble() ?? 0.0,
        pickupCharge: (json['pickup_charge'] as num?)?.toDouble() ?? 0.0,
        doorDeliveryCharge:
            (json['door_delivery_charge'] as num?)?.toDouble() ?? 0.0,
        otherCharge: (json['other_charge'] as num?)?.toDouble() ?? 0.0,
        additionalCharge:
            (json['additional_charge'] as num?)?.toDouble() ?? 0.0,
        subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
        discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0.0,
        grandTotal: (json['grand_total'] as num?)?.toDouble() ?? 0.0,
      );
}

class ParcelBillCompanyModel {
  final String companyName;
  final String gstin;
  final String regOfficeAddress;
  final String branchName;
  final String branchCode;
  final String branchAddress;
  final String contactNumbers;

  const ParcelBillCompanyModel({
    required this.companyName,
    required this.gstin,
    required this.regOfficeAddress,
    required this.branchName,
    required this.branchCode,
    required this.branchAddress,
    required this.contactNumbers,
  });

  factory ParcelBillCompanyModel.fromJson(Map<String, dynamic> json) =>
      ParcelBillCompanyModel(
        companyName:
            json['company_name']?.toString() ?? 'PERAMMAN PARCEL SERVICE',
        gstin: json['gstin']?.toString() ?? '',
        regOfficeAddress: json['reg_office_address']?.toString() ?? '',
        branchName: json['branch_name']?.toString() ?? '',
        branchCode: json['branch_code']?.toString() ?? '',
        branchAddress: json['branch_address']?.toString() ?? '',
        contactNumbers: json['contact_numbers']?.toString() ?? '',
      );
}

class ParcelBillPartyModel {
  final String primaryName;
  final String contactPerson;
  final String phone;
  final String address;
  final String hubOrBranch;

  const ParcelBillPartyModel({
    required this.primaryName,
    required this.contactPerson,
    required this.phone,
    required this.address,
    required this.hubOrBranch,
  });

  factory ParcelBillPartyModel.fromSenderJson(Map<String, dynamic> json) =>
      ParcelBillPartyModel(
        primaryName: json['shop_name']?.toString() ?? '',
        contactPerson: json['contact_person']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        address: json['address']?.toString() ?? '',
        hubOrBranch: json['branch_info']?.toString() ?? '',
      );

  factory ParcelBillPartyModel.fromReceiverJson(Map<String, dynamic> json) =>
      ParcelBillPartyModel(
        primaryName: json['name']?.toString() ?? '',
        contactPerson: json['contact_person']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        address: json['address']?.toString() ?? '',
        hubOrBranch: json['destination_hub']?.toString() ?? '',
      );
}

class ParcelBillModel {
  final String billId;
  final String parcelId;
  final String lrNumber;
  final String trackingId;
  final String qrPayload;
  final String qrToken;
  final String billDate;
  final String bookingDate;
  final String bookingDateDisplay;
  final String bookingTime;
  final String paymentStatus;
  final String parcelStatus;
  final ParcelBillCompanyModel company;
  final ParcelBillPartyModel sender;
  final ParcelBillPartyModel receiver;
  final List<ParcelBillItemModel> items;
  final double totalWeightKg;
  final int totalParcels;
  final ParcelBillChargesModel charges;
  final String amountInWords;
  final List<String> terms;
  final String pdfFilename;

  const ParcelBillModel({
    required this.billId,
    required this.parcelId,
    required this.lrNumber,
    required this.trackingId,
    required this.qrPayload,
    required this.qrToken,
    required this.billDate,
    required this.bookingDate,
    required this.bookingDateDisplay,
    required this.bookingTime,
    required this.paymentStatus,
    required this.parcelStatus,
    required this.company,
    required this.sender,
    required this.receiver,
    required this.items,
    required this.totalWeightKg,
    required this.totalParcels,
    required this.charges,
    required this.amountInWords,
    required this.terms,
    required this.pdfFilename,
  });

  factory ParcelBillModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    final rawTerms = json['terms'] as List<dynamic>? ?? const [];
    return ParcelBillModel(
      billId: json['bill_id']?.toString() ?? '',
      parcelId: json['parcel_id']?.toString() ?? '',
      lrNumber: json['lr_number']?.toString() ?? '',
      trackingId: json['tracking_id']?.toString() ?? '',
      qrPayload: json['qr_payload']?.toString() ?? '',
      qrToken: json['qr_token']?.toString() ?? '',
      billDate: json['bill_date']?.toString() ?? '',
      bookingDate: json['booking_date']?.toString() ?? '',
      bookingDateDisplay: json['booking_date_display']?.toString() ?? '',
      bookingTime: json['booking_time']?.toString() ?? '',
      paymentStatus: json['payment_status']?.toString() ?? 'PAID',
      parcelStatus: json['parcel_status']?.toString() ?? 'Booked',
      company: ParcelBillCompanyModel.fromJson(
          (json['company'] as Map<String, dynamic>?) ?? const {}),
      sender: ParcelBillPartyModel.fromSenderJson(
          (json['sender'] as Map<String, dynamic>?) ?? const {}),
      receiver: ParcelBillPartyModel.fromReceiverJson(
          (json['receiver'] as Map<String, dynamic>?) ?? const {}),
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(ParcelBillItemModel.fromJson)
          .toList(),
      totalWeightKg: (json['total_weight_kg'] as num?)?.toDouble() ?? 0.0,
      totalParcels: (json['total_parcels'] as num?)?.toInt() ?? 1,
      charges: ParcelBillChargesModel.fromJson(
          (json['charges'] as Map<String, dynamic>?) ?? const {}),
      amountInWords: json['amount_in_words']?.toString() ?? '',
      terms: rawTerms.map((e) => e.toString()).toList(),
      pdfFilename: json['pdf_filename']?.toString() ?? 'Peramman_Parcel_Bill.pdf',
    );
  }
}
