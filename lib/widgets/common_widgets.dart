import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../core/constants/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../data/models/models.dart';

/// Constrains mobile-first 390px-448px layout cleanly on any screen size.
class MobileFrame extends StatelessWidget {
  const MobileFrame({super.key, required this.child, this.backgroundColor});

  final Widget child;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: backgroundColor ?? AppColors.surface,
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 448),
        child: child,
      ),
    );
  }
}

/// White contextual header with 1px bottom hairline (#DCE4F2).
class WhiteAppHeader extends StatelessWidget implements PreferredSizeWidget {
  const WhiteAppHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.showBack = true,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBack;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border(bottom: BorderSide(color: AppColors.outlineVariant)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (showBack)
                IconButton(
                  onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, size: 22),
                  color: AppColors.brandNavy,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                  ),
                )
              else
                const SizedBox(width: 36),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppTypography.titleLg(color: AppColors.brandNavy),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              trailing ?? const SizedBox(width: 36),
            ],
          ),
        ),
      ),
    );
  }
}

/// Solid Cobalt Blue header (#0043AA), optionally with 24px bottom curve.
class CobaltHeader extends StatelessWidget {
  const CobaltHeader({
    super.key,
    this.title,
    this.onBack,
    this.leading,
    this.trailing,
    this.curved = false,
    this.bottomPadding = 16,
  });

  final String? title;
  final VoidCallback? onBack;
  final Widget? leading;
  final Widget? trailing;
  final bool curved;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: curved
            ? const BorderRadius.vertical(bottom: Radius.circular(24))
            : BorderRadius.zero,
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              leading ??
                  (onBack != null
                      ? IconButton(
                          onPressed: onBack,
                          icon: const Icon(Icons.arrow_back, size: 22),
                          color: Colors.white,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(36, 36),
                            padding: EdgeInsets.zero,
                          ),
                        )
                      : const SizedBox(width: 36)),
              if (title != null)
                Expanded(
                  child: Text(
                    title!,
                    textAlign: leading == null && onBack == null
                        ? TextAlign.left
                        : TextAlign.center,
                    style: AppTypography.titleLg(color: Colors.white),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              trailing ?? const SizedBox(width: 36),
            ],
          ),
        ),
      ),
    );
  }
}

/// Elevated white card with subtle border and shadow.
class StitchCard extends StatelessWidget {
  const StitchCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 16,
    this.color = AppColors.surfaceContainerLowest,
    this.borderColor = AppColors.outlineVariant,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color color;
  final Color borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: padding,
      child: child,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandNavy.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                child: content,
              ),
      ),
    );
  }
}

/// Semantic status pill badge for parcel, branch, and user states.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final lower = label.toLowerCase();
    late Color bg;
    late Color fg;
    if (lower.contains('deliver') ||
        lower == 'active' ||
        lower == 'verified' ||
        lower == 'qr ready' ||
        lower == 'order placed') {
      if (lower == 'order placed') {
        bg = AppColors.primaryContainer;
        fg = AppColors.onPrimaryContainer;
      } else {
        bg = AppColors.successContainer;
        fg = AppColors.onSuccessContainer;
      }
    } else if (lower.contains('pending') ||
        lower.contains('awaiting') ||
        lower.contains('warning')) {
      bg = AppColors.warningContainer;
      fg = AppColors.onWarningContainer;
    } else if (lower.contains('dispatch') || lower.contains('transit')) {
      bg = lower.contains('dispatch')
          ? AppColors.infoContainer
          : AppColors.primaryContainer;
      fg = lower.contains('dispatch')
          ? AppColors.onInfoContainer
          : AppColors.primary;
    } else if (lower.contains('collect') || lower.contains('packed')) {
      bg = AppColors.collectedContainer;
      fg = AppColors.onCollectedContainer;
    } else if (lower == 'inactive') {
      bg = AppColors.surfaceContainerHigh;
      fg = AppColors.onSurfaceVariant;
    } else if (lower.contains('available')) {
      bg = AppColors.successContainer;
      fg = AppColors.onSuccessContainer;
    } else {
      bg = AppColors.primaryContainer;
      fg = AppColors.onPrimaryContainer;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        label,
        style: AppTypography.labelSm(color: fg)
            .copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Tonal KPI metric tile used across Admin, Manager, and Collector dashboards.
class KpiTile extends StatelessWidget {
  const KpiTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.backgroundColor = AppColors.surfaceContainerLow,
    this.contentColor = AppColors.brandNavy,
    this.iconColor = AppColors.primary,
    this.onTap,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color backgroundColor;
  final Color contentColor;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.titleLg(color: contentColor),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.labelSm(
              color: backgroundColor == AppColors.surfaceContainerLow
                  ? AppColors.onSurfaceVariant
                  : contentColor,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: content,
      ),
    );
  }
}

