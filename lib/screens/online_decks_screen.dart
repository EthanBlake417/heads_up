// lib/online_decks_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/repositories/category_repository.dart';
import 'package:guess_it/services/firebase_service.dart';
import 'package:guess_it/utils/icon_mapping.dart';
import 'package:guess_it/widgets/share_deck_dialog.dart';

class OnlineDecksScreen extends StatefulWidget {
  final VoidCallback refreshHomeTab;
  final bool showSearchBar;

  const OnlineDecksScreen({
    super.key,
    required this.refreshHomeTab,
    this.showSearchBar = true,
  });

  @override
  State<OnlineDecksScreen> createState() => _OnlineDecksScreenState();
}

class _OnlineDecksScreenState extends State<OnlineDecksScreen> {
  final FirebaseService _firebaseService = FirebaseService();
  final CategoryRepository _categoryRepository = CategoryRepository();

  bool _isLoading = true;
  bool _isDownloading = false;
  bool _isDeleting = false;
  List<CategoryModel> _onlineDecks = [];
  String _currentlyProcessingId = '';
  Set<String> _downloadedDeckIds = {};
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  List<CategoryModel> get _filteredDecks => _searchQuery.isEmpty
      ? _onlineDecks
      : _onlineDecks
          .where(
              (d) => d.name.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadOnlineDecks();
  }

  Future<void> _loadOnlineDecks() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // First get list of already downloaded deck IDs
      final localDecks = await _categoryRepository.getDecks();
      final localDeckIds = localDecks.map((deck) => deck.id).toSet();

      // Get categories from Firebase
      final categories = await _firebaseService.getCategories();

