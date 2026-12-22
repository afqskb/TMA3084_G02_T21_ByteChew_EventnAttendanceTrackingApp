import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:event_tracking_app/services/theme_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ThemeService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    service = ThemeService();
  });

  tearDown(() {
    service.dispose();
  });

  group('Theme Service Tests', () {
    test('Default theme is system mode', () {
      expect(service.themeMode, ThemeMode.system);
    });

    test('Switch to light mode', () async {
      await service.setThemeMode(ThemeMode.light);

      expect(service.themeMode, ThemeMode.light);
    });

    test('Switch to dark mode', () async {
      await service.setThemeMode(ThemeMode.dark);

      expect(service.themeMode, ThemeMode.dark);
    });

    test('Switch back to system mode', () async {
      await service.setThemeMode(ThemeMode.dark);
      await service.setThemeMode(ThemeMode.system);

      expect(service.themeMode, ThemeMode.system);
    });

    test('Saved theme preference is loaded correctly', () async {
      SharedPreferences.setMockInitialValues({'themeMode': 'dark'});

      await service.loadTheme();

      expect(service.themeMode, ThemeMode.dark);
    });

    test('Theme preference is saved correctly', () async {
      await service.setThemeMode(ThemeMode.light);

      final prefs = await SharedPreferences.getInstance();

      expect(prefs.getString('themeMode'), 'light');
    });
  });
}