/// 3-role segmented toggle (`Admin` / `Manager` / `Collector`).
class RoleSegmentedSwitch extends StatelessWidget {
  const RoleSegmentedSwitch({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final UserRole selected;
  final ValueChanged<UserRole> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF4FF),
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Row(
        children: UserRole.values.map((role) {
          final isSel = role == selected;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(role),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  gradient: isSel
                      ? const LinearGradient(
                          colors: [Color(0xFF0055D4), AppColors.primary],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(9999),
                  boxShadow: isSel
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  role.label,
                  style: AppTypography.labelMd(
                    color: isSel ? Colors.white : AppColors.brandNavy,
                  ).copyWith(
                      fontWeight: isSel ? FontWeight.w700 : FontWeight.w600),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Full-width primary Cobalt Blue button (rounded-md 12px or pill 9999px).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.pill = false,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool pill;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: pill ? 4 : 0,
          shadowColor: AppColors.primary.withValues(alpha: 0.3),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pill ? 9999 : 12),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelLg(color: Colors.white),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Notification bell button with unread red count badge.
class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: onTap,
          icon: const Icon(Icons.notifications_outlined,
              color: Colors.white, size: 24),
        ),
        if (count > 0)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(9999),
              ),
              alignment: Alignment.center,
              child: Text(
                count.toString(),
                style: AppTypography.labelSm(color: Colors.white)
                    .copyWith(fontSize: 10),
              ),
            ),
          ),
      ],
    );
  }
}

/// Inline success or error status banner used across forms.
class InlineBanner extends StatelessWidget {
  const InlineBanner({
    super.key,
    required this.message,
    this.isError = false,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isError ? AppColors.errorContainer : AppColors.successContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AppTypography.bodySm(
          color: isError
              ? AppColors.onErrorContainer
              : AppColors.onSuccessContainer,
        ).copyWith(fontWeight: FontWeight.w500),
      ),
    );
  }
}

/// 5-Tab Bottom Navigation Bar for Admin, Manager, and Collector.
class RoleBottomNav extends StatelessWidget {
  const RoleBottomNav({
    super.key,
    required this.role,
    required this.activeIndex,
  });

