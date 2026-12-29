import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/constants/app_routes.dart';
import 'core/theme/app_theme.dart';
import 'data/models/models.dart';
import 'screens/admin/admin_branch_wizard_screens.dart';
import 'screens/admin/admin_branches_screen.dart';
import 'screens/admin/admin_config_screens.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/admin_notifications_screen.dart';
import 'screens/admin/admin_parcels_reports_settings_screens.dart';
import 'screens/admin/admin_shops_hubs_screens.dart';
import 'screens/admin/admin_users_screens.dart';
import 'screens/collector/collector_screens.dart';
import 'screens/manager/manager_collectors_reports_settings_screens.dart';
import 'screens/manager/manager_confirmation_bill_screens.dart';
import 'screens/manager/manager_dashboard_screen.dart';
import 'screens/manager/manager_parcels_qr_screens.dart';
import 'screens/manager/manager_registration_screens.dart';
import 'screens/shared/forgot_password_screen.dart';
import 'screens/shared/login_screen.dart';
import 'screens/shared/reset_password_screen.dart';
import 'screens/shared/rules_regulations_screen.dart';
import 'screens/shared/splash_screen.dart';
import 'state/app_state.dart';

class PerammanParcelApp extends StatelessWidget {
  const PerammanParcelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Peramman Parcel Service',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      initialRoute: AppRoutes.splash,
      onGenerateRoute: (settings) {
        final state = context.read<AppState>();
        final route = settings.name ?? AppRoutes.splash;
        final args = settings.arguments;

        // Role-based access guard for protected routes
        final isProtectedAdmin = route.startsWith('/admin/');
        final isProtectedManager = route.startsWith('/manager/');
        final isProtectedCollector = route.startsWith('/collector/');

        if (isProtectedAdmin || isProtectedManager || isProtectedCollector) {
          if (!state.isAuthenticated) {
            return MaterialPageRoute(
              settings: const RouteSettings(name: AppRoutes.login),
              builder: (_) => const LoginScreen(),
            );
          }
          final role = state.currentRole!;
          final allowedAdminRegister =
              role == UserRole.admin && route.startsWith('/manager/register');
          final allowedAdminConfirm = role == UserRole.admin &&
              (route == AppRoutes.managerAssignCollectorStep3 ||
                  route == AppRoutes.managerConfirmParcel ||
                  route == AppRoutes.managerParcelConfirmation ||
                  route == AppRoutes.managerParcelBill);

          if (isProtectedAdmin && role != UserRole.admin) {
            return _deniedRoute(role);
          }
          if (isProtectedManager &&
              role != UserRole.manager &&
              !allowedAdminRegister &&
              !allowedAdminConfirm) {
            return _deniedRoute(role);
          }
          if (isProtectedCollector && role != UserRole.collector) {
            return _deniedRoute(role);
          }
        }

        return MaterialPageRoute(
          settings: settings,
          builder: (_) => _buildScreen(route, args),
        );
      },
    );
  }

  MaterialPageRoute<void> _deniedRoute(UserRole activeRole) {
    final home = switch (activeRole) {
      UserRole.admin => const AdminDashboardScreen(),
      UserRole.manager => const ManagerDashboardScreen(),
      UserRole.collector => const CollectorDashboardScreen(),
    };
    return MaterialPageRoute(builder: (_) => home);
  }

  Widget _buildScreen(String route, Object? args) {
    switch (route) {
      // Shared / Auth
      case AppRoutes.splash:
        return SplashScreen(
          initialRole: args is UserRole ? args : UserRole.admin,
        );
      case AppRoutes.login:
        return LoginScreen(
          initialRole: args is UserRole ? args : UserRole.admin,
        );
      case AppRoutes.forgotPassword:
        return ForgotPasswordScreen(
          initialRole: args is UserRole ? args : UserRole.admin,
        );
      case AppRoutes.resetPassword:
        return ResetPasswordScreen(
          contact: args is String ? args : 'admin@peramman.com',
        );
      case AppRoutes.rulesRegulations:
        return const RulesRegulationsScreen();

      // Admin
      case AppRoutes.adminDashboard:
        return const AdminDashboardScreen();
      case AppRoutes.adminNotifications:
        return const AdminNotificationsScreen();
      case AppRoutes.adminBranches:
        return const AdminBranchesScreen();
      case AppRoutes.adminBranchDetails:
        return const AdminBranchDetailsScreen();
      case AppRoutes.adminEditBranch:
        return AdminEditBranchScreen(
          branchId: args is String ? args : null,
        );
      case AppRoutes.adminCreateBranchStep1:
        return const AdminCreateBranchStep1Screen();
      case AppRoutes.adminCreateBranchManagerStep2:
        return const AdminCreateBranchManagerStep2Screen();
      case AppRoutes.adminCreateBranchCollectorStep3:
        return const AdminCreateBranchCollectorStep3Screen();
      case AppRoutes.adminAssignShopsStep4:
        return const AdminAssignShopsStep4Screen();
      case AppRoutes.adminUserManagement:
        return const AdminUserManagementScreen();
      case AppRoutes.adminManagerDetails:
        return const AdminManagerDetailsScreen();
      case AppRoutes.adminAddEditManager:
        return AdminAddEditManagerScreen(
          args: args is Map<String, dynamic> ? args : null,
        );
      case AppRoutes.adminCollectorDetails:
        return const AdminCollectorDetailsScreen();
      case AppRoutes.adminAddEditCollector:
        return AdminAddEditCollectorScreen(
          args: args is Map<String, dynamic> ? args : null,
        );
      case AppRoutes.adminShopManagement:
        return const AdminShopManagementScreen();
      case AppRoutes.adminAddEditShop:
        final map = args is Map<String, dynamic> ? args : null;
        return AdminAddEditShopScreen(isEdit: map?['edit'] == true);
      case AppRoutes.adminHubManagement:
        return const AdminHubManagementScreen();
      case AppRoutes.adminPricingConfig:
        return const AdminPricingConfigScreen();
      case AppRoutes.adminMessageConfig:
        return const AdminMessageConfigScreen();
      case AppRoutes.adminParcels:
        return const AdminParcelsScreen();
      case AppRoutes.adminParcelDetails:
        return const AdminParcelDetailsScreen();
      case AppRoutes.adminTrackParcel:
        return const AdminTrackParcelScreen();
      case AppRoutes.adminReports:
        return const AdminReportsScreen();
      case AppRoutes.adminSettings:
        return const AdminSettingsScreen();
      case AppRoutes.adminProfile:
        return const AdminProfileScreen();
      case AppRoutes.adminChangePassword:
        return const AdminChangePasswordScreen();

      // Manager
      case AppRoutes.managerDashboard:
        return const ManagerDashboardScreen();
      case AppRoutes.managerNotifications:
        return const ManagerNotificationsScreen();
      case AppRoutes.managerRegisterParcel:
        return const ManagerRegisterParcelScreen();
      case AppRoutes.managerRegisterCharges:
        return const ManagerRegisterChargesScreen();
      case AppRoutes.managerAssignCollectorStep3:
        return const ManagerAssignCollectorScreen();
      case AppRoutes.managerConfirmParcel:
        return const ManagerConfirmParcelScreen();
      case AppRoutes.managerParcelConfirmation:
        return ManagerParcelConfirmationScreen(
          parcelId: args is String ? args : null,
        );
      case AppRoutes.managerParcelBill:
        return ManagerParcelBillScreen(
          parcelId: args is String ? args : null,
        );
      case AppRoutes.managerParcels:
        return const ManagerParcelsScreen();
      case AppRoutes.managerParcelDetails:
        return const ManagerParcelDetailsScreen();
      case AppRoutes.managerQrScanner:
        return const ManagerQrScannerScreen();
      case AppRoutes.managerTrackParcel:
        return const ManagerTrackParcelScreen();
      case AppRoutes.managerCollectors:
        return const ManagerCollectorsScreen();
      case AppRoutes.managerAssignOrderDetails:
        return const ManagerAssignOrderDetailsScreen();
      case AppRoutes.managerReports:
        return const ManagerReportsScreen();
      case AppRoutes.managerSettings:
        return const ManagerSettingsScreen();
      case AppRoutes.managerProfile:
        return const ManagerProfileScreen();
      case AppRoutes.managerBranchDetails:
        return const ManagerBranchDetailsScreen();
      case AppRoutes.managerAssignedShops:
        return const MyAssignedShopDetailsScreen();
      case AppRoutes.managerChangePassword:
        return const ManagerChangePasswordScreen();

      // Collector
      case AppRoutes.collectorDashboard:
        return const CollectorDashboardScreen();
      case AppRoutes.collectorNotifications:
        return const CollectorNotificationsScreen();
      case AppRoutes.collectorMyOrders:
        return const CollectorMyOrdersScreen();
      case AppRoutes.collectorOrderDetails:
        return const CollectorOrderDetailsScreen();
      case AppRoutes.collectorQrScanner:
        return const CollectorQrScannerScreen();
      case AppRoutes.collectorOrderHistory:
        return const CollectorOrderHistoryScreen();
      case AppRoutes.collectorProfile:
        return const CollectorProfileScreen();
      case AppRoutes.collectorEditProfile:
        return const CollectorEditProfileScreen();
      case AppRoutes.collectorChangePassword:
        return const CollectorChangePasswordScreen();

      default:
        return const SplashScreen();
    }
  }
}
