class GameConstants {
  static const double correctTriggerThreshold = -9.0;
  static const double correctResetThreshold = -5.0;
  static const double passTriggerThreshold = 9.0;
  static const double passResetThreshold = 5.0;
  static const double neutralThreshold = 4.0;

  /// The phone counts as "on the forehead" while |z| stays below this.
  static const double placementThreshold = 3.0;

  static const Duration positionConfirmTime = Duration(milliseconds: 150);
  static const Duration wordChangeDelay = Duration(milliseconds: 250);

  /// How long the phone must stay level on the forehead before the countdown starts.
  static const Duration placementHoldTime = Duration(milliseconds: 500);

  static const int defaultGameDuration = 60;
}
