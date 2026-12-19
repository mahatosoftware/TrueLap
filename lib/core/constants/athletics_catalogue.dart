/// Predefined Athletics Event Catalogue and standard competition categories
/// for simplified Meet Setup in TrueLap.
enum AthleticsEventGroup {
  sprint('Sprint'),
  middleDistance('Middle Distance'),
  longDistance('Long Distance'),
  relay('Relay'),
  field('Field Events');

  final String label;
  const AthleticsEventGroup(this.label);
}

enum FieldScoringMode {
  distanceAttempts,
  verticalHeightProgression,
}

enum LaneAssignmentRule {
  centerOutward, // World Athletics 4,5,3,6,2,7,1,8
  sequential,    // 1..N
  distanceWaterfall, // Group start / waterfall
  none,          // Field events
}

class AthleticsEventTemplate {
  final String id;
  final String name;
  final AthleticsEventGroup group;
  final int distanceMeters;
  final String sportType; // 'ATHLETICS', 'RELAY', 'FIELD'
  final bool isFieldEvent;
  final bool isRelay;
  final bool laneBased;
  final bool staggeredStart;
  final int defaultAttempts;
  final FieldScoringMode fieldScoringMode;
  final LaneAssignmentRule laneRule;
  final int timingPrecisionMillis;

  const AthleticsEventTemplate({
    required this.id,
    required this.name,
    required this.group,
    required this.distanceMeters,
    this.sportType = 'ATHLETICS',
    this.isFieldEvent = false,
    this.isRelay = false,
    this.laneBased = true,
    this.staggeredStart = false,
    this.defaultAttempts = 3,
    this.fieldScoringMode = FieldScoringMode.distanceAttempts,
    this.laneRule = LaneAssignmentRule.centerOutward,
    this.timingPrecisionMillis = 10,
  });
}