  final UserRole role;
  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    final items = switch (role) {
      UserRole.admin => const [
          _NavItem('Home', Icons.home_outlined, Icons.home,
              AppRoutes.adminDashboard),
          _NavItem('Branches', Icons.apartment_outlined, Icons.apartment,
              AppRoutes.adminBranches),
          _NavItem('Orders', Icons.inventory_2_outlined, Icons.inventory_2,
              AppRoutes.adminParcels),
          _NavItem('Reports', Icons.bar_chart_outlined, Icons.bar_chart,
              AppRoutes.adminReports),
          _NavItem('Settings', Icons.settings_outlined, Icons.settings,
              AppRoutes.adminSettings),
        ],
      UserRole.manager => const [
          _NavItem('Home', Icons.home_outlined, Icons.home,
              AppRoutes.managerDashboard),
          _NavItem('Orders', Icons.inventory_2_outlined, Icons.inventory_2,
              AppRoutes.managerParcels),
          _NavItem('Collectors', Icons.delivery_dining_outlined,
              Icons.delivery_dining, AppRoutes.managerCollectors),
          _NavItem('History', Icons.history_outlined, Icons.history,
              AppRoutes.managerReports),
          _NavItem('Profile', Icons.person_outline, Icons.person,
              AppRoutes.managerSettings),
        ],
      UserRole.collector => const [
          _NavItem('Home', Icons.home_outlined, Icons.home,
              AppRoutes.collectorDashboard),
          _NavItem('My Orders', Icons.inventory_2_outlined, Icons.inventory_2,
              AppRoutes.collectorMyOrders),
          _NavItem('Scan QR', Icons.qr_code_scanner, Icons.qr_code_scanner,
              AppRoutes.collectorQrScanner),
          _NavItem('History', Icons.history_outlined, Icons.history,
              AppRoutes.collectorOrderHistory),
          _NavItem('Profile', Icons.person_outline, Icons.person,
              AppRoutes.collectorProfile),
        ],
    };

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border(top: BorderSide(color: AppColors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: List.generate(items.length, (i) {
              final item = items[i];
              final isActive = i == activeIndex;
              return Expanded(
                child: InkWell(
                  onTap: isActive
                      ? null
                      : () => Navigator.of(context)
                          .pushReplacementNamed(item.route),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isActive ? item.activeIcon : item.icon,
                        size: 22,
                        color: isActive
                            ? AppColors.primary
                            : AppColors.onSurfaceVariant,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelSm(
                          color: isActive
                              ? AppColors.primary
                              : AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String route;
  const _NavItem(this.label, this.icon, this.activeIcon, this.route);
}

/// CustomPainter donut chart matching `admin_reports/code.html`.
class BranchDonutChart extends StatelessWidget {
  const BranchDonutChart({
    super.key,
    required this.segments,
  });

  final List<DonutSegment> segments;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 112,
      child: CustomPaint(
        painter: _DonutPainter(segments),
      ),
    );
  }
}

class DonutSegment {
  final String label;
  final double fraction;
  final Color color;
  const DonutSegment(this.label, this.fraction, this.color);
}

class _DonutPainter extends CustomPainter {
  final List<DonutSegment> segments;
  _DonutPainter(this.segments);

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = 14.0;
    final rect = Offset(strokeWidth / 2, strokeWidth / 2) &
        Size(size.width - strokeWidth, size.height - strokeWidth);
    final bgPaint = Paint()
      ..color = AppColors.surfaceContainer
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, bgPaint);

    double startAngle = -math.pi / 2;
    for (final seg in segments) {
      final sweep = seg.fraction * math.pi * 2;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawArc(rect, startAngle, sweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) => false;
}

/// Offline-safe vector fallback for the Splash Hero Illustration.
class SplashHeroFallback extends StatelessWidget {
  const SplashHeroFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE8F0FE), AppColors.surface],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 40,
            right: 48,
            child: Icon(Icons.location_on,
                size: 54, color: AppColors.primary.withValues(alpha: 0.25)),
          ),
          Positioned(
            top: 70,
            left: 44,
            child: Icon(Icons.route,
                size: 64, color: AppColors.info.withValues(alpha: 0.22)),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.14),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.local_shipping_rounded,
                  size: 76,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shared key-value summary row used across confirmation and profile cards.
class SummaryPair extends StatelessWidget {
  const SummaryPair(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: AppTypography.bodySm(color: AppColors.onSurfaceVariant)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.labelMd(color: AppColors.brandNavy),
            ),
          ),
        ],
      ),
    );
  }
}

/// Camera and manual-fallback QR scanner viewfinder.
class QrCameraViewfinder extends StatefulWidget {
  const QrCameraViewfinder({
    super.key,
    required this.controller,
    required this.onCodeDetected,
    this.isVerifying = false,
    this.subtitle = 'Align parcel QR code inside the frame',
    this.onRetryCamera,
  });

  final MobileScannerController? controller;
  final ValueChanged<String> onCodeDetected;
  final bool isVerifying;
  final String subtitle;
  final VoidCallback? onRetryCamera;

  @override
  State<QrCameraViewfinder> createState() => _QrCameraViewfinderState();
}

class _QrCameraViewfinderState extends State<QrCameraViewfinder> {
  String? _lastCode;
  DateTime? _lastAt;

