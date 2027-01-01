import 'package:material_ui/material_ui.dart';
import 'package:guess_it/theme/app_theme.dart';
import 'package:guess_it/services/submission_service.dart';
import 'package:guess_it/utils/icon_mapping.dart';
import 'package:guess_it/utils/word_filter.dart';
import 'package:guess_it/widgets/icon_picker.dart';

/// Admin only: decks players shared, waiting to be approved or rejected.
/// Pops with true if any deck was approved.
class SubmissionsScreen extends StatefulWidget {
  const SubmissionsScreen({super.key});

  @override
  State<SubmissionsScreen> createState() => _SubmissionsScreenState();
}

class _SubmissionsScreenState extends State<SubmissionsScreen> {
  final _service = SubmissionService();
  List<DeckSubmission>? _submissions;
  String? _error;
  bool _approvedAny = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await _service.pending();
      if (mounted) setState(() => _submissions = list);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Couldn\'t load shared decks. Are you '
            'signed in as the admin?');
      }
    }
  }

  Future<void> _open(DeckSubmission s) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _ReviewScreen(submission: s)),
    );
    if (result == true) _approvedAny = true;
    if (result != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _submissions;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _approvedAny);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Shared decks'),
          backgroundColor: AppColors.shade700,
          foregroundColor: Colors.white,
        ),
        body: _error != null
            ? Center(
                child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ))
            : list == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: list.isEmpty
                        ? ListView(children: const [
                            SizedBox(height: 120),
                            Center(child: Text('Nothing waiting for review.')),
                          ])
                        : ListView.separated(
                            itemCount: list.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, i) {
                              final s = list[i];
                              final flagged = s.words
                                  .where(WordFilter.isInappropriate)
                                  .length;
                              return ListTile(
                                leading: Icon(IconMapping.getIconFromKey(s.icon),
                                    color: AppColors.shade700),
                                title: Text(s.name),
                                subtitle: Text([
                                  '${s.words.length} words',
                                  if (s.submittedAt != null)
                                    _date(s.submittedAt!),
                                  if (flagged > 0) '$flagged flagged',
                                ].join(' · ')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _open(s),
                              );
                            },
                          ),
                  ),
      ),
    );
  }

  static String _date(DateTime d) => '${d.month}/${d.day}/${d.year}';
}

/// One shared deck: fix the name, icon and words, then approve or reject.
/// Pops with true when approved, false when rejected.
class _ReviewScreen extends StatefulWidget {
  final DeckSubmission submission;
  const _ReviewScreen({required this.submission});

  @override
  State<_ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<_ReviewScreen> {
  final _service = SubmissionService();
  late final TextEditingController _name =
      TextEditingController(text: widget.submission.name);
  late String _icon = IconMapping.isKnownKey(widget.submission.icon)
      ? widget.submission.icon
      : 'category';
  late final Set<String> _keep = {
    for (final w in widget.submission.words)
      if (!WordFilter.isInappropriate(w)) w,
  };
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    final name = _name.text.trim();
    final words =
        widget.submission.words.where(_keep.contains).toList();
    if (name.isEmpty || words.isEmpty) return;
    setState(() => _busy = true);
    final ok = await _service.approve(widget.submission,
        name: name, icon: _icon, words: words);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('"$name" is now in the online decks.'),
        backgroundColor: Colors.green,
      ));
      Navigator.pop(context, true);
    } else {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Couldn\'t publish the deck. Check your connection.'),
        backgroundColor: Colors.red,
      ));
    }
  }

  Future<void> _reject() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject this deck?'),
        content: const Text('It will be deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    setState(() => _busy = true);
    try {
      await _service.reject(widget.submission.id);
      if (mounted) Navigator.pop(context, false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn\'t delete it. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.submission.words;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Review deck'),
        backgroundColor: AppColors.shade700,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Change icon',
                  icon: Icon(IconMapping.getIconFromKey(_icon),
                      color: AppColors.shade700, size: 30),
                  onPressed: () async {
                    final key = await showIconPicker(context, _icon);
                    if (key != null) setState(() => _icon = key);
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: _name,
                    maxLength: SubmissionService.maxNameLength,
                    decoration: const InputDecoration(
                        labelText: 'Deck name', border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '${_keep.length} of ${words.length} words kept. Flagged words '
              'are shown in red and start unticked.',
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: words.length,
              itemBuilder: (context, i) {
                final w = words[i];
                final flagged = WordFilter.isInappropriate(w);
                return CheckboxListTile(
                  dense: true,
                  value: _keep.contains(w),
                  title: Text(w,
                      style: TextStyle(
                          color: flagged ? Colors.red.shade700 : null)),
                  onChanged: (v) => setState(
                      () => v == true ? _keep.add(w) : _keep.remove(w)),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : _reject,
                      style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          minimumSize: const Size.fromHeight(48)),
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy || _keep.isEmpty ? null : _approve,
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.green.shade600,
                          minimumSize: const Size.fromHeight(48)),
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Approve'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
