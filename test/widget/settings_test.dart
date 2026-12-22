import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:event_tracking_app/screens/settings/settings.dart';
import 'package:event_tracking_app/services/theme_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildSettingsScreen(ThemeService service) {
    return ChangeNotifierProvider(
      create: (_) => service,
      child: const MaterialApp(home: UserSettings()),
    );
  }

  group('Settings Screen Tests', () {
    testWidgets('Settings screen displays appearance options', (tester) async {
      final service = ThemeService();

      await tester.pumpWidget(buildSettingsScreen(service));

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);
    });

    testWidgets('User can select dark mode', (tester) async {
      final service = ThemeService();

      await tester.pumpWidget(buildSettingsScreen(service));

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      expect(service.themeMode, ThemeMode.dark);
    });

    testWidgets('User can select light mode', (tester) async {
      final service = ThemeService();

      await tester.pumpWidget(buildSettingsScreen(service));

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      expect(service.themeMode, ThemeMode.light);
    });

    testWidgets('User can return to system mode', (tester) async {
      final service = ThemeService();

      await tester.pumpWidget(buildSettingsScreen(service));

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();

      expect(service.themeMode, ThemeMode.system);
    });
  });
}