  bool get _cameraSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _handleCapture(BarcodeCapture capture) {
    if (widget.isVerifying) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;
      final now = DateTime.now();
      if (_lastCode == raw &&
          _lastAt != null &&
          now.difference(_lastAt!).inSeconds < 2) {
        continue;
      }
      _lastCode = raw;
      _lastAt = now;
      widget.onCodeDetected(raw);
      return;
    }
  }

  Widget _fallbackView(String message, {bool showRetry = false}) {
    return Container(
      padding: const EdgeInsets.all(18),
      color: AppColors.darkSurfaceContainer,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            height: 2,
            width: double.infinity,
            color: AppColors.darkPrimary.withValues(alpha: 0.75),
          ),
          const SizedBox(height: 12),
          const Icon(Icons.qr_code_2, size: 46, color: AppColors.darkPrimary),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySm(color: AppColors.darkOnSurfaceVariant),
          ),
          if (showRetry && widget.onRetryCamera != null) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: widget.onRetryCamera,
              icon: const Icon(Icons.refresh, size: 16, color: AppColors.darkPrimary),
              label: Text(
                'Retry Camera',
                style: AppTypography.labelMd(color: AppColors.darkPrimary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 256,
      height: 236,
      decoration: BoxDecoration(
        color: AppColors.darkSurfaceContainer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.darkPrimary, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_cameraSupported && widget.controller != null)
              MobileScanner(
                controller: widget.controller,
                onDetect: _handleCapture,
                errorBuilder: (_, error, __) {
                  final details = error.errorDetails?.message;
                  final info = (details != null && details.isNotEmpty)
                      ? '${error.errorCode.name}: $details'
                      : error.errorCode.name;
                  return _fallbackView(
                    '${widget.subtitle}\n($info — use manual QR / Tracking ID below)',
                    showRetry: true,
                  );
                },
                placeholderBuilder: (_, __) => _fallbackView(widget.subtitle),
              )
            else
              _fallbackView(
                '${widget.subtitle}\n(Camera unavailable on simulator — enter Tracking ID manually below)',
              ),
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 196,
                  height: 168,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.darkPrimary.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            if (widget.isVerifying)
              Container(
                color: Colors.black54,
                child: const Center(
                  child:
                      CircularProgressIndicator(color: AppColors.darkPrimary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Renders an illustration that feathers smoothly into the page surface without grey seams.
class FadedEdgeImage extends StatelessWidget {
  const FadedEdgeImage({
    super.key,
    required this.assetPath,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.fadeTopFraction = 0.0,
    this.fadeBottomFraction = 0.0,
    this.errorBuilder,
  });

  final String assetPath;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final double fadeTopFraction;
  final double fadeBottomFraction;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) {
    final stops = <double>[0.0];
    final colors = <Color>[
      fadeTopFraction > 0 ? Colors.transparent : Colors.white,
    ];
    if (fadeTopFraction > 0) {
      stops.add(fadeTopFraction);
      colors.add(Colors.white);
    }
    if (fadeBottomFraction > 0) {
      stops.add(1.0 - fadeBottomFraction);
      colors.add(Colors.white);
      stops.add(1.0);
      colors.add(Colors.transparent);
    } else {
      stops.add(1.0);
      colors.add(Colors.white);
    }

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: stops,
        colors: colors,
      ).createShader(bounds),
      child: Image.asset(
        assetPath,
        fit: fit,
        alignment: alignment,
        errorBuilder: errorBuilder,
      ),
    );
  }
}

/// Compact quick-action shortcut tile used in role dashboards.
class QuickActionTile extends StatelessWidget {
  const QuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final badgeSize = compact ? 34.0 : 36.0;
    return Expanded(
      child: StitchCard(
        radius: 12,
        padding: compact
            ? const EdgeInsets.symmetric(vertical: 10, horizontal: 4)
            : const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: badgeSize,
              height: badgeSize,
              decoration: const BoxDecoration(
                color: AppColors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: AppColors.primary),
            ),
            SizedBox(height: compact ? 5 : 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelSm(color: AppColors.brandNavy),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill filter chip shared across Parcel list and Collector Order History filters.
class PillFilterChip extends StatelessWidget {
  const PillFilterChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 7)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Text(
          label,
          style: (compact ? AppTypography.labelSm : AppTypography.labelMd)(
            color: active ? Colors.white : AppColors.brandNavy,
          ),
        ),
      ),
    );
  }
}
