import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/models/word_model.dart';
import 'package:guess_it/repositories/category_repository.dart';
import 'package:guess_it/services/ai_word_generator.dart';
import 'package:guess_it/utils/admin_mode_manager.dart';
import 'package:guess_it/utils/icon_mapping.dart';
import 'package:guess_it/widgets/icon_picker.dart';
import 'package:guess_it/widgets/share_deck_dialog.dart';
import 'package:uuid/uuid.dart';

/// Make a new deck: name it, then get the words from the AI or paste them,
/// review them and save. Players can then share it for review.
class DeckCreatorScreen extends StatefulWidget {
  const DeckCreatorScreen({super.key});

  @override
  State<DeckCreatorScreen> createState() => _DeckCreatorScreenState();
}

class _DeckCreatorScreenState extends State<DeckCreatorScreen> {
  final _nameController = TextEditingController();
  final _detailsController = TextEditingController();
  final _pasteController = TextEditingController();
  final _addWordController = TextEditingController();
  final _ai = AiWordGenerator();

  String _iconKey = 'category';
  bool _iconChosenByPlayer = false;
  int _count = 60;

  /// Null while on the first step; the words to review after that.
  List<String>? _words;
  final Set<String> _selected = {};

  /// Earlier states of the review list, newest last, for Undo.
  final List<({List<String> words, Set<String> selected})> _history = [];

  /// Saves the current list so the next change can be undone.
  void _remember() {
    if (_words == null) return;
    _history.add((words: List.of(_words!), selected: Set.of(_selected)));
    if (_history.length > 50) _history.removeAt(0);
  }

  void _undo() {
    if (_history.isEmpty) return;
    final last = _history.removeLast();
    setState(() {
      _words = last.words;
      _selected
        ..clear()
        ..addAll(last.selected);
    });
  }

  void _deleteWord(String word) {
    setState(() {
      _remember();
      _words!.remove(word);
      _selected.remove(word);
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Deleted "$word"'),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(label: 'Undo', onPressed: _undo),
      ));
  }

  bool _generating = false;
  bool _saving = false;
  String? _aiError;

  String get _name => _nameController.text.trim();

  @override
  void dispose() {
    _nameController.dispose();
    _detailsController.dispose();
    _pasteController.dispose();
    _addWordController.dispose();
    super.dispose();
  }

