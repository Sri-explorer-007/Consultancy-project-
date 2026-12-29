/// Named route constants across Shared, Admin, Manager, and Collector flows.
class AppRoutes {
  AppRoutes._();

  // Shared / Auth
  static const String splash = '/splash';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  static const String rulesRegulations = '/rules-regulations';

  // Admin
  static const String adminDashboard = '/admin/dashboard';
  static const String adminNotifications = '/admin/notifications';
  static const String adminBranches = '/admin/branches';
  static const String adminBranchDetails = '/admin/branch-details';
  static const String adminEditBranch = '/admin/edit-branch';
  static const String adminCreateBranchStep1 = '/admin/create-branch/step-1';
  static const String adminCreateBranchManagerStep2 =
      '/admin/create-branch/step-2';
  static const String adminCreateBranchCollectorStep3 =
      '/admin/create-branch/step-3';
  static const String adminAssignShopsStep4 = '/admin/create-branch/step-4';
  static const String adminUserManagement = '/admin/users';
  static const String adminManagerDetails = '/admin/manager-details';
  static const String adminAddEditManager = '/admin/manager-form';
  static const String adminCollectorDetails = '/admin/collector-details';
  static const String adminAddEditCollector = '/admin/collector-form';
  static const String adminShopManagement = '/admin/shops';
  static const String adminAddEditShop = '/admin/shop-form';
  static const String adminHubManagement = '/admin/hubs';
  static const String adminPricingConfig = '/admin/pricing';
  static const String adminMessageConfig = '/admin/messages';
  static const String adminParcels = '/admin/parcels';
  static const String adminParcelDetails = '/admin/parcel-details';
  static const String adminTrackParcel = '/admin/track-parcel';
  static const String adminReports = '/admin/reports';
  static const String adminSettings = '/admin/settings';
  static const String adminProfile = '/admin/profile';
  static const String adminChangePassword = '/admin/change-password';

  // Manager
  static const String managerDashboard = '/manager/dashboard';
  static const String managerNotifications = '/manager/notifications';
  static const String managerRegisterParcel = '/manager/register-parcel';
  static const String managerRegisterCharges = '/manager/register-charges';
  static const String managerAssignCollectorStep3 = '/manager/assign-collector';
  static const String managerConfirmParcel = '/manager/confirm-parcel';
  static const String managerParcelConfirmation = '/manager/parcel-confirmation';
  static const String managerParcelBill = '/manager/parcel-bill';
  static const String managerParcels = '/manager/parcels';
  static const String managerParcelDetails = '/manager/parcel-details';
  static const String managerQrScanner = '/manager/scan-qr';
  static const String managerTrackParcel = '/manager/track-parcel';
  static const String managerCollectors = '/manager/collectors';
  static const String managerAssignOrderDetails =
      '/manager/assign-order-details';
  static const String managerReports = '/manager/reports';
  static const String managerSettings = '/manager/settings';
  static const String managerProfile = '/manager/profile';
  static const String managerBranchDetails = '/manager/branch-details';
  static const String managerAssignedShops = '/manager/assigned-shops';
  static const String managerChangePassword = '/manager/change-password';

  // Collector
  static const String collectorDashboard = '/collector/dashboard';
  static const String collectorNotifications = '/collector/notifications';
  static const String collectorMyOrders = '/collector/orders';
  static const String collectorOrderDetails = '/collector/order-details';
  static const String collectorQrScanner = '/collector/scan-qr';
  static const String collectorOrderHistory = '/collector/history';
  static const String collectorProfile = '/collector/profile';
  static const String collectorEditProfile = '/collector/edit-profile';
  static const String collectorChangePassword = '/collector/change-password';
}
