import 'package:dq_staff/design_system/tokens/app_colors.dart';
import 'package:dq_staff/design_system/tokens/app_spacing.dart';
import 'package:dq_staff/design_system/tokens/app_typography.dart';
import 'package:dq_staff/src/service_core/pos/pwa/pwa_shell_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// App-wide shell banners (WP-17), placed by `GetMaterialApp.builder` above
/// every page:
/// * offline: "Offline: billing needs internet" (TRD 19 §4.3; R1 bills only
///   online, offline billing is WP-20);
/// * update ready (only when no bill is open): "Update ready" + Restart.
///
/// Without a registered [PwaShellService] it shows [child] unchanged.
class PwaShellBanner extends StatelessWidget {
  const PwaShellBanner({super.key, required this.child});

  final Widget child;

  static const offlineText = 'Offline: billing needs internet';
  static const updateText = 'Update ready. Restart when the bill is done.';
  static const restartLabel = 'Restart now';

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<PwaShellService>()) return child;
    final pwa = Get.find<PwaShellService>();
    return Obx(() {
      final offline = !pwa.online.value;
      final update = pwa.canApplyUpdate;
      return Column(
        children: [
          if (offline)
            const _Bar(
              key: Key('pwa-offline-banner'),
              color: AppColors.warning,
              foreground: AppColors.textInverse,
              icon: Icons.cloud_off_rounded,
              text: offlineText,
            ),
          if (update)
            _Bar(
              key: const Key('pwa-update-banner'),
              color: AppColors.primary,
              foreground: AppColors.textPrimary,
              icon: Icons.system_update_alt_rounded,
              text: updateText,
              action: TextButton(
                key: const Key('pwa-update-restart'),
                onPressed: pwa.applyUpdate,
                style: TextButton.styleFrom(foregroundColor: AppColors.textPrimary),
                child: const Text(restartLabel),
              ),
            ),
          Expanded(
            // The page below gets no extra top inset from the banner's SafeArea.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: offline || update,
              child: child,
            ),
          ),
        ],
      );
    });
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.color,
    required this.foreground,
    required this.icon,
    required this.text,
    this.action,
  });

  final Color color;
  final Color foreground;
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: SafeArea(
        bottom: false,
        child: Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
            child: Row(
              children: [
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(text, style: AppTypography.label.copyWith(color: foreground)),
                ),
                if (action != null) action!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
