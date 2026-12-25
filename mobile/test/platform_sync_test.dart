import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/config/app_config_provider.dart';
import 'package:smart_tour_guide/core/theme/app_colors.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/core/utils/temperature_utils.dart';
import 'package:smart_tour_guide/features/ai/ai_assistant_sheet.dart';

void main() {
  group('Temperature rules & condition card styling', () {
    test('enforces exact <20 Blue, 20-39 Green, 40-49 Yellow, >=50 Orange colors', () {
      final cold = TemperatureUtils.getTemperatureStatus(15);
      expect(cold.category, TemperatureCategory.cold);
      expect(cold.color, AppColors.tempBlue);

      final normal = TemperatureUtils.getTemperatureStatus(29);
      expect(normal.category, TemperatureCategory.normal);
      expect(normal.color, AppColors.tempGreen);

      final hot = TemperatureUtils.getTemperatureStatus(44);
      expect(hot.category, TemperatureCategory.hot);
      expect(hot.color, const Color(0xFFA16207));

      final extreme = TemperatureUtils.getTemperatureStatus(51);
      expect(extreme.category, TemperatureCategory.extremeHeat);
      expect(extreme.color, const Color(0xFFC2410C));
    });

    test('WeatherCardVisualStyle adapts gradient by condition cleanly', () {
      final storm = WeatherCardVisualStyle.forCondition('Thunderstorm', 28);
      final rain = WeatherCardVisualStyle.forCondition('Heavy Rain', 24);
      expect(storm.accentColor, isNot(rain.accentColor));
    });
  });

  group('AppConfig bootstrap flags & Dark Theme support', () {
    test('toggles dark mode and reads feature flags safely', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(appConfigProvider).isDarkMode, isFalse);
      expect(container.read(appConfigProvider).isEnabled('ai_assistant'), isTrue);

      container.read(appConfigProvider.notifier).toggleDarkMode(true);
      expect(container.read(appConfigProvider).isDarkMode, isTrue);
    });

    testWidgets('AppTheme.dark compiles cleanly into MaterialApp', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: Text('Dark Mode Active')),
        ),
      );
      expect(find.text('Dark Mode Active'), findsOneWidget);
    });

    test('AiPlanResult parses grounded day-wise plan cleanly', () {
      final parsed = AiPlanResult.fromJson({
        'summary': '3-day Ahmedabad to Mumbai plan',
        'aiPowered': false,
        'budgetNote': 'Track expenses in summary',
        'dayWisePlan': [
          {
            'day': 1,
            'title': 'Day 1: Ahmedabad → Statue of Unity',
            'focus': 'Visit Statue of Unity & Sardar Sarovar Dam',
            'breakTip': 'Stop near Vadodara expressway',
          },
        ],
      });
      expect(parsed.dayWisePlan, hasLength(1));
      expect(parsed.dayWisePlan.first.title, contains('Statue of Unity'));
    });
  });
}