class AthleticsCatalogue {
  static const List<AthleticsEventTemplate> events = [
    // Sprint
    AthleticsEventTemplate(
      id: 'sprint_60m',
      name: '60m Sprint',
      group: AthleticsEventGroup.sprint,
      distanceMeters: 60,
    ),
    AthleticsEventTemplate(
      id: 'sprint_100m',
      name: '100m Sprint',
      group: AthleticsEventGroup.sprint,
      distanceMeters: 100,
    ),
    AthleticsEventTemplate(
      id: 'sprint_200m',
      name: '200m Sprint',
      group: AthleticsEventGroup.sprint,
      distanceMeters: 200,
      staggeredStart: true,
    ),
    AthleticsEventTemplate(
      id: 'sprint_400m',
      name: '400m Sprint',
      group: AthleticsEventGroup.sprint,
      distanceMeters: 400,
      staggeredStart: true,
    ),
    AthleticsEventTemplate(
      id: 'hurdles_100m',
      name: '100m Hurdles',
      group: AthleticsEventGroup.sprint,
      distanceMeters: 100,
    ),
    AthleticsEventTemplate(
      id: 'hurdles_110m',
      name: '110m Hurdles',
      group: AthleticsEventGroup.sprint,
      distanceMeters: 110,
    ),
    AthleticsEventTemplate(
      id: 'hurdles_400m',
      name: '400m Hurdles',
      group: AthleticsEventGroup.sprint,
      distanceMeters: 400,
      staggeredStart: true,
    ),

    // Middle Distance
    AthleticsEventTemplate(
      id: 'mid_800m',
      name: '800m Run',
      group: AthleticsEventGroup.middleDistance,
      distanceMeters: 800,
      laneBased: true,
      staggeredStart: true,
    ),
    AthleticsEventTemplate(
      id: 'mid_1500m',
      name: '1500m Run',
      group: AthleticsEventGroup.middleDistance,
      distanceMeters: 1500,
      laneBased: false,
      staggeredStart: true,
    ),

    // Long Distance
    AthleticsEventTemplate(
      id: 'long_3000m',
      name: '3000m Run',
      group: AthleticsEventGroup.longDistance,
      distanceMeters: 3000,
      laneBased: false,
      staggeredStart: true,
    ),
    AthleticsEventTemplate(
      id: 'long_5000m',
      name: '5000m Run',
      group: AthleticsEventGroup.longDistance,
      distanceMeters: 5000,
      laneBased: false,
      staggeredStart: true,
    ),
    AthleticsEventTemplate(
      id: 'long_10000m',
      name: '10000m Run',
      group: AthleticsEventGroup.longDistance,
      distanceMeters: 10000,
      laneBased: false,
      staggeredStart: true,
    ),

    // Relays
    AthleticsEventTemplate(
      id: 'relay_4x100',
      name: '4 × 100m Relay',
      group: AthleticsEventGroup.relay,
      distanceMeters: 400,
      sportType: 'RELAY',
      isRelay: true,
      staggeredStart: true,
    ),
    AthleticsEventTemplate(
      id: 'relay_4x400',
      name: '4 × 400m Relay',
      group: AthleticsEventGroup.relay,
      distanceMeters: 1600,
      sportType: 'RELAY',
      isRelay: true,
      staggeredStart: true,
    ),

    // Field Events
    AthleticsEventTemplate(
      id: 'field_long_jump',
      name: 'Long Jump',
      group: AthleticsEventGroup.field,
      distanceMeters: 0,
      sportType: 'FIELD',
      isFieldEvent: true,
      laneBased: false,
      defaultAttempts: 6,
    ),
    AthleticsEventTemplate(
      id: 'field_high_jump',
      name: 'High Jump',
      group: AthleticsEventGroup.field,
      distanceMeters: 0,
      sportType: 'FIELD',
      isFieldEvent: true,
      laneBased: false,
      defaultAttempts: 3,
      fieldScoringMode: FieldScoringMode.verticalHeightProgression,
      laneRule: LaneAssignmentRule.none,
    ),
    AthleticsEventTemplate(
      id: 'field_pole_vault',
      name: 'Pole Vault',
      group: AthleticsEventGroup.field,
      distanceMeters: 0,
      sportType: 'FIELD',
      isFieldEvent: true,
      laneBased: false,
      defaultAttempts: 3,
      fieldScoringMode: FieldScoringMode.verticalHeightProgression,
      laneRule: LaneAssignmentRule.none,
    ),
    AthleticsEventTemplate(
      id: 'field_triple_jump',
      name: 'Triple Jump',
      group: AthleticsEventGroup.field,
      distanceMeters: 0,
      sportType: 'FIELD',
      isFieldEvent: true,
      laneBased: false,
      defaultAttempts: 6,
    ),
    AthleticsEventTemplate(
      id: 'field_shot_put',
      name: 'Shot Put',
      group: AthleticsEventGroup.field,
      distanceMeters: 0,
      sportType: 'FIELD',
      isFieldEvent: true,
      laneBased: false,
      defaultAttempts: 6,
    ),
    AthleticsEventTemplate(
      id: 'field_discus',
      name: 'Discus Throw',
      group: AthleticsEventGroup.field,
      distanceMeters: 0,
      sportType: 'FIELD',
      isFieldEvent: true,
      laneBased: false,
      defaultAttempts: 6,
    ),
    AthleticsEventTemplate(
      id: 'field_javelin',
      name: 'Javelin Throw',
      group: AthleticsEventGroup.field,
      distanceMeters: 0,
      sportType: 'FIELD',
      isFieldEvent: true,
      laneBased: false,
      defaultAttempts: 6,
    ),
  ];

  static const List<String> standardGenders = ['Boys', 'Girls', 'Men', 'Women', 'Mixed'];
  static const List<String> standardAgeGroups = [
    'Under 12',
    'Under 14',
    'Under 16',
    'Under 18',
    'Open',
    'Masters',
  ];

  static const List<String> presetCategories = [
    'Boys Under 12',
    'Girls Under 12',
    'Boys Under 14',
    'Girls Under 14',
    'Boys Under 16',
    'Girls Under 16',
    'Boys Under 18',
    'Girls Under 18',
    'Men Open',
    'Women Open',
    'Masters Men',
    'Masters Women',
  ];

  static const List<String> defaultFieldAreas = [
    'Long Jump Pit A',
    'High Jump Mat',
    'Throwing Circle (Shot/Discus)',
    'Javelin Runway',
  ];

  static const List<String> competitionTypes = [
    'School Meet',
    'Inter-School / District',
    'State / Regional Championship',
    'Club / Academy Meet',
    'Open Athletics Meet',
  ];
}
