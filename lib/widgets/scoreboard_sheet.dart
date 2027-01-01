import 'package:material_ui/material_ui.dart';
import 'package:guess_it/game/team_match.dart';
import 'package:guess_it/theme/app_theme.dart';

/// Team scores, with +/- to fix mistakes and a choice of who goes next.
Future<void> showScoreboard(BuildContext context) {
  final match = TeamMatch.instance;
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (context) => ListenableBuilder(
      listenable: match,
      builder: (context, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Scoreboard',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.shade700,
                ),
              ),
              const SizedBox(height: 4),
              const Text('Tap a team to make it go next'),
              const SizedBox(height: 8),
              for (var i = 0; i < match.names.length; i++)
                ListTile(
                  key: ValueKey('score_row_$i'),
                  onTap: () => match.setCurrent(i),
                  leading: Icon(
                    i == match.current ? Icons.play_arrow : null,
                    color: AppColors.shade700,
                  ),
                  title: Text(
                    match.names[i],
                    style: TextStyle(
                      fontWeight: i == match.current
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove),
                        tooltip: 'Minus one',
                        onPressed: () => match.adjust(i, -1),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text(
                          '${match.scores[i]}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add),
                        tooltip: 'Plus one',
                        onPressed: () => match.adjust(i, 1),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.restart_alt),
                label: const Text('New game (reset scores)'),
                onPressed: match.resetScores,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
