import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';
import 'app_button.dart';
import 'app_card.dart';

/// Represents the four required UI data states across every screen.
enum UiStateMode { ready, loading, empty, error, noInternet }

/// Wraps a screen body so loading, empty, error, and no-internet states
/// render consistently across the entire app.
class StateAwareBody extends StatelessWidget {
  const StateAwareBody({
    super.key,
    required this.mode,
    required this.child,
    required this.onRetry,
    this.emptyTitle = 'Nothing here yet',
    this.emptyMessage = 'Try adjusting your filters or adding a new item.',
    this.emptyIcon = Icons.explore_off_outlined,
    this.errorMessage = 'Something went wrong while loading data.',
    this.loadingLabel = 'Loading travel data...',
  });

  final UiStateMode mode;
  final Widget child;
  final VoidCallback onRetry;
  final String emptyTitle;
  final String emptyMessage;
  final IconData emptyIcon;
  final String errorMessage;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    switch (mode) {
      case UiStateMode.ready:
        return child;
      case UiStateMode.loading:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppColors.primary),
                const SizedBox(height: 16),
                Text(
                  loadingLabel,
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      case UiStateMode.empty:
        return _StateMessageCard(
          icon: emptyIcon,
          iconColor: AppColors.primary,
          iconBg: AppColors.primaryLight,
          title: emptyTitle,
          message: emptyMessage,
          actionLabel: 'Reset / Refresh',
          onAction: onRetry,
        );
      case UiStateMode.error:
        return _StateMessageCard(
          icon: Icons.error_outline_rounded,
          iconColor: AppColors.danger,
          iconBg: AppColors.dangerLight,
          title: 'Unable to load',
          message: errorMessage,
          actionLabel: 'Try again',
          onAction: onRetry,
        );
      case UiStateMode.noInternet:
        return _StateMessageCard(
          icon: Icons.wifi_off_rounded,
          iconColor: AppColors.warning,
          iconBg: AppColors.warningLight,
          title: 'No internet connection',
          message:
              'Check your mobile data or Wi-Fi. Cached tour details and manual check-in remain available.',
          actionLabel: 'Retry connection',
          onAction: onRetry,
        );
    }
  }
}

class _StateMessageCard extends StatelessWidget {
  const _StateMessageCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: AppCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 30, color: iconColor),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AppButton(
                label: actionLabel,
                icon: Icons.refresh_rounded,
                onPressed: onAction,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
