import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guess_it/screens/home_page.dart';
import 'package:guess_it/screens/settings_screen.dart';
import 'package:guess_it/screens/deck_management_screen.dart';
import 'package:guess_it/screens/online_decks_screen.dart';
import 'package:guess_it/services/update_checker.dart';
import 'package:guess_it/utils/admin_mode_manager.dart';

class MainTabScreen extends StatefulWidget {
  final List<String> usedWords;
  final VoidCallback resetUsedWords;

  const MainTabScreen(
      {super.key, required this.usedWords, required this.resetUsedWords});

  @override
  State<MainTabScreen> createState() => _MainTabScreenState();
}

class _MainTabScreenState extends State<MainTabScreen> {
  int _currentIndex = 0;
  int _homeRefreshCount = 0;
  int _storeRefreshCount = 0;
  bool _isAdminMode = false;
  bool _storeOpened = false;
  bool _showSearchBars = true;
  final AdminModeManager _adminManager = AdminModeManager();

  @override
  void initState() {
    super.initState();
    _checkAdminMode();
    _loadSearchBarSetting();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateChecker.check(context);
    });
  }

  Future<void> _loadSearchBarSetting() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _showSearchBars = prefs.getBool('showSearchBars') ?? true;
      });
    }
  }

  void _onSearchBarSettingChanged(bool value) {
    setState(() {
      _showSearchBars = value;
    });
  }

  Future<void> _checkAdminMode() async {
    final isAdmin = await _adminManager.isAdminModeEnabled();
    if (mounted) {
      setState(() {
        _isAdminMode = isAdmin;
        // Ensure current index is valid with the new navigation state
        if (!_isAdminMode && _currentIndex == _manage) {
          _currentIndex = _home; // Manage Decks is gone
        }
      });
    }
  }

  void _refreshHomeTab() {
    setState(() {
      _homeRefreshCount++;
    });
  }

  void _refreshStoreTab() {
    setState(() {
      _storeRefreshCount++;
    });
  }

  // Listener for admin mode changes
  void _onAdminModeChanged() {
    _checkAdminMode();
  }

  /// Pages, in IndexedStack order.
  static const _home = 0, _manage = 1, _store = 2, _settings = 3;

  /// The pages the bottom bar shows: Manage Decks only in admin mode.
  List<int> get _tabs => _isAdminMode
      ? const [_home, _manage, _store, _settings]
      : const [_home, _store, _settings];

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          HomePage(
            key: ValueKey(_homeRefreshCount),
            title: 'Guess It',
            usedWords: widget.usedWords,
            resetUsedWords: widget.resetUsedWords,
            refreshStoreTab: _refreshStoreTab,
            showSearchBar: _showSearchBars,
          ),
          // Only reachable in admin mode; built lazily so players never
          // load the admin deck list.
          _isAdminMode
              ? DeckManagementScreen(
                  refreshHomeTab: _refreshHomeTab,
                  showSearchBar: _showSearchBars,
                )
              : const SizedBox.shrink(),
          // Built the first time the Store is opened, not at launch.
          _storeOpened
              ? OnlineDecksScreen(
                  key: ValueKey(_storeRefreshCount),
                  refreshHomeTab: _refreshHomeTab,
                  showSearchBar: _showSearchBars,
                )
              : const SizedBox.shrink(),
          SettingsScreen(
            usedWords: widget.usedWords,
            resetUsedWords: widget.resetUsedWords,
            onAdminModeChanged: _onAdminModeChanged,
            onSearchBarSettingChanged: _onSearchBarSettingChanged,
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex:
            tabs.contains(_currentIndex) ? tabs.indexOf(_currentIndex) : 0,
        onTap: (i) => setState(() {
          _currentIndex = tabs[i];
          if (_currentIndex == _store) _storeOpened = true;
        }),
        items: [
          for (final page in tabs)
            switch (page) {
              _home => const BottomNavigationBarItem(
                  icon: Icon(Icons.category), label: 'Play'),
              _manage => const BottomNavigationBarItem(
                  icon: Icon(Icons.edit), label: 'Manage Decks'),
              _store => const BottomNavigationBarItem(
                  icon: Icon(Icons.cloud_download), label: 'Store'),
              _ => const BottomNavigationBarItem(
                  icon: Icon(Icons.settings), label: 'Settings'),
            },
        ],
        selectedItemColor: AppColors.shade700,
        type: BottomNavigationBarType.fixed, // Ensures all labels are visible
      ),
    );
  }
}
