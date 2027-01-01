import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/game/team_match.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:guess_it/screens/main_tab_screen.dart';
import 'package:guess_it/services/initialization_service.dart';
import 'package:guess_it/utils/used_words_store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Local setup only; no network calls before the first frame.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase.initializeApp failed: $e');
  }

  // Words already played, saved between app launches
  final usedWords = await UsedWordsStore.load();
  await AppColors.load();
  await TeamMatch.instance.load();

  runApp(MyApp(initialUsedWords: usedWords));

  // Download/refresh decks in the background. The home screen shows what's
  // already on the device and reloads when this changes anything.
  InitializationService().initialize();
}

class MyApp extends StatefulWidget {
  final List<String> initialUsedWords;

  const MyApp({super.key, this.initialUsedWords = const []});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final List<String> usedWords = List.of(widget.initialUsedWords);

  void resetUsedWords() {
    setState(() {
      usedWords.clear();
    });
    UsedWordsStore.clear();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeOption>(
      valueListenable: AppColors.current,
      builder: (context, option, _) => MaterialApp(
        title: 'Guess It',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: option.swatch),
          useMaterial3: true,
        ),
        home:
            MainTabScreen(usedWords: usedWords, resetUsedWords: resetUsedWords),
      ),
    );
  }
}
