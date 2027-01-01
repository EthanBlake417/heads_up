import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A color theme players can pick in Settings.
class AppThemeOption {
  final String key;
  final String name;
  final MaterialColor swatch;

  const AppThemeOption(this.key, this.name, this.swatch);
}

/// The app's main color. Screens read their shades from here instead of
/// naming a color, so switching theme recolors the whole app.
class AppColors {
  AppColors._();

  static const options = [
    AppThemeOption('sky', 'Sky', Colors.blue),
    AppThemeOption('ocean', 'Ocean', Colors.teal),
    AppThemeOption('forest', 'Forest', Colors.green),
    AppThemeOption('sunset', 'Sunset', Colors.deepOrange),
    AppThemeOption('cherry', 'Cherry', Colors.red),
    AppThemeOption('bubblegum', 'Bubblegum', Colors.pink),
    AppThemeOption('grape', 'Grape', Colors.deepPurple),
    AppThemeOption('midnight', 'Midnight', Colors.indigo),
  ];

  static const _prefsKey = 'app_theme';

  /// The chosen theme. MyApp listens to this and rebuilds when it changes.
  static final ValueNotifier<AppThemeOption> current =
      ValueNotifier(options.first);

  static MaterialColor get _s => current.value.swatch;

  static Color get primary => _s;
  static Color get shade50 => _s.shade50;
  static Color get shade100 => _s.shade100;
  static Color get shade200 => _s.shade200;
  static Color get shade300 => _s.shade300;
  static Color get shade400 => _s.shade400;
  static Color get shade600 => _s.shade600;
  static Color get shade700 => _s.shade700;
  static Color get shade800 => _s.shade800;

  static AppThemeOption byKey(String? key) =>
      options.firstWhere((o) => o.key == key, orElse: () => options.first);

  /// Loads the saved theme. Call before runApp.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = byKey(prefs.getString(_prefsKey));
  }

  /// Switches theme, saves it, and redraws every screen that's open.
  static Future<void> choose(AppThemeOption option, BuildContext context) async {
    if (option.key == current.value.key) return;
    current.value = option;
    _rebuildAll(context);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, option.key);
  }

  /// Screens read [AppColors] directly rather than through Theme.of, so they
  /// don't rebuild by themselves when the theme changes. Mark them all dirty.
  static void _rebuildAll(BuildContext context) {
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    final root = context.findRootAncestorStateOfType<State<StatefulWidget>>();
    ((root?.context ?? context) as Element).visitChildren(mark);
  }
}
