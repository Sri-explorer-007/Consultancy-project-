import 'dart:typed_data';
import '../models/models.dart';
import '../services/api_client.dart';

class ApiEndpoints {
  ApiEndpoints._();

  static const String login = '/api/v1/auth/login';
  static const String changePassword = '/api/v1/auth/change-password';
  static const String resetPassword = '/api/v1/auth/reset-password';
  static const String profile = '/api/v1/profile';
  static const String branches = '/api/v1/branches';
  static const String users = '/api/v1/users';
  static const String shops = '/api/v1/shops';
  static const String hubs = '/api/v1/hubs';
  static const String receivers = '/api/v1/receivers';
  static const String pricing = '/api/v1/pricing';
  static const String messages = '/api/v1/messages';
  static const String parcels = '/api/v1/parcels';
  static const String verifyQr = '/api/v1/parcels/verify-qr';
  static const String notifications = '/api/v1/notifications';
  static const String billSettings = '/api/v1/bill-settings';
}

class SyncSnapshot {
  const SyncSnapshot({
    required this.branches,
    required this.users,
    required this.shops,
    required this.hubs,
    required this.receivers,
    required this.pricing,
    required this.messageTemplates,
    required this.parcels,
    required this.notifications,
  });

  final List<BranchModel> branches;
  final List<AppUser> users;
  final List<ShopModel> shops;
  final List<HubModel> hubs;
  final List<ReceiverModel> receivers;
  final PricingConfigModel? pricing;
  final List<MessageTemplateModel> messageTemplates;
  final List<ParcelModel> parcels;
  final List<NotificationModel> notifications;
}

class AuthSessionResult {
  const AuthSessionResult({required this.user, this.token});

  final AppUser user;
  final String? token;
}

class ParcelRepository {
  ParcelRepository(this.apiClient);

  final ApiClient apiClient;

  String? get token => apiClient.token;

  void setToken(String? value) => apiClient.setToken(value);

  Future<AuthSessionResult> login({
    required String loginId,
    required String password,
    required UserRole role,
  }) async {
    final res = await apiClient.post(ApiEndpoints.login, {
      'loginId': loginId,
      'password': password,
      'role': role.name,
    });
    final token = res['token'] as String?;
    if (token != null) {
      apiClient.setToken(token);
    }
    return AuthSessionResult(
      user: AppUser.fromJson(res['user'] as Map<String, dynamic>),
      token: token,
    );
  }

  Future<AppUser?> fetchProfile() async {
    final res = await apiClient.get(ApiEndpoints.profile);
    final json = res['user'];
    return json is Map<String, dynamic> ? AppUser.fromJson(json) : null;
  }

