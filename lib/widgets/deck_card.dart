import 'package:material_ui/material_ui.dart';
import 'package:guess_it/screens/game_screen.dart';

class SimpleDeckCard extends StatelessWidget {
  final String name;
  final IconData icon;
  final List<String> usedWords;
  final bool isCustomDeck;
  final VoidCallback? onLongPress;

  /// Smaller icon and text, for the compact deck grid.
  final bool compact;

  const SimpleDeckCard({
    super.key,
    required this.name,
    required this.icon,
    required this.usedWords,
    this.isCustomDeck = false,
    this.onLongPress,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isCustomDeck ? Colors.purple.shade300 : Colors.transparent,
          width: isCustomDeck ? 2 : 0,
        ),
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  GameScreen(deckName: name, usedWords: usedWords),
            ),
          );
        },
        onLongPress: onLongPress,
        child: Padding(
          padding: EdgeInsets.all(compact ? 4.0 : 8.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: compact ? 30 : 44,
                  color: isCustomDeck
                      ? Colors.purple.shade700
                      : Colors.blue.shade700),
              SizedBox(height: compact ? 4 : 6),
              Flexible(
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: compact ? 12.5 : 16,
                    fontWeight: FontWeight.bold,
                    color: isCustomDeck
                        ? Colors.purple.shade700
                        : Colors.blue.shade700,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isCustomDeck && !compact)
                Flexible(
                  child: Text(
                    '(Custom)',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.purple.shade500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
