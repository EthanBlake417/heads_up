// deck_management_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/screens/deck_creator_screen.dart';
import 'package:guess_it/screens/submissions_screen.dart';
import 'package:guess_it/services/submission_service.dart';
import 'package:guess_it/services/firebase_service.dart';
import 'package:guess_it/screens/deck_editor_screen.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/utils/icon_mapping.dart';

class DeckManagementScreen extends StatefulWidget {
  final Function(int) navigateToTab;
  final Function refreshHomeTab;
  final bool showSearchBar;

  const DeckManagementScreen({
    super.key,
    required this.navigateToTab,
    required this.refreshHomeTab,
    this.showSearchBar = true,
  });

  @override
  State<DeckManagementScreen> createState() => _DeckManagementScreenState();
}

class _DeckManagementScreenState extends State<DeckManagementScreen> {
  final FirebaseService _firebaseService = FirebaseService();
  List<CategoryModel> _firebaseDecks = [];
  bool _isLoading = true;
  bool _isProcessing = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _pendingSubmissions = 0;

  Future<void> _loadPendingCount() async {
    final count = await SubmissionService().pendingCount();
    if (mounted) setState(() => _pendingSubmissions = count);
  }

  Future<void> _openSubmissions() async {
    final approvedAny = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const SubmissionsScreen()),
    );
    _loadPendingCount();
    if (approvedAny == true) _loadFirebaseCategories();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadFirebaseCategories();
    _loadPendingCount();
  }

  Future<void> _loadFirebaseCategories() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final categories = await _firebaseService.getCategories();
      if (!mounted) return;
      _searchController.clear();
      setState(() {
        _firebaseDecks = categories;
        _isLoading = false;
        _searchQuery = '';
      });
    } catch (e) {
      debugPrint('DeckManagementScreen._loadFirebaseCategories error: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _firebaseDecks = [];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading decks from Firebase.'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  // Process actions with loading state and error handling
  Future<void> _processAction({
    required String actionName,
    required Future<bool> Function() action,
    required String successMessage,
    required String errorMessage,
  }) async {
    if (_isProcessing) return; // Prevent multiple simultaneous actions

    setState(() {
      _isProcessing = true;
    });

    try {
      final success = await action();
      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMessage),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
        await _loadFirebaseCategories();
        widget.refreshHomeTab();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      debugPrint('DeckManagementScreen._processAction ($actionName) error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  List<CategoryModel> get _filteredDecks => _searchQuery.isEmpty
      ? _firebaseDecks
      : _firebaseDecks
          .where(
              (d) => d.name.toLowerCase().contains(_searchQuery.toLowerCase()))
          .toList();

  Future<void> _confirmPruneWords() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove Inappropriate Words'),
        content: Text(
          'This will scan every deck in the database and permanently delete any words related to profanity or sexual content.\n\nThis cannot be undone. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isProcessing = true);

    try {
      final result = await _firebaseService.pruneInappropriateWords();
      if (!mounted) return;

      final removed = result['removed'] ?? 0;
      final checked = result['checked'] ?? 0;

      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Pruning Complete'),
          content: Text(
            removed == 0
                ? 'Scanned $checked words — nothing flagged.'
                : 'Scanned $checked words and removed $removed inappropriate word${removed == 1 ? '' : 's'}.',
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: Text('OK'),
            ),
          ],
        ),
      );

      if (removed > 0) {
        await _loadFirebaseCategories();
        widget.refreshHomeTab();
      }
    } catch (e) {
      debugPrint('DeckManagementScreen._confirmPruneWords error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to prune words. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Deck Management'),
        backgroundColor: AppColors.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Badge(
              isLabelVisible: _pendingSubmissions > 0,
              label: Text('$_pendingSubmissions'),
              child: const Icon(Icons.inbox),
            ),
            onPressed: _isProcessing ? null : _openSubmissions,
            tooltip: 'Shared decks waiting for review',
          ),
          IconButton(
            icon: Icon(Icons.filter_list_off),
            onPressed: _isProcessing ? null : _confirmPruneWords,
            tooltip: 'Remove inappropriate words',
          ),
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _isProcessing ? null : _loadFirebaseCategories,
            tooltip: 'Refresh deck list from Database',
          ),
        ],
      ),
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.purple.shade200, AppColors.shade100],
              ),
            ),
            child: _isLoading
                ? Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      // Shared decks waiting for approval
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        child: Card(
                          elevation: 3,
                          color: _pendingSubmissions > 0
                              ? Colors.amber.shade100
                              : Colors.white,
                          child: ListTile(
                            key: const ValueKey('review_submissions_tile'),
                            leading: Badge(
                              isLabelVisible: _pendingSubmissions > 0,
                              label: Text('$_pendingSubmissions'),
                              child: Icon(Icons.inbox,
                                  color: AppColors.shade700),
                            ),
                            title: const Text('Shared decks to review',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(_pendingSubmissions == 0
                                ? 'Nothing waiting right now'
                                : '$_pendingSubmissions waiting for approval'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _isProcessing ? null : _openSubmissions,
                          ),
                        ),
                      ),
                      // New Deck button at the top
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.shade700,
                            foregroundColor: Colors.white,
                            minimumSize: Size(double.infinity, 56),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: Icon(Icons.add_circle),
                          label: Text(
                            'Create New Deck',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          onPressed: _isProcessing
                              ? null
                              : () async {
                                  final created = await Navigator.push<bool>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const DeckCreatorScreen(),
                                    ),
                                  );
                                  if (created == true) {
                                    widget.refreshHomeTab();
                                    _loadFirebaseCategories();
                                  }
                                },
                        ),
                      ),
                      if (widget.showSearchBar)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
                      // Firebase label
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 8.0),
                        child: Row(
                          children: [
                            Icon(Icons.cloud, color: AppColors.shade700),
                            SizedBox(width: 8),
                            Text(
                              'Decks',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppColors.shade800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Divider
                      Divider(height: 1, thickness: 1),
                      // Deck list
                      Expanded(
                        child: _firebaseDecks.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.cloud_off,
                                        size: 64, color: Colors.grey),
                                    SizedBox(height: 16),
                                    Text(
                                      'No decks found on Firebase',
                                      style: TextStyle(fontSize: 18),
                                    ),
                                  ],
                                ),
                              )
                            : _filteredDecks.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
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
                                    onRefresh: _loadFirebaseCategories,
                                    child: ListView.builder(
                                      itemCount: _filteredDecks.length,
                                      itemBuilder: (context, index) {
                                        final deck = _filteredDecks[index];
                                        final IconData iconData =
                                            IconMapping.getIconFromKey(
                                                deck.icon);

                                        return Dismissible(
                                          key: Key(deck.id),
                                          direction:
                                              DismissDirection.endToStart,
                                          background: Container(
                                            alignment: Alignment.centerRight,
                                            padding:
                                                EdgeInsets.only(right: 20.0),
                                            color: Colors.red,
                                            child: Icon(
                                              Icons.delete,
                                              color: Colors.white,
                                            ),
                                          ),
                                          confirmDismiss: (direction) async {
                                            return await showDialog(
                                              context: context,
                                              builder: (context) => AlertDialog(
                                                title: Text(
                                                    'Delete Deck from Firebase'),
                                                content: Text(
                                                    'Are you sure you want to delete the deck "${deck.name}" from the Database? This will remove it for all users and cannot be undone.'),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                            context, false),
                                                    child: Text('Cancel'),
                                                  ),
                                                  ElevatedButton(
                                                    style: ElevatedButton
                                                        .styleFrom(
                                                      backgroundColor: Colors
                                                          .blueGrey.shade700,
                                                      foregroundColor:
                                                          Colors.white,
                                                    ),
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                            context, true),
                                                    child: Text('Delete'),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                          onDismissed: (direction) {
                                            _processAction(
                                              actionName:
                                                  'deck deletion from Firebase',
                                              action: () => _firebaseService
                                                  .deleteCategoryFromFirebase(
                                                      deck.id),
                                              successMessage:
                                                  'Deck "${deck.name}" deleted from Firebase successfully',
                                              errorMessage:
                                                  'Failed to delete deck "${deck.name}" from Firebase',
                                            );

                                            // Optimistically remove from the list
                                            setState(() {
                                              _firebaseDecks.removeWhere(
                                                  (d) => d.id == deck.id);
                                            });
                                          },
                                          child: Card(
                                            margin: EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 8),
                                            child: ListTile(
                                              leading: Icon(iconData,
                                                  color: AppColors.shade700,
                                                  size: 32),
                                              title: Text(
                                                deck.name,
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold),
                                              ),
                                              subtitle: Text(
                                                'Last updated: ${_formatDate(deck.lastUpdated)}',
                                                style: TextStyle(fontSize: 12),
                                              ),
                                              trailing: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    icon: Icon(Icons.edit,
                                                        color: Colors
                                                            .blue.shade700),
                                                    onPressed: _isProcessing
                                                        ? null
                                                        : () {
                                                            Navigator.push(
                                                              context,
                                                              MaterialPageRoute(
                                                                builder:
                                                                    (context) =>
                                                                        DeckEditorScreen(
                                                                  deckId:
                                                                      deck.id,
                                                                  deckName:
                                                                      deck.name,
                                                                  isNewDeck:
                                                                      false,
                                                                  onSaveCallback:
                                                                      () {
                                                                    // Refresh both screens when saving
                                                                    _loadFirebaseCategories();
                                                                    widget
                                                                        .refreshHomeTab();
                                                                  },
                                                                ),
                                                              ),
                                                            );
                                                          },
                                                  ),
                                                  IconButton(
                                                    icon: Icon(Icons.delete,
                                                        color: Colors
                                                            .blueGrey.shade400),
                                                    onPressed: _isProcessing
                                                        ? null
                                                        : () {
                                                            showDialog(
                                                              context: context,
                                                              builder:
                                                                  (context) =>
                                                                      AlertDialog(
                                                                title: Text(
                                                                    'Delete Deck from Firebase'),
                                                                content: Text(
                                                                    'Are you sure you want to delete the deck "${deck.name}" from Firebase? This will remove it for all users and cannot be undone.'),
                                                                actions: [
                                                                  TextButton(
                                                                    onPressed:
                                                                        () {
                                                                      Navigator.pop(
                                                                          context);
                                                                    },
                                                                    child: Text(
                                                                        'Cancel'),
                                                                  ),
                                                                  ElevatedButton(
                                                                    style: ElevatedButton
                                                                        .styleFrom(
                                                                      backgroundColor:
                                                                          Colors
                                                                              .red,
                                                                      foregroundColor:
                                                                          Colors
                                                                              .white,
                                                                    ),
                                                                    onPressed:
                                                                        () {
                                                                      Navigator.pop(
                                                                          context);

                                                                      // Optimistically remove from the list
                                                                      setState(
                                                                          () {
                                                                        _firebaseDecks
                                                                            .remove(deck);
                                                                      });

                                                                      _processAction(
                                                                        actionName:
                                                                            'deck deletion from Firebase',
                                                                        action: () =>
                                                                            _firebaseService.deleteCategoryFromFirebase(deck.id),
                                                                        successMessage:
                                                                            'Deck "${deck.name}" deleted from Firebase successfully',
                                                                        errorMessage:
                                                                            'Failed to delete deck "${deck.name}" from Firebase',
                                                                      );
                                                                    },
                                                                    child: Text(
                                                                        'Delete'),
                                                                  ),
                                                                ],
                                                              ),
                                                            );
                                                          },
                                                  ),
                                                ],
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
          // Overlay a loading indicator when processing
          if (_isProcessing)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: Center(
                child: Card(
                  elevation: 8,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text(
                          'Processing...',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatDate(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}
