import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/game/team_match.dart';
import 'package:guess_it/widgets/scoreboard_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guess_it/models/deck_entry.dart';
import 'package:guess_it/repositories/category_repository.dart';
import 'package:guess_it/screens/deck_creator_screen.dart';
import 'package:guess_it/services/initialization_service.dart';
import 'package:guess_it/widgets/deck_card.dart';

class HomePage extends StatefulWidget {
  final String title;
  final List<String> usedWords;
  final VoidCallback resetUsedWords;
  final VoidCallback? refreshStoreTab;
  final bool showSearchBar;

  const HomePage({
    super.key,
    required this.title,
    required this.usedWords,
    required this.resetUsedWords,
    this.refreshStoreTab,
    this.showSearchBar = true,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final CategoryRepository _categoryRepository = CategoryRepository();
  List<DeckEntry> _decks = [];
  bool _isLoading = true;
  bool _isDragging = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  List<DeckEntry> get _filteredDecks {
    if (_searchQuery.isEmpty) return _decks;
    final query = _searchQuery.toLowerCase();
    return _decks.where((d) {
      if (d.isAllCategories) return true;
      return d.name.toLowerCase().contains(query);
    }).toList();
  }

  static const _orderPrefsKey = 'home_deck_order';
  static const _densePrefsKey = 'home_grid_four';

  /// Four cards to a row instead of three, so more decks fit on screen.
  bool _dense = false;

  int get _columns => _dense ? 4 : 3;
  double get _aspect => _dense ? 0.95 : 1.05;
  double get _spacing => _dense ? 8 : 10;

  Future<void> _loadDense() async {
    final prefs = await SharedPreferences.getInstance();
    final dense = prefs.getBool(_densePrefsKey) ?? false;
    if (mounted && dense != _dense) setState(() => _dense = dense);
  }

  Future<void> _toggleDense() async {
    setState(() => _dense = !_dense);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_densePrefsKey, _dense);
  }

  Future<void> _createDeck() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const DeckCreatorScreen()),
    );
    if (created == true) {
      widget.refreshStoreTab?.call();
      _loadCategories(background: true);
    }
  }

  Widget _card(DeckEntry deck) => SimpleDeckCard(
        name: deck.name,
        icon: deck.icon,
        usedWords: widget.usedWords,
        isCustomDeck: deck.isCustom,
        compact: _dense,
      );

  @override
  void dispose() {
    _categoryRepository.dataVersion.removeListener(_onDataChanged);
    InitializationService.isSyncing.removeListener(_onSyncStateChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadDense();
    _loadCategories();
    // Background sync can add or remove decks after this screen is shown.
    _categoryRepository.dataVersion.addListener(_onDataChanged);
    InitializationService.isSyncing.addListener(_onSyncStateChanged);
  }

  void _onDataChanged() => _loadCategories(background: true);

  void _onSyncStateChanged() {
    if (mounted) setState(() {});
  }

  Future<List<String>> _loadOrder() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_orderPrefsKey) ?? [];
  }

  Future<void> _saveOrder() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_orderPrefsKey, _decks.map((d) => d.id).toList());
  }

  /// Loads decks from the device. A [background] reload (after a sync)
  /// skips the spinner and keeps whatever the player has typed in search.
  Future<void> _loadCategories({bool background = false}) async {
    if (mounted && !background) setState(() => _isLoading = true);

    try {
      final categories = await _categoryRepository.getDecks();
      final savedOrder = await _loadOrder();

      final decks = <DeckEntry>[
        DeckEntry.allCategories,
        ...categories.map(DeckEntry.fromCategory),
      ];

      if (savedOrder.isNotEmpty) {
        final orderMap = <String, int>{
          for (var i = 0; i < savedOrder.length; i++) savedOrder[i]: i
        };
        decks.sort((a, b) {
          final aIdx = orderMap[a.id] ?? savedOrder.length;
          final bIdx = orderMap[b.id] ?? savedOrder.length;
          return aIdx.compareTo(bIdx);
        });
      }

      if (!mounted) return;
      if (!background) _searchController.clear();
      setState(() {
        _decks = decks;
        _isLoading = false;
        if (!background) _searchQuery = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (_decks.isEmpty) _decks = [DeckEntry.allCategories];
      });
    }
  }

  void _onItemDrop(int fromIndex, int toIndex) {
    setState(() {
      final item = _decks.removeAt(fromIndex);
      _decks.insert(toIndex, item);
    });
    _saveOrder();
  }

  void _showDeleteDialog(BuildContext context, DeckEntry deck) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category'),
        content: Text(deck.isCustom
            ? 'Delete "${deck.name}"?\n\nThis deck was made on this device, so it can\'t be downloaded again.'
            : 'Remove "${deck.name}" from your device?\n\nIt can be re-downloaded from the deck store.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final deleted =
                  await _categoryRepository.deleteLocalOnly(deck.id);
              if (deleted && mounted) {
                widget.refreshStoreTab?.call();
                _loadCategories();
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    // When searching, show a plain non-draggable grid of filtered results
    if (_searchQuery.isNotEmpty) {
      final decks = _filteredDecks;
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _columns,
          childAspectRatio: _aspect,
          crossAxisSpacing: _spacing,
          mainAxisSpacing: _spacing,
        ),
        itemCount: decks.length,
        itemBuilder: (context, index) => _card(decks[index]),
      );
    }

    // Normal view: draggable Wrap using full _decks list
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - 32 - _spacing * (_columns - 1)) / _columns;
        final itemHeight = itemWidth / _aspect;

        return RefreshIndicator(
          onRefresh: _loadCategories,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            // Bottom padding keeps the last row clear of the New deck button.
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            child: Wrap(
              spacing: _spacing,
              runSpacing: _spacing,
              children: List.generate(_decks.length, (index) {
                final deck = _decks[index];
                return SizedBox(
                  width: itemWidth,
                  height: itemHeight,
                  child: DragTarget<int>(
                    onWillAcceptWithDetails: (details) => details.data != index,
                    onAcceptWithDetails: (details) =>
                        _onItemDrop(details.data, index),
                    builder: (ctx, candidateData, _) {
                      final isHovered = candidateData.isNotEmpty;
                      return LongPressDraggable<int>(
                        data: index,
                        onDragStarted: () => setState(() => _isDragging = true),
                        onDragEnd: (_) => setState(() => _isDragging = false),
                        feedback: Material(
                          borderRadius: BorderRadius.circular(12),
                          elevation: 8,
                          child: SizedBox(
                            width: itemWidth,
                            height: itemHeight,
                            child: _card(deck),
                          ),
                        ),
                        childWhenDragging: SizedBox(
                          width: itemWidth,
                          height: itemHeight,
                          child: Opacity(
                            opacity: 0.3,
                            child: _card(deck),
                          ),
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: isHovered
                                ? Border.all(
                                    color: AppColors.shade400, width: 2)
                                : null,
                          ),
                          child: _card(deck),
                        ),
                      );
                    },
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTrashZone(BuildContext context) {
    return ClipRect(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        height: _isDragging ? 96 : 0,
        child: DragTarget<int>(
          onWillAcceptWithDetails: (details) =>
              !_decks[details.data].isAllCategories,
          onAcceptWithDetails: (details) =>
              _showDeleteDialog(context, _decks[details.data]),
          builder: (ctx, candidateData, _) {
            final isHovered = candidateData.isNotEmpty;
            return Container(
              height: 80,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              decoration: BoxDecoration(
                color: isHovered
                    ? Colors.red.shade100.withValues(alpha: 0.9)
                    : Colors.white.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isHovered
                      ? Colors.red.shade400
                      : Colors.white.withValues(alpha: 0.6),
                  width: 2,
                ),
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isHovered ? Icons.delete : Icons.delete_outline,
                      color: isHovered
                          ? Colors.red.shade700
                          : Colors.white.withValues(alpha: 0.85),
                      size: 28,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Drop here to remove',
                      style: TextStyle(
                        color: isHovered
                            ? Colors.red.shade700
                            : Colors.white.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: AppColors.shade700,
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          ListenableBuilder(
            listenable: TeamMatch.instance,
            builder: (context, _) => TeamMatch.instance.enabled
                ? IconButton(
                    icon: const Icon(Icons.leaderboard),
                    tooltip: 'Scoreboard',
                    onPressed: () => showScoreboard(context),
                  )
                : const SizedBox.shrink(),
          ),
          IconButton(
            icon: Icon(_dense ? Icons.grid_view : Icons.apps),
            tooltip: _dense ? 'Three in a row' : 'Four in a row',
            onPressed: _toggleDense,
          ),
        ],
      ),
      floatingActionButton: _isDragging || _isLoading
          ? null
          : FloatingActionButton.extended(
              onPressed: _createDeck,
              icon: const Icon(Icons.add),
              label: const Text('New deck'),
              backgroundColor: AppColors.shade700,
              foregroundColor: Colors.white,
            ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.shade300, AppColors.shade100],
          ),
        ),
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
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
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.9),
                        ),
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                      ),
                    ),
                  if (_decks.length <= 1 &&
                      InitializationService.isSyncing.value)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 12),
                          Text('Downloading decks...'),
                        ],
                      ),
                    ),
                  Expanded(
                    child:
                        (_searchQuery.isNotEmpty && _filteredDecks.length == 1)
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.search_off,
                                        size: 64, color: Colors.grey.shade400),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No decks match your search',
                                      style: TextStyle(
                                          fontSize: 18,
                                          color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              )
                            : _buildGrid(),
                  ),
                  _buildTrashZone(context),
                ],
              ),
      ),
    );
  }
}
