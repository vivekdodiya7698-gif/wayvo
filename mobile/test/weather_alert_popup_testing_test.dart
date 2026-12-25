import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smart_tour_guide/core/theme/app_theme.dart';
import 'package:smart_tour_guide/core/utils/temperature_utils.dart';
import 'package:smart_tour_guide/features/weather/presentation/weather_alert_test_provider.dart';
import 'package:smart_tour_guide/features/weather/presentation/weather_alert_testing_screen.dart';

void main() {
  test('Exact temperature alert thresholds and messages match specification', () {
    final cases = <double, (TemperatureCategory, String, String)>{
      15: (
        TemperatureCategory.cold,
        'BLUE',
        'Cool Weather – Temperature is below 20°C.',
      ),
      19: (
        TemperatureCategory.cold,
        'BLUE',
        'Cool Weather – Temperature is below 20°C.',
      ),
      20: (
        TemperatureCategory.normal,
        'GREEN',
        'Normal Weather – Temperature is within the normal range.',
      ),
      35: (
        TemperatureCategory.normal,
        'GREEN',
        'Normal Weather – Temperature is within the normal range.',
      ),
      39: (
        TemperatureCategory.normal,
        'GREEN',
        'Normal Weather – Temperature is within the normal range.',
      ),
      40: (
        TemperatureCategory.hot,
        'YELLOW',
        'High Temperature Alert – Stay hydrated and avoid excessive heat exposure.',
      ),
      45: (
        TemperatureCategory.hot,
        'YELLOW',
        'High Temperature Alert – Stay hydrated and avoid excessive heat exposure.',
      ),
      49: (
        TemperatureCategory.hot,
        'YELLOW',
        'High Temperature Alert – Stay hydrated and avoid excessive heat exposure.',
      ),
      50: (
        TemperatureCategory.extremeHeat,
        'ORANGE',
        'Extreme Heat Alert – Avoid prolonged outdoor activities and drink sufficient water.',
      ),
      55: (
        TemperatureCategory.extremeHeat,
        'ORANGE',
        'Extreme Heat Alert – Avoid prolonged outdoor activities and drink sufficient water.',
      ),
    };

    for (final entry in cases.entries) {
      final temp = entry.key;
      final (expectedCat, expectedColor, expectedMsg) = entry.value;
      final info = TemperatureAlertInfo.fromTemperature(temp);
      expect(info.category, expectedCat, reason: 'Category mismatch at $temp°C');
      expect(info.colorLabel, expectedColor, reason: 'Color mismatch at $temp°C');
      expect(info.description, expectedMsg, reason: 'Message mismatch at $temp°C');
    }
  });

  test('Test mode keeps actualTemperature isolated and deduplicates live alerts', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(weatherAlertTestProvider.notifier);
    ctrl.syncActualTemperature(28);
    ctrl.recordTestAlert(
      tempC: 52,
      userId: 'admin@test.com',
      locationName: 'Dwarka',
    );

    final s1 = container.read(weatherAlertTestProvider);
    expect(s1.actualTemperature, 28);
    expect(s1.testTemperature, 52);
    expect(s1.isWeatherTestMode, isTrue);
    expect(s1.testHistory.length, 1);
    expect(s1.testHistory.first.status, 'DEMO / TEST ALERT');
    expect(s1.testHistory.first.colorLabel, 'ORANGE');

    // Deduplication prevents repeated live alert popups for same signature
    expect(ctrl.tryMarkLiveAlertShown('live_Dwarka_hot'), isTrue);
    expect(ctrl.tryMarkLiveAlertShown('live_Dwarka_hot'), isFalse);

    // Exiting test mode preserves actualTemperature and resets isWeatherTestMode
    ctrl.exitTestMode();
    final s2 = container.read(weatherAlertTestProvider);
    expect(s2.isWeatherTestMode, isFalse);
    expect(s2.actualTemperature, 28);
  });

  testWidgets('WeatherAlertTestingScreen triggers correct popups offline for 15/25/42/52 and custom temp', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const WeatherAlertTestingScreen(
            initialLocationName: 'Dwarka Test',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Quick range buttons
    final checks = <(String, String, String)>[
      ('Test Below 20°C', 'BLUE', 'Cool Weather – Temperature is below 20°C.'),
      (
        'Test 20°C–40°C',
        'GREEN',
        'Normal Weather – Temperature is within the normal range.',
      ),
      (
        'Test 40°C–50°C',
        'YELLOW',
        'High Temperature Alert – Stay hydrated and avoid excessive heat exposure.',
      ),
      (
        'Test Above 50°C',
        'ORANGE',
        'Extreme Heat Alert – Avoid prolonged outdoor activities and drink sufficient water.',
      ),
    ];

    for (final (btnText, colorLabel, expectedMsg) in checks) {
      await tester.ensureVisible(find.text(btnText));
      await tester.tap(find.text(btnText));
      await tester.pumpAndSettle();

      expect(find.text('DEMO / TEST ALERT'), findsOneWidget);
      expect(find.text(colorLabel), findsOneWidget);
      expect(find.text(expectedMsg), findsWidgets);
      expect(find.text('Close'), findsOneWidget);
      expect(find.text('View Weather'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    }

    // Custom input -> 50°C boundary => ORANGE
    final input = find.byType(TextField);
    await tester.ensureVisible(input);
    await tester.enterText(input, '50');
    await tester.pumpAndSettle();
    await tester.tap(find.text('TEST WEATHER ALERT'));
    await tester.pumpAndSettle();

    expect(find.text('ORANGE'), findsOneWidget);
    expect(find.text('50°C'), findsWidgets);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(container.read(weatherAlertTestProvider).testHistory.length, 5);
  });

  testWidgets('Emergency siren requires >= 50°C and stops cleanly via Stop Siren button', (tester) async {
    const sirenChannel = MethodChannel('com.smarttourguide/demo_siren');
    final sirenCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      sirenChannel,
      (call) async {
        sirenCalls.add(call.method);
        return true;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        sirenChannel,
        null,
      );
    });

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const WeatherAlertTestingScreen(
            initialLocationName: 'Dwarka Test',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Below 50°C -> siren must NOT activate
    final input = find.byType(TextField);
    await tester.enterText(input, '35');
    await tester.pumpAndSettle();
    await tester.tap(find.text('TEST EMERGENCY SIREN'));
    await tester.pumpAndSettle();
    expect(find.text('DEMO EMERGENCY SIREN'), findsNothing);
    expect(
      find.textContaining('50°C or above is required'),
      findsOneWidget,
    );

    // Clear the SnackBar and verify >= 50°C activates the emergency siren popup
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
        .clearSnackBars();
    await tester.pumpAndSettle();

    // At 54°C (>= 50°C) -> emergency siren popup appears with Stop Siren
    await tester.ensureVisible(input);
    await tester.enterText(input, '54');
    await tester.pumpAndSettle();
    expect(container.read(weatherAlertTestProvider).testTemperature, 54);
    final sirenBtn = find.text('TEST EMERGENCY SIREN');
    await tester.ensureVisible(sirenBtn);
    await tester.tap(sirenBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      container.read(weatherAlertTestProvider).testHistory.length,
      1,
      reason: 'Expected siren test to record history entry',
    );
    expect(find.text('DEMO EMERGENCY SIREN'), findsOneWidget);
    expect(find.textContaining('54°C'), findsWidgets);

    // Dismiss via Stop Siren inside the dialog
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('STOP SIREN'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('DEMO EMERGENCY SIREN'), findsNothing);
    expect(sirenCalls, contains('startSiren'));
    expect(sirenCalls, contains('stopSiren'));
  });
}
