// lib/utils/icon_mapping.dart
import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class IconMapping {
  /// Icon names shown in the icon pickers, and the icons they stand for.
  /// A deck stores the name as a key: lower case, spaces as underscores
  /// ("TV Shows" is stored as "tv_shows").
  ///
  /// Don't rename or remove a name: decks in Firebase and on phones refer
  /// to them. Add new ones instead.
  static final Map<String, IconData> availableIcons = {
    'Category': Icons.category,
    'Animals': FontAwesomeIcons.paw.data,
    'Movies': FontAwesomeIcons.film.data,
    'Food': FontAwesomeIcons.burger.data,
    'Sports': FontAwesomeIcons.medal.data,
    'Music': FontAwesomeIcons.music.data,
    'Countries': FontAwesomeIcons.earthAmericas.data,
    'Celebrities': FontAwesomeIcons.star.data,
    'Professions': FontAwesomeIcons.briefcase.data,
    'Science': FontAwesomeIcons.flask.data,
    'Literature': FontAwesomeIcons.bookOpen.data,
    'History': FontAwesomeIcons.landmark.data,
    'TV Shows': FontAwesomeIcons.tv.data,
    'Brands': FontAwesomeIcons.tags.data,
    'Slang': FontAwesomeIcons.commentDots.data,
    'Objects': FontAwesomeIcons.mugHot.data,
    'Technology': FontAwesomeIcons.microchip.data,
    'Mythology': FontAwesomeIcons.boltLightning.data,
    'Video Games': FontAwesomeIcons.gamepad.data,
    'Nature': FontAwesomeIcons.mountainSun.data,
    'Fashion': FontAwesomeIcons.shirt.data,
    'Disney': FontAwesomeIcons.wandMagicSparkles.data,
    'Board Games': FontAwesomeIcons.dice.data,
    'Fantasy': FontAwesomeIcons.dragon.data,
    'Religion': FontAwesomeIcons.church.data,
    'Theater': FontAwesomeIcons.masksTheater.data,
    'Characters': Icons.face,
    'Art': FontAwesomeIcons.palette.data,
    'Hobbies': Icons.emoji_events,
    'Travel': Icons.luggage,
    'Cars': Icons.directions_car,
    'Space': FontAwesomeIcons.rocket.data,
    'Medical': Icons.medical_services,
    'Weather': Icons.wb_sunny,
    'School': Icons.school,
    'Business': Icons.business,
    'Math': Icons.calculate,
    'Transportation': Icons.directions_bus,
    'Buildings': Icons.apartment,
    'Furniture': Icons.chair,
    'Colors': Icons.color_lens,
    'Instruments': FontAwesomeIcons.drum.data,
    'Ocean': FontAwesomeIcons.water.data,
    'Computer': Icons.computer,
    'Photography': FontAwesomeIcons.camera.data,
    'Party': Icons.celebration,
    'Holiday': Icons.card_giftcard,
    'Fitness': Icons.fitness_center,
    'Comedy': Icons.sentiment_very_satisfied,
    'Drama': Icons.theaters,
    'Mystery': FontAwesomeIcons.magnifyingGlass.data,
    'Horror': FontAwesomeIcons.ghost.data,
    // Added December 2026.
    'Mixed': FontAwesomeIcons.shuffle.data,
    'Superheroes': FontAwesomeIcons.mask.data,
    'Basketball': FontAwesomeIcons.basketball.data,
    'Soccer': FontAwesomeIcons.futbol.data,
    'Baseball': FontAwesomeIcons.baseball.data,
    'Football': FontAwesomeIcons.football.data,
    'Gymnastics': Icons.sports_gymnastics,
    'Weightlifting': FontAwesomeIcons.dumbbell.data,
    'Bible': FontAwesomeIcons.bookBible.data,
    'Scroll': FontAwesomeIcons.scroll.data,
    'Vinyl': FontAwesomeIcons.recordVinyl.data,
    'Guitar': FontAwesomeIcons.guitar.data,
    'Radio': FontAwesomeIcons.radio.data,
    'Boombox': Icons.speaker,
    'Compact Disc': FontAwesomeIcons.compactDisc.data,
    'Microphone': FontAwesomeIcons.microphone.data,
    'Headphones': FontAwesomeIcons.headphones.data,
    'Classical': Icons.piano,
    'Sheet Music': Icons.library_music,
    'Sound Effects': FontAwesomeIcons.volumeHigh.data,
    'Crown': FontAwesomeIcons.crown.data,
    'Wizard': FontAwesomeIcons.hatWizard.data,
    'Ring': FontAwesomeIcons.ring.data,
    'Cowboy': FontAwesomeIcons.hatCowboy.data,
    'Airplanes': FontAwesomeIcons.plane.data,
    'Programming': FontAwesomeIcons.code.data,
    'Landmarks': FontAwesomeIcons.monument.data,
    'Office': FontAwesomeIcons.building.data,
    'Chess': FontAwesomeIcons.chessKnight.data,
    'Fruit': FontAwesomeIcons.appleWhole.data,
    'Award': FontAwesomeIcons.award.data,
    'Impressions': FontAwesomeIcons.faceGrinTongueWink.data,
    'Quotes': FontAwesomeIcons.quoteLeft.data,
    'Birthday': FontAwesomeIcons.cakeCandles.data,
    'Actions': FontAwesomeIcons.personRunning.data,
    // Added January 2027.
    'Dinosaurs': FontAwesomeIcons.bone.data,
    'Dogs': FontAwesomeIcons.dog.data,
    'Cats': FontAwesomeIcons.cat.data,
    'Horses': FontAwesomeIcons.horse.data,
    'Fish': FontAwesomeIcons.fish.data,
    'Birds': FontAwesomeIcons.dove.data,
    'Bugs': FontAwesomeIcons.bugs.data,
    'Frogs': FontAwesomeIcons.frog.data,
    'Trees': FontAwesomeIcons.tree.data,
    'Plants': FontAwesomeIcons.seedling.data,
    'Pizza': FontAwesomeIcons.pizzaSlice.data,
    'Dessert': FontAwesomeIcons.iceCream.data,
    'Cookies': FontAwesomeIcons.cookie.data,
    'Vegetables': FontAwesomeIcons.carrot.data,
    'Christmas': FontAwesomeIcons.candyCane.data,
    'Easter': FontAwesomeIcons.egg.data,
    'Winter': FontAwesomeIcons.snowflake.data,
    'Night': FontAwesomeIcons.moon.data,
    'Pirates': FontAwesomeIcons.skullCrossbones.data,
    'Sailing': FontAwesomeIcons.anchor.data,
    'Ships': FontAwesomeIcons.ship.data,
    'Trains': FontAwesomeIcons.train.data,
    'Bikes': FontAwesomeIcons.bicycle.data,
    'Camping': FontAwesomeIcons.campground.data,
    'Hiking': FontAwesomeIcons.personHiking.data,
    'Swimming': FontAwesomeIcons.personSwimming.data,
    'Skiing': FontAwesomeIcons.personSkiing.data,
    'Golf': FontAwesomeIcons.golfBallTee.data,
    'Hockey': FontAwesomeIcons.hockeyPuck.data,
    'Volleyball': FontAwesomeIcons.volleyball.data,
    'Bowling': FontAwesomeIcons.bowlingBall.data,
    'Boxing': FontAwesomeIcons.handFist.data,
    'Love': FontAwesomeIcons.heart.data,
    'Babies': FontAwesomeIcons.baby.data,
    'Family': FontAwesomeIcons.peopleGroup.data,
    'Robots': FontAwesomeIcons.robot.data,
    'Atoms': FontAwesomeIcons.atom.data,
    'Biology': FontAwesomeIcons.dna.data,
    'Brain': FontAwesomeIcons.brain.data,
    'Teeth': FontAwesomeIcons.tooth.data,
    'Money': FontAwesomeIcons.moneyBill.data,
    'Shopping': FontAwesomeIcons.cartShopping.data,
    'Jewelry': FontAwesomeIcons.gem.data,
    'Ideas': FontAwesomeIcons.lightbulb.data,
    'Fire': FontAwesomeIcons.fire.data,
    'Spies': FontAwesomeIcons.userSecret.data,
    'Astronauts': FontAwesomeIcons.userAstronaut.data,
    'Flags': FontAwesomeIcons.flag.data,
    'Construction': FontAwesomeIcons.helmetSafety.data,
    'Law': FontAwesomeIcons.gavel.data,
    'Painting': FontAwesomeIcons.paintbrush.data,
    'Castles': Icons.castle,
  };

  /// Older icon names that decks may still store, mapped to a current name.
  static const Map<String, String> _aliases = {
    'pets': 'animals',
    'movie': 'movies',
    'restaurant': 'food',
    'sports_soccer': 'soccer',
    'music_note': 'music',
    'tv': 'tv_shows',
    'kitchen': 'objects',
    'theater_comedy': 'theater',
    'public': 'countries',
  };

  // Pre-computed reverse lookup: storage key -> icon (e.g. "tv_shows" -> Icons.tv)
  static final Map<String, IconData> _keyCache = {
    for (final entry in availableIcons.entries)
      entry.key.toLowerCase().replaceAll(' ', '_'): entry.value,
  };

  /// Every storage key, in picker order.
  static List<String> get keys => _keyCache.keys.toList();

  static String displayNameToKey(String displayName) {
    return displayName.toLowerCase().replaceAll(' ', '_');
  }

  static String keyToDisplayName(String key) {
    return key
        .split('_')
        .map((word) =>
            word.isNotEmpty ? word[0].toUpperCase() + word.substring(1) : '')
        .join(' ');
  }

  static bool isKnownKey(String key) =>
      _keyCache.containsKey(key) || _aliases.containsKey(key);

  static IconData getIconFromKey(String key) {
    var normalized = key.toLowerCase().replaceAll(' ', '_');
    normalized = _aliases[normalized] ?? normalized;

    final cached = _keyCache[normalized];
    if (cached != null) return cached;

    // Partial match fallback for non-standard keys
    for (final entry in _keyCache.entries) {
      if (entry.key.contains(normalized) || normalized.contains(entry.key)) {
        return entry.value;
      }
    }

    return Icons.category;
  }

  // Check if an icon is a FontAwesome icon
  static bool isFontAwesomeIcon(IconData icon) {
    return icon.fontFamily == 'FontAwesomeSolid' ||
        icon.fontFamily == 'FontAwesomeRegular' ||
        icon.fontFamily == 'FontAwesomeBrands';
  }
}
