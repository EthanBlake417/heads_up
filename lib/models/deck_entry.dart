import 'package:material_ui/material_ui.dart';
import 'package:guess_it/models/category_model.dart';
import 'package:guess_it/utils/icon_mapping.dart';

/// A deck as shown on the home screen.
class DeckEntry {
  static const String allCategoriesId = 'all_categories';
  static const String allCategoriesName = 'All Categories';

  final String id;
  final String name;
  final IconData icon;
  final bool isCustom;

  const DeckEntry({
    required this.id,
    required this.name,
    required this.icon,
    this.isCustom = false,
  });

  /// The "All Categories" tile, which plays words from every deck.
  static const DeckEntry allCategories = DeckEntry(
    id: allCategoriesId,
    name: allCategoriesName,
    icon: Icons.category,
  );

  factory DeckEntry.fromCategory(CategoryModel category) {
    return DeckEntry(
      id: category.id,
      name: category.name,
      icon: IconMapping.getIconFromKey(category.icon),
      isCustom: category.isCustom,
    );
  }

  bool get isAllCategories => id == allCategoriesId;
}
