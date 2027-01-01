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
        if (!_isAdminMode && _currentIndex == 1) {
          _currentIndex = 0; // Reset to home if manage decks was selected
        }
      });
    }
  }

  void _navigateToTab(int index) {
    setState(() {
      _currentIndex = index;
    });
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

  @override
  Widget build(BuildContext context) {
    // Define navigation items based on admin mode
    final navItems = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(
        icon: Icon(Icons.category),
        label: 'Play',
      ),
    ];

    // Add "Manage Decks" only in admin mode
    if (_isAdminMode) {
      navItems.add(const BottomNavigationBarItem(
        icon: Icon(Icons.edit),
        label: 'Manage Decks',
      ));
    }

    // Add common items for all users
    navItems.addAll([
      const BottomNavigationBarItem(
        icon: Icon(Icons.cloud_download),
        label: 'Store',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.settings),
        label: 'Settings',
      ),
    ]);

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
          // Deck Management Screen (only accessible in admin mode)
          DeckManagementScreen(
            navigateToTab: _navigateToTab,
            refreshHomeTab: _refreshHomeTab,
            showSearchBar: _showSearchBars,
          ),
          // Unused slot (the deck creator opens as its own screen now).
          const SizedBox.shrink(),
          // Online Decks Screen with refresh callback
          OnlineDecksScreen(
            key: ValueKey(_storeRefreshCount),
            refreshHomeTab: _refreshHomeTab,
            showSearchBar: _showSearchBars,
          ),
          // Settings page
          SettingsScreen(
            usedWords: widget.usedWords,
            resetUsedWords: widget.resetUsedWords,
            onAdminModeChanged: _onAdminModeChanged,
            onSearchBarSettingChanged: _onSearchBarSettingChanged,
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _getAdjustedIndex(),
        onTap: (index) {
          final actualIndex = _getActualIndexFromTap(index);
          setState(() {
            _currentIndex = actualIndex;
          });
        },
        items: navItems,
        selectedItemColor: AppColors.shade700,
        type: BottomNavigationBarType.fixed, // Ensures all labels are visible
      ),
    );
  }

  // Get the adjusted index for the navigation bar
  int _getAdjustedIndex() {
    if (_currentIndex == 0) return 0; // Home tab

    if (_isAdminMode) {
      // In admin mode:
      // 0 = Home
      // 1 = Manage Decks
      // 2 = AI Deck Generator (hidden)
      // 3 = Store
      // 4 = Settings
      if (_currentIndex == 1) return 1; // Manage decks
      if (_currentIndex == 3) return 2; // Store
      if (_currentIndex == 4) return 3; // Settings
      return 0; // Default to home for any other case (including hidden AI tab)
    } else {
      // In non-admin mode:
      // 0 = Home
      // 1 = Manage Decks (not accessible)
      // 2 = AI Deck Generator (hidden)
      // 3 = Store
      // 4 = Settings
      // Store and Settings sit one position earlier without the admin tab.
      if (_currentIndex == 3) return 1;
      if (_currentIndex == 4) return 2;
      return 0; // Default to home
    }
  }

  // Convert tapped index to actual content index
  int _getActualIndexFromTap(int tappedIndex) {
    if (_isAdminMode) {
      // In admin mode:
      switch (tappedIndex) {
        case 0:
          return 0; // Home
        case 1:
          return 1; // Manage Decks
        case 2:
          return 3; // Store (skip AI generator)
        case 3:
          return 4; // Settings
        default:
          return 0;
      }
    } else {
      // In non-admin mode (no Manage Decks tab):
      switch (tappedIndex) {
        case 0:
          return 0; // Home
        case 1:
          return 3; // Store (skip Manage Decks & AI generator)
        case 2:
          return 4; // Settings
        default:
          return 0;
      }
    }
  }
}