      if (!mounted) return;
      _searchController.clear();
      setState(() {
        _onlineDecks = categories;
        _downloadedDeckIds = localDeckIds;
        _isLoading = false;
        _searchQuery = '';
      });
    } catch (e) {
      debugPrint('OnlineDecksScreen._loadOnlineDecks error: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading online decks.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _downloadDeck(CategoryModel deck) async {
    if (_isDownloading || _isDeleting) return; // Prevent multiple operations

    setState(() {
      _isDownloading = true;
      _currentlyProcessingId = deck.id;
    });

    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Downloading ${deck.name}...')),
        );
      }

      final categoryId = deck.id;
      final success = await _categoryRepository.downloadDeck(categoryId);
      if (!mounted) return;

      if (success) {
        setState(() {
          _downloadedDeckIds.add(categoryId);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${deck.name} downloaded successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        widget.refreshHomeTab();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to download ${deck.name}.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('OnlineDecksScreen._downloadDeck error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error downloading deck.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _currentlyProcessingId = '';
        });
      }
    }
  }

  Future<void> _deleteLocalDeck(CategoryModel deck) async {
    if (_isDownloading || _isDeleting) return; // Prevent multiple operations

    // Confirm deletion
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Deck Locally'),
        content: Text(
            'Are you sure you want to delete "${deck.name}" from your device? You can download it again later.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blueGrey.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete != true) return;

    setState(() {
      _isDeleting = true;
      _currentlyProcessingId = deck.id;
    });

    try {
      // Delete the deck LOCALLY ONLY - even in admin mode
      final categoryId = deck.id;

      await _categoryRepository.deleteLocalOnly(categoryId);
      if (!mounted) return;

      setState(() {
        _downloadedDeckIds.remove(categoryId);
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${deck.name} removed from your device'),
          backgroundColor: AppColors.primary,
        ),
      );
      widget.refreshHomeTab();
    } catch (e) {
      debugPrint('OnlineDecksScreen._deleteLocalDeck error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error deleting deck from device.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _currentlyProcessingId = '';
        });
      }
    }
  }

  String _formatDate(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// Lists the player's own decks; picking one sends it for review.
  Future<void> _showShareSheet() async {
    final mine =
        (await _categoryRepository.getDecks()).where((d) => d.isCustom).toList();
    if (!mounted) return;
    final deck = await showModalBottomSheet<CategoryModel>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: mine.isEmpty
            ? const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 32),
                child: Text(
                  'You haven\'t made any decks yet. Tap "New deck" on the '
                  'Play tab to make one, then share it here.',
                  textAlign: TextAlign.center,
                ),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'Share a deck with everyone. It\'s reviewed before it '
                      'shows up in the store.',
                    ),
                  ),
                  for (final d in mine)
                    ListTile(
                      leading: Icon(IconMapping.getIconFromKey(d.icon),
                          color: Colors.purple.shade700),
                      title: Text(d.name),
                      onTap: () => Navigator.pop(ctx, d),
                    ),
                ],
              ),
      ),
    );
    if (deck == null || !mounted) return;
    final words = await _categoryRepository.getWordsForCategory(deck.name);
    if (!mounted) return;
    await confirmAndShareDeck(
      context,
      deckId: deck.id,
      name: deck.name,
      icon: deck.icon,
      words: words,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Deck Store'),
        backgroundColor: AppColors.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share),
            onPressed: _showShareSheet,
            tooltip: 'Share one of your decks',
          ),
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _isLoading ? null : _loadOnlineDecks,
            tooltip: 'Refresh decks',
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.shade200, AppColors.shade100],
          ),
        ),
        child: _isLoading
            ? Center(child: CircularProgressIndicator())
            : _onlineDecks.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.cloud_off, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text(
                          'No online decks available',
                          style: TextStyle(fontSize: 18),
                        ),
                        SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadOnlineDecks,
                          child: Text('Refresh'),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      if (widget.showSearchBar)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: 'Search decks...',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              filled: true,
                              fillColor: Colors.white,
                            ),
                            onChanged: (value) =>
                                setState(() => _searchQuery = value),
                          ),
                        ),
                      Expanded(
                        child: _filteredDecks.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.search_off,
                                        size: 64, color: Colors.grey),
                                    SizedBox(height: 16),
                                    Text(
                                      'No decks match your search',
                                      style: TextStyle(fontSize: 18),
                                    ),
                                  ],
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _loadOnlineDecks,
                                child: ListView.builder(
                                  itemCount: _filteredDecks.length,
                                  itemBuilder: (context, index) {
                                    final deck = _filteredDecks[index];
                                    final bool isDownloaded =
                                        _downloadedDeckIds.contains(deck.id);
                                    final bool isCurrentlyProcessing =
                                        (_isDownloading || _isDeleting) &&
                                            _currentlyProcessingId == deck.id;
                                    final IconData iconData =
                                        IconMapping.getIconFromKey(deck.icon);

                                    return Card(
                                      margin: EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 8),
                                      elevation: 4,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(8.0),
                                        child: ListTile(
                                          leading: Icon(iconData,
                                              color: AppColors.shade700,
                                              size: 32),
                                          title: Text(
                                            deck.name.isEmpty
                                                ? 'Unnamed Deck'
                                                : deck.name,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 18,
                                            ),
                                          ),
                                          subtitle: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              SizedBox(height: 4),
                                              Text(
                                                'Last updated: ${_formatDate(deck.lastUpdated)}',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                              if (isDownloaded)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          top: 4.0),
                                                  child: Text(
                                                    'Status: Downloaded to your device',
                                                    style: TextStyle(
                                                      color:
                                                          AppColors.shade700,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          trailing: isCurrentlyProcessing
                                              ? SizedBox(
                                                  width: 24,
                                                  height: 24,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2),
                                                )
                                              : isDownloaded
                                                  ? ElevatedButton.icon(
                                                      icon: Icon(
                                                          Icons.delete_outline),
                                                      label: Text('Remove'),
                                                      style: ElevatedButton
                                                          .styleFrom(
                                                        backgroundColor: Colors
                                                            .blueGrey.shade700,
                                                        foregroundColor:
                                                            Colors.white,
                                                      ),
                                                      onPressed: () =>
                                                          _deleteLocalDeck(
                                                              deck),
                                                    )
                                                  : ElevatedButton.icon(
                                                      icon:
                                                          Icon(Icons.download),
                                                      label: Text('Download'),
                                                      style: ElevatedButton
                                                          .styleFrom(
                                                        backgroundColor: Colors
                                                            .blue.shade700,
                                                        foregroundColor:
                                                            Colors.white,
                                                      ),
                                                      onPressed:
                                                          _isDownloading ||
                                                                  _isDeleting
                                                              ? null
                                                              : () =>
                                                                  _downloadDeck(
                                                                      deck),
                                                    ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