  bool _checkName() {
    if (_name.isNotEmpty) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Give your deck a name first.')),
    );
    return false;
  }

  Future<void> _generate({bool more = false}) async {
    if (!_checkName()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _generating = true;
      _aiError = null;
    });
    try {
      final result = await _ai.generate(
        topic: _name,
        details: _detailsController.text,
        count: more ? 30 : _count,
        avoid: more ? (_words ?? []) : const [],
      );
      if (!mounted) return;
      setState(() {
        if (!_iconChosenByPlayer && result.iconKey != null) {
          _iconKey = result.iconKey!;
        }
        if (more) _remember();
        _setWords([...?(more ? _words : null), ...result.words],
            newlySelected: result.words);
      });
      if (more) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text('Added ${result.words.length} more words'),
            action: SnackBarAction(label: 'Undo', onPressed: _undo),
          ));
      }
    } on AiGenerationException catch (e) {
      if (!mounted) return;
      setState(() => _aiError = e.message);
      if (more) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  void _usePastedWords() {
    if (!_checkName()) return;
    final words = AiWordGenerator.cleanWords(parseWordList(_pasteController.text));
    if (words.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No words found. Put one word per line, or separate '
            'them with commas.'),
      ));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _setWords(words, newlySelected: words));
  }

  void _setWords(List<String> words, {required List<String> newlySelected}) {
    _words = words;
    _selected.addAll(newlySelected);
  }

  Future<void> _copyPromptForOtherAi() async {
    if (!_checkName()) return;
    final prompt = AiWordGenerator.buildPrompt(
      topic: _name,
      details: _detailsController.text,
      count: _count,
    );
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Prompt copied'),
        content: const Text(
            '1. Open any AI chat app, like ChatGPT or Gemini.\n'
            '2. Paste the prompt and send it.\n'
            '3. Copy the list it gives you.\n'
            '4. Come back and paste it under "Or paste your own words".'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _addWord() {
    final word = _addWordController.text.trim();
    if (word.isEmpty) return;
    setState(() {
      _remember();
      if (!_words!.any((w) => w.toLowerCase() == word.toLowerCase())) {
        _words!.insert(0, word);
      }
      _selected.add(word);
      _addWordController.clear();
    });
  }

  Future<void> _pickIcon() async {
    final key = await showIconPicker(context, _iconKey);
    if (key != null) {
      setState(() {
        _iconKey = key;
        _iconChosenByPlayer = true;
      });
    }
  }

  Future<void> _save() async {
    final words = _words!.where(_selected.contains).toList();
    if (words.isEmpty) return;
    setState(() => _saving = true);

    final id = const Uuid().v4();
    final category = CategoryModel(
      id: id,
      name: _name,
      icon: _iconKey,
      lastUpdated: DateTime.now().millisecondsSinceEpoch,
    );
    final wordModels = [
      for (final w in words)
        WordModel(id: const Uuid().v4(), categoryId: id, word: w),
    ];

    try {
      // On the device (kept by sync); uploaded to the online decks in admin mode.
      await CategoryRepository().saveCustomDeck(category, wordModels);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Couldn\'t save the deck: $e'),
        backgroundColor: Colors.red,
      ));
      return;
    }
    if (!mounted) return;

    final isAdmin = await AdminModeManager().isAdminModeEnabled();
    if (!mounted) return;
    if (!isAdmin) {
      await confirmAndShareDeck(
        context,
        deckId: id,
        name: _name,
        icon: _iconKey,
        words: words,
        intro: '"$_name" is saved and ready to play.',
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('"$_name" was added to the online decks.'),
        backgroundColor: Colors.green,
      ));
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final reviewing = _words != null;
    return PopScope(
      canPop: !reviewing || _saving,
      onPopInvokedWithResult: (didPop, _) {
        // Back from the review step goes to the first step.
        if (!didPop && !_saving) {
          setState(() {
            _words = null;
            _history.clear();
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(reviewing ? 'Review words' : 'New deck'),
          backgroundColor: AppColors.shade700,
          foregroundColor: Colors.white,
          actions: [
            if (reviewing)
              IconButton(
                key: const ValueKey('undo_button'),
                icon: const Icon(Icons.undo),
                tooltip: 'Undo',
                onPressed: _history.isEmpty ? null : _undo,
              ),
          ],
        ),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.shade300, AppColors.shade100],
            ),
          ),
          child: reviewing ? _buildReview() : _buildStart(),
        ),
      ),
    );
  }

  Widget _card({required String title, required List<Widget> children}) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.shade800)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildStart() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _card(title: 'Your deck', children: [
          Row(
            children: [
              InkWell(
                onTap: _pickIcon,
                borderRadius: BorderRadius.circular(32),
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.shade50,
                  child: Icon(IconMapping.getIconFromKey(_iconKey),
                      color: AppColors.shade700, size: 28),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _nameController,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Deck name',
                    hintText: 'e.g. Pixar Movies',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
                onPressed: _pickIcon, child: const Text('Change icon')),
          ),
        ]),
        const SizedBox(height: 12),
        _card(title: 'Make the words with AI', children: [
          TextField(
            controller: _detailsController,
            maxLength: 200,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'Anything to add? (optional)',
              hintText: 'e.g. Easy enough for kids',
              border: OutlineInputBorder(),
            ),
          ),
          Row(
            children: [
              const Text('How many: '),
              for (final n in const [30, 60, 100])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('$n'),
                    selected: _count == n,
                    onSelected: (_) => setState(() => _count = n),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _generating ? null : () => _generate(),
            icon: _generating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.auto_awesome),
            label: Text(_generating ? 'Thinking...' : 'Generate words'),
            style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14)),
          ),
          if (_aiError != null) ...[
            const SizedBox(height: 8),
            Text(_aiError!, style: TextStyle(color: Colors.red.shade700)),
          ],
          TextButton.icon(
            onPressed: _copyPromptForOtherAi,
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Use another AI (copy the prompt)'),
          ),
        ]),
        const SizedBox(height: 12),
        _card(title: 'Or paste your own words', children: [
          TextField(
            controller: _pasteController,
            maxLines: 6,
            minLines: 3,
            decoration: const InputDecoration(
              hintText: 'One per line, or separated by commas',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _usePastedWords,
            child: const Text('Use these words'),
          ),
        ]),
      ],
    );
  }

  Widget _buildReview() {
    final words = _words!;
    final selectedCount = words.where(_selected.contains).length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Card(
            elevation: 3,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: _pickIcon,
                        tooltip: 'Change icon',
                        icon: Icon(IconMapping.getIconFromKey(_iconKey),
                            color: AppColors.shade700),
                      ),
                      Expanded(
                        child: Text(_name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text('$selectedCount/${words.length}',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.shade700)),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _addWordController,
                          decoration: const InputDecoration(
                            labelText: 'Add a word',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _addWord(),
                        ),
                      ),
                      IconButton(
                          onPressed: _addWord, icon: const Icon(Icons.add)),
                    ],
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => setState(() {
                          _remember();
                          _selected.addAll(words);
                        }),
                        child: const Text('Select all'),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _remember();
                          _selected.clear();
                        }),
                        child: const Text('Clear'),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed:
                            _generating ? null : () => _generate(more: true),
                        icon: _generating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('More ideas'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: words.length,
            itemBuilder: (context, i) {
              final word = words[i];
              return Dismissible(
                key: ValueKey('word_$word'),
                onDismissed: (_) => _deleteWord(word),
                background: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.shade400,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                secondaryBackground: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.shade400,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                child: Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: CheckboxListTile(
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(word),
                    value: _selected.contains(word),
                    onChanged: (v) => setState(() {
                      v == true ? _selected.add(word) : _selected.remove(word);
                    }),
                    secondary: IconButton(
                      key: ValueKey('delete_$word'),
                      icon: Icon(Icons.delete_outline,
                          color: Colors.grey.shade600),
                      tooltip: 'Delete',
                      onPressed: () => _deleteWord(word),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green.shade600,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: selectedCount == 0 || _saving ? null : _save,
              child: _saving
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text('Save deck ($selectedCount words)',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Splits pasted text into words: one per line, else by commas,
/// semicolons or tabs.
List<String> parseWordList(String text) {
  text = text.trim();
  if (text.isEmpty) return [];
  final separator = text.contains('\n')
      ? '\n'
      : text.contains(',')
          ? ','
          : text.contains(';')
              ? ';'
              : text.contains('\t')
                  ? '\t'
                  : '\n';
  return text.split(separator).map((w) => w.trim()).where((w) => w.isNotEmpty).toList();
}
