class AppConstants {
  static const String appName = 'TrueLap';
  static const String packageName = 'in.mahato.truelap';
  static const String publisherName = 'Mahato Software';
  static const String tagline = 'Every Race. Every Result. Fair.';
  static const String appVersion = '1.0.0-PROD';

  // Timing & Precision Thresholds
  static const double maxClockSyncUncertaintyMs = 2.0; // Max acceptable offset error
  static const double closeFinishOverlapMultiplier = 3.0; // Uncertainty band multiplier
  static const int defaultCountdownDurationSeconds = 3;
  static const int minFramesPerSecond = 60;
  static const int targetFramesPerSecond = 120;

  // Track Standard Preferences (8-lane standard track)
  static const List<int> preferredLanesPriority = [4, 5, 3, 6, 2, 7, 1, 8];

  // Scoring Defaults (Gold, Silver, Bronze, 4th, 5th)
  static const Map<int, int> defaultRankPoints = {
    1: 10,
    2: 7,
    3: 5,
    4: 3,
    5: 1,
  };
}
