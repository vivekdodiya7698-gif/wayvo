import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'core/config/app_config_provider.dart';
import 'core/constants/brand_constants.dart';
import 'core/router/app_router.dart';
import 'core/services/permission_service.dart';
import 'core/theme/app_theme.dart';

class SmartTourGuideApp extends ConsumerStatefulWidget {
  const SmartTourGuideApp({super.key});

  @override
  ConsumerState<SmartTourGuideApp> createState() => _SmartTourGuideAppState();
}

class _SmartTourGuideAppState extends ConsumerState<SmartTourGuideApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Detect OS permissions granted or revoked in Device Settings upon return.
      ref.read(permissionProvider.notifier).refreshAllStatuses();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final config = ref.watch(appConfigProvider);
    return MaterialApp.router(
      title: BrandConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: config.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      routerConfig: router,
    );
  }
}