  Future<void> updateProfile({
    required String name,
    required String email,
    required String phone,
  }) async {
    await apiClient.put(ApiEndpoints.profile, {
      'name': name,
      'email': email,
      'phone': phone,
    });
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await apiClient.post(ApiEndpoints.changePassword, {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  Future<void> resetPassword({
    required String contact,
    required String otp,
    required String newPassword,
  }) async {
    await apiClient.post(ApiEndpoints.resetPassword, {
      'contact': contact,
      'otp': otp,
      'newPassword': newPassword,
    });
  }

  /// Syncs initial workspace state; the backend must scope `/api/v1/shops`
  /// to shops assigned to the authenticated Manager role.
  Future<SyncSnapshot> fetchInitialSync() async {
    final results = await Future.wait([
      apiClient.get(ApiEndpoints.branches),
      apiClient.get(ApiEndpoints.users),
      apiClient.get(ApiEndpoints.shops),
      apiClient.get(ApiEndpoints.hubs),
      apiClient.get(ApiEndpoints.receivers),
      apiClient.get(ApiEndpoints.pricing),
      apiClient.get(ApiEndpoints.messages),
      apiClient.get(ApiEndpoints.parcels),
      apiClient.get(ApiEndpoints.notifications),
    ]);

    List<T> parseList<T>(
      Map<String, dynamic> source,
      String key,
      T Function(Map<String, dynamic>) mapper,
    ) {
      final raw = source[key] as List<dynamic>? ?? const [];
      return raw.whereType<Map<String, dynamic>>().map(mapper).toList();
    }

    final pricingJson = results[5]['pricing'];
    return SyncSnapshot(
      branches: parseList(results[0], 'branches', BranchModel.fromJson),
      users: parseList(results[1], 'users', AppUser.fromJson),
      shops: parseList(results[2], 'shops', ShopModel.fromJson),
      hubs: parseList(results[3], 'hubs', HubModel.fromJson),
      receivers: parseList(results[4], 'receivers', ReceiverModel.fromJson),
      pricing: pricingJson is Map<String, dynamic>
          ? PricingConfigModel.fromJson(pricingJson)
          : null,
      messageTemplates:
          parseList(results[6], 'templates', MessageTemplateModel.fromJson),
      parcels: parseList(results[7], 'parcels', ParcelModel.fromJson),
      notifications:
          parseList(results[8], 'notifications', NotificationModel.fromJson),
    );
  }

  Future<BranchModel?> createBranch(BranchModel branch) async {
    final res = await apiClient.post(ApiEndpoints.branches, {
      'name': branch.name,
      'code': branch.code,
      'status': branch.status,
      'phone': branch.phone,
      'email': branch.email,
      'address': branch.address,
      'city': branch.city,
      'pincode': branch.pincode,
    });
    final json = res['branch'];
    return json is Map<String, dynamic> ? BranchModel.fromJson(json) : null;
  }

  Future<void> updateBranchStatus(int branchId, String status) async {
    await apiClient.patch('${ApiEndpoints.branches}/$branchId/status', {
      'status': status,
    });
  }

  Future<void> updateBranch(int branchId, BranchModel branch) async {
    await apiClient.put('${ApiEndpoints.branches}/$branchId', {
      'name': branch.name,
      'code': branch.code,
      'status': branch.status,
      'phone': branch.phone,
      'email': branch.email,
      'address': branch.address,
      'city': branch.city,
      'pincode': branch.pincode,
    });
  }

  Future<void> deleteBranch(int branchId) async {
    await apiClient.delete('${ApiEndpoints.branches}/$branchId');
  }

  Future<void> assignShopsToBranch(int branchId, List<int> shopIds) async {
    await apiClient.post('${ApiEndpoints.branches}/$branchId/assign-shops', {
      'shopIds': shopIds,
    });
  }

  Future<AppUser?> createUser(
    AppUser user, {
    int? branchId,
    int? parentManagerId,
  }) async {
    final res = await apiClient.post(ApiEndpoints.users, {
      'name': user.name,
      'role': user.role.name,
      'loginId': user.loginId,
      'email': user.email,
      'phone': user.phone,
      'password': user.password,
      'branchId': branchId,
      if (parentManagerId != null) 'parentManagerId': parentManagerId,
      if (user.assignedShopName != null)
        'assignedShopName': user.assignedShopName,
      'status': user.status,
    });
    final json = res['user'];
    return json is Map<String, dynamic> ? AppUser.fromJson(json) : null;
  }

  Future<AppUser?> updateUser(
    int userId,
    AppUser user, {
    int? branchId,
    int? parentManagerId,
  }) async {
    final res = await apiClient.put('${ApiEndpoints.users}/$userId', {
      'name': user.name,
      'loginId': user.loginId,
      if (user.password.isNotEmpty && user.password != '••••••••')
        'password': user.password,
      'phone': user.phone,
      'branchId': branchId,
      if (parentManagerId != null) 'parentManagerId': parentManagerId,
      if (user.assignedShopName != null)
        'assignedShopName': user.assignedShopName,
      'status': user.status,
    });
    final json = res['user'];
    return json is Map<String, dynamic> ? AppUser.fromJson(json) : null;
  }

  Future<void> updateUserStatus(int userId, String status) async {
    await apiClient.patch('${ApiEndpoints.users}/$userId/status', {
      'status': status,
    });
  }

  Future<void> deleteUser(int userId) async {
    await apiClient.delete('${ApiEndpoints.users}/$userId');
  }

  Future<ShopModel?> createShop(
    ShopModel shop, {
    int? branchId,
    int? managerId,
  }) async {
    final res = await apiClient.post(ApiEndpoints.shops, {
      'shopCode': shop.shopCode,
      'name': shop.name,
      'phone': shop.phone,
      'address': shop.address,
      'branchId': branchId,
      'managerId': managerId,
    });
    final json = res['shop'];
    return json is Map<String, dynamic> ? ShopModel.fromJson(json) : null;
  }

  Future<void> updateShop(
    int shopId,
    ShopModel shop, {
    int? branchId,
    int? managerId,
  }) async {
    await apiClient.put('${ApiEndpoints.shops}/$shopId', {
      'name': shop.name,
      'phone': shop.phone,
      'address': shop.address,
      'branchId': branchId,
      'managerId': managerId,
    });
  }

  Future<void> deleteShop(int shopId) async {
    await apiClient.delete('${ApiEndpoints.shops}/$shopId');
  }

  Future<HubModel?> createHub(HubModel hub) async {
    final res = await apiClient.post(ApiEndpoints.hubs, {
      'name': hub.name,
      'location': hub.location,
      'phone': hub.phone,
      'address': hub.address,
    });
    final json = res['hub'];
    return json is Map<String, dynamic> ? HubModel.fromJson(json) : null;
  }

  Future<void> updateHubStatus(int hubId, String status) async {
    await apiClient.patch('${ApiEndpoints.hubs}/$hubId/status', {
      'status': status,
    });
  }

  Future<void> updatePricing(PricingConfigModel config) async {
    await apiClient.put(ApiEndpoints.pricing, {
      'productTypes': config.productTypes,
      'smallRate': config.smallRate,
      'mediumRate': config.mediumRate,
      'largeRate': config.largeRate,
      'collectionCharge': config.collectionCharge,
      'maxWeightKg': config.maxWeightKg,
      'minCharge': config.minCharge,
      'maxDimensionsCm': config.maxDimensionsCm,
    });
  }

  Future<void> updateMessageTemplate(MessageTemplateModel template) async {
    await apiClient.put(ApiEndpoints.messages, {
      'id': int.tryParse(template.id) ?? 1,
      'smsWhatsappEnabled': template.smsWhatsappEnabled,
      'triggerEvents': template.triggerEvents,
      'templateBody': template.templateBody,
    });
  }

  /// Persists an Office Entry parcel; the backend must verify that `shopId`
  /// belongs to the authenticated Manager before accepting the order.
  Future<ParcelModel?> createParcel(Map<String, dynamic> payload) async {
    final res = await apiClient.post(ApiEndpoints.parcels, payload);
    final json = res['parcel'];
    return json is Map<String, dynamic> ? ParcelModel.fromJson(json) : null;
  }

  Future<ParcelModel?> verifyQr(String qrPayload) async {
    final res = await apiClient.post(ApiEndpoints.verifyQr, {
      'qrPayload': qrPayload,
    });
    final json = res['parcel'];
    return json is Map<String, dynamic> ? ParcelModel.fromJson(json) : null;
  }

  Future<ParcelModel?> scanParcel({
    required int parcelId,
    required String status,
    required String location,
    String? qrPayload,
  }) async {
    final res = await apiClient.post('${ApiEndpoints.parcels}/$parcelId/scan', {
      'status': status,
      'location': location,
      if (qrPayload != null && qrPayload.isNotEmpty) 'qrPayload': qrPayload,
    });
    final json = res['parcel'];
    return json is Map<String, dynamic> ? ParcelModel.fromJson(json) : null;
  }

  Future<void> clearNotifications() async {
    await apiClient.delete(ApiEndpoints.notifications);
  }

  Future<ParcelModel?> fetchParcelById(int parcelId) async {
    final res = await apiClient.get('${ApiEndpoints.parcels}/$parcelId');
    final json = res['parcel'];
    return json is Map<String, dynamic> ? ParcelModel.fromJson(json) : null;
  }

  Future<ParcelBillModel> generateOrFetchBill(
    int parcelId, {
    Map<String, dynamic>? body,
  }) async {
    final res = await apiClient.post(
      '${ApiEndpoints.parcels}/$parcelId/bill',
      body ?? const <String, dynamic>{},
    );
    final json = res['bill'];
    if (json is! Map<String, dynamic>) {
      throw ApiException('Invalid bill response from server.', 500);
    }
    return ParcelBillModel.fromJson(json);
  }

  Future<ParcelBillModel> fetchBill(int parcelId) async {
    final res = await apiClient.get('${ApiEndpoints.parcels}/$parcelId/bill');
    final json = res['bill'];
    if (json is! Map<String, dynamic>) {
      throw ApiException('Invalid bill response from server.', 500);
    }
    return ParcelBillModel.fromJson(json);
  }

  Future<Uint8List> fetchBillPdfBytes(int parcelId) async {
    return apiClient.getBytes('${ApiEndpoints.parcels}/$parcelId/bill/pdf');
  }

  Future<Map<String, dynamic>> fetchBillSettings() async {
    return apiClient.get(ApiEndpoints.billSettings);
  }

  Future<Map<String, dynamic>> updateBillSettings(
      Map<String, dynamic> payload) async {
    return apiClient.put(ApiEndpoints.billSettings, payload);
  }
}
