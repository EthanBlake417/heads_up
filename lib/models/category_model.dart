class CategoryModel {
  final String id;
  final String name;
  final String icon;
  final int lastUpdated;

  /// True for a deck that exists only on this device (made by the player).
  /// Sync never deletes or overwrites these.
  final bool isCustom;

  CategoryModel({
    required this.id,
    required this.name,
    required this.icon,
    required this.lastUpdated,
    this.isCustom = false,
  });

  CategoryModel copyWith({bool? isCustom}) {
    return CategoryModel(
      id: id,
      name: name,
      icon: icon,
      lastUpdated: lastUpdated,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'icon': icon,
      'lastUpdated': lastUpdated,
      'isCustom': isCustom ? 1 : 0,
    };
  }

  factory CategoryModel.fromMap(Map<String, dynamic> map) {
    final custom = map['isCustom'];
    return CategoryModel(
      id: map['id'],
      name: map['name'],
      icon: map['icon'],
      lastUpdated: map['lastUpdated'],
      // SQLite stores 0/1; older backups have no value at all.
      isCustom: custom == true || custom == 1,
    );
  }

  factory CategoryModel.fromFirestore(
      Map<String, dynamic> map, String documentId) {
    return CategoryModel(
      id: documentId,
      name: map['name'] ?? '',
      icon: map['icon'] ?? 'category', // Default icon name
      lastUpdated: map['lastUpdated'] ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}
