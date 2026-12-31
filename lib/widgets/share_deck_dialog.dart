import 'package:material_ui/material_ui.dart';
import 'package:guess_it/services/submission_service.dart';

/// Asks whether to send a deck in for review, then sends it.
/// Returns true if it was sent.
Future<bool> confirmAndShareDeck(
  BuildContext context, {
  required String deckId,
  required String name,
  required String icon,
  required List<String> words,
  String? intro,
}) async {
  if (words.length < SubmissionService.minWords) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('A deck needs at least ${SubmissionService.minWords} '
          'words to be shared.'),
    ));
    return false;
  }

  final alreadySent = await SubmissionService.wasSubmitted(deckId);
  if (!context.mounted) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Share "$name"?'),
      content: Text([
        if (intro != null) intro,
        'Send this deck to be reviewed. If it\'s approved, it\'s added to '
            'the online decks so everyone can download it.',
        'Only the deck name, icon and words are sent.',
        if (alreadySent) 'You already sent this deck once.',
      ].join('\n\n')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Share'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  final error = await SubmissionService().submit(
    deckId: deckId,
    name: name,
    icon: icon,
    words: words,
  );
  if (!context.mounted) return error == null;

  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(error ?? 'Thanks! "$name" was sent for review.'),
    backgroundColor: error == null ? Colors.green : Colors.red,
  ));
  return error == null;
}
