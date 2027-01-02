// lib/settings_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/game/team_match.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guess_it/screens/admin_auth_screen.dart';
import 'package:guess_it/screens/submissions_screen.dart';
import 'package:guess_it/utils/admin_mode_manager.dart';

class SettingsScreen extends StatefulWidget {
  final List<String> usedWords;
  final VoidCallback resetUsedWords;
  final VoidCallback onAdminModeChanged;
  final ValueChanged<bool> onSearchBarSettingChanged;

  const SettingsScreen({
    super.key,
    required this.usedWords,
    required this.resetUsedWords,
    required this.onAdminModeChanged,
    required this.onSearchBarSettingChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();
  bool _soundEnabled = true;
  int _gameDuration = 60;
  bool _removeWordsEnabled = false;
  bool _showSearchBars = true;
  bool _isAdminMode = false;
  final AdminModeManager _adminManager = AdminModeManager();

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkAdminMode();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _soundEnabled = prefs.getBool('soundEnabled') ?? true;
        _gameDuration = prefs.getInt('gameDuration') ?? 60;
        _removeWordsEnabled = prefs.getBool('removeWordsEnabled') ?? false;
        _showSearchBars = prefs.getBool('showSearchBars') ?? true;
      });
    } catch (e) {
      debugPrint('SettingsScreen._loadSettings error: $e');
    }
  }

  Future<void> _checkAdminMode() async {
    try {
      final isAdmin = await _adminManager.isAdminModeEnabled();
      if (!mounted) return;
      setState(() {
        _isAdminMode = isAdmin;
      });
    } catch (e) {
      debugPrint('SettingsScreen._checkAdminMode error: $e');
    }
  }

  Future<void> _saveSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('soundEnabled', _soundEnabled);
      await prefs.setInt('gameDuration', _gameDuration);
      await prefs.setBool('removeWordsEnabled', _removeWordsEnabled);
      await prefs.setBool('showSearchBars', _showSearchBars);
    } catch (e) {
      debugPrint('SettingsScreen._saveSettings error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save settings. Please try again.')),
      );
    }
  }

  void _toggleAdminMode() async {
    if (_isAdminMode) {
      // If already in admin mode, exit it
      await _adminManager.disableAdminMode();
      if (!mounted) return;
      setState(() {
        _isAdminMode = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Signed out of admin mode'),
          backgroundColor: AppColors.primary,
        ),
      );

      // Notify parent about the change
      widget.onAdminModeChanged();
    } else {
      // If not in admin mode, show auth screen
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AdminAuthScreen(
            onAuthSuccess: () {
              Navigator.pop(context);
              setState(() {
                _isAdminMode = true;
              });

              // Notify parent about the change
              widget.onAdminModeChanged();

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                      'Admin mode enabled. You now have access to deck management.'),
                  backgroundColor: Colors.green,
                  duration: Duration(seconds: 5),
                ),
              );
            },
          ),
        ),
      );
    }
  }

  Widget _buildTeamsCard() {
    final match = TeamMatch.instance;
    return ListenableBuilder(
      listenable: match,
      builder: (context, _) => Card(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        elevation: 4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const ValueKey('team_mode_switch'),
              title: Text(
                'Team Mode',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.shade800,
                ),
              ),
              subtitle: const Text('Teams take turns and the app keeps score'),
              value: match.enabled,
              onChanged: match.setEnabled,
            ),
            if (match.enabled) ...[
              for (var i = 0; i < match.names.length; i++)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          // Rebuild the field when teams are added or removed.
                          key: ValueKey('team_${i}_${match.names.length}'),
                          initialValue: match.names[i],
                          maxLength: TeamMatch.maxNameLength,
                          decoration: InputDecoration(
                            labelText: 'Team ${i + 1}',
                            counterText: '',
                            isDense: true,
                            suffixText: '${match.scores[i]} pts',
                          ),
                          onChanged: (v) => match.rename(i, v),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        tooltip: 'Remove team',
                        onPressed: match.names.length > TeamMatch.minTeams
                            ? () => match.removeTeam(i)
                            : null,
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Add team'),
                      onPressed: match.names.length < TeamMatch.maxTeams
                          ? match.addTeam
                          : null,
                    ),
                    const Spacer(),
                    TextButton.icon(
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Reset scores'),
                      onPressed: () async {
                        await match.resetScores();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Scores reset')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildThemeCard() {
    final selected = AppColors.current.value.key;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Theme',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.shade800,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final option in AppColors.options)
                  InkWell(
                    key: ValueKey('theme_${option.key}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => AppColors.choose(option, context),
                    child: SizedBox(
                      width: 64,
                      child: Column(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  option.swatch.shade300,
                                  option.swatch.shade700,
                                ],
                              ),
                              border: option.key == selected
                                  ? Border.all(color: Colors.black87, width: 3)
                                  : null,
                            ),
                            child: option.key == selected
                                ? const Icon(Icons.check, color: Colors.white)
                                : null,
                          ),
                          const SizedBox(height: 4),
                          Text(option.name,
                              style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: AppColors.shade700,
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.shade200, AppColors.shade100],
          ),
        ),
        child: ListView(
          children: [
            Card(
              margin: EdgeInsets.all(16),
              elevation: 4,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      'Game Settings',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.shade800,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Sound'),
                    subtitle: const Text('Enable game sounds and effects'),
                    value: _soundEnabled,
                    onChanged: (bool value) {
                      setState(() {
                        _soundEnabled = value;
                        _saveSettings();
                      });
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Search Bars'),
                    subtitle: const Text('Show search bars in deck lists'),
                    value: _showSearchBars,
                    onChanged: (bool value) {
                      setState(() {
                        _showSearchBars = value;
                        _saveSettings();
                      });
                      widget.onSearchBarSettingChanged(value);
                    },
                  ),
                  ListTile(
                    title: const Text('Game Duration'),
                    subtitle: Text('$_gameDuration seconds'),
                    trailing: DropdownButton<int>(
                      value: _gameDuration,
                      items: [30, 45, 60, 75, 90, 105, 120].map((int value) {
                        return DropdownMenuItem<int>(
                          value: value,
                          child: Text('$value sec'),
                        );
                      }).toList(),
                      onChanged: (int? newValue) {
                        if (newValue != null) {
                          setState(() {
                            _gameDuration = newValue;
                            _saveSettings();
                          });
                        }
                      },
                    ),
                  ),
                  ListTile(
                    title: const Text('Reset Used Words'),
                    subtitle: const Text(
                        'Clear the list of words used in previous games'),
                    trailing: ElevatedButton(
                      onPressed: () {
                        widget.resetUsedWords();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Used words list has been reset')),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.shade700,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Reset'),
                    ),
                  ),
                ],
              ),
            ),
            _buildTeamsCard(),
            _buildThemeCard(),
            Card(
              margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              elevation: 4,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      'Admin Settings',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.shade800,
                      ),
                    ),
                  ),
                  ListTile(
                    title: Text(
                      'Admin Mode',
                      style: TextStyle(
                        fontWeight:
                            _isAdminMode ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    subtitle: Text(_isAdminMode
                        ? 'Enabled - You can manage decks and sync with Firebase'
                        : 'Disabled - Login required'),
                    leading: Icon(
                      Icons.admin_panel_settings,
                      color: _isAdminMode ? Colors.green : Colors.grey,
                    ),
                    trailing: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isAdminMode
                            ? Colors.orange.shade700
                            : AppColors.shade700,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _toggleAdminMode,
                      child: Text(_isAdminMode ? 'Disable' : 'Enable'),
                    ),
                  ),
                  if (_isAdminMode) ...[
                    ListTile(
                      leading: Icon(Icons.inbox, color: AppColors.shade700),
                      title: const Text('Review shared decks'),
                      subtitle: const Text(
                          'Approve or reject decks players have shared'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SubmissionsScreen()),
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Enable Word Removal'),
                      subtitle: const Text(
                          'Allow removing played words after each game'),
                      value: _removeWordsEnabled,
                      onChanged: (bool value) {
                        setState(() {
                          _removeWordsEnabled = value;
                          _saveSettings();
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FutureBuilder<PackageInfo>(
                    future: _packageInfo,
                    builder: (context, snap) => Text(
                      snap.hasData
                          ? 'Guess It v${snap.data!.version}'
                          : 'Guess It',
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
