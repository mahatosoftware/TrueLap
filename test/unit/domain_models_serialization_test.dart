import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';

void main() {
  group('Domain Models Firestore Serialization & Deserialization Tests', () {
    test('Organization JSON round-trip', () {
      final org = Organization(
        id: 'org_athletics_fed',
        name: 'National Athletics Federation',
        type: 'NATIONAL_BODY',
        logoUrl: 'https://storage.truelap/org.png',
        address: 'Olympic Stadium Complex, New Delhi',
        createdAt: DateTime(2026, 1, 15, 10, 0),
      );

      final json = org.toJson();
      final restored = Organization.fromJson(json);

      expect(restored.id, equals(org.id));
      expect(restored.name, equals(org.name));
      expect(restored.type, equals(org.type));
      expect(restored.logoUrl, equals(org.logoUrl));
      expect(restored.address, equals(org.address));
      expect(restored.createdAt, equals(org.createdAt));
    });

    test('Event JSON round-trip', () {
      final event = Event(
        id: 'evt_state_2026',
        orgId: 'org_athletics_fed',
        name: 'State Track & Field Championships',
        venue: 'Main Synthetic Track',
        laneCount: 8,
        startDate: DateTime(2026, 3, 10, 8, 0),
        endDate: DateTime(2026, 3, 12, 18, 0),
        timezone: 'Asia/Kolkata',
        status: 'ACTIVE',
        scoringRules: const {1: 10, 2: 7, 3: 5, 4: 3, 5: 1},
      );

      final json = event.toJson();
      final restored = Event.fromJson(json);

      expect(restored.id, equals(event.id));
      expect(restored.orgId, equals(event.orgId));
      expect(restored.laneCount, equals(8));
      expect(restored.scoringRules[1], equals(10));
      expect(restored.scoringRules[5], equals(1));
    });

    test('Race & Heat JSON round-trip with full lane array', () {
      final race = const Race(
        id: 'race_boys_100m_final',
        eventId: 'evt_state_2026',
        sportType: 'ATHLETICS',
        category: 'Boys U-16',
        discipline: '100m Final',
        distanceMeters: 100,
        state: RaceLifecycleState.ready,
        attemptNumber: 1,
        activeHeatId: 'heat_100m_01',
      );

      final heat = const Heat(
        id: 'heat_100m_01',
        raceId: 'race_boys_100m_final',
        heatNumber: 1,
        status: 'SCHEDULED',
        lanes: [
          Lane(
            laneNumber: 4,
            participantId: 'p_2',
            participantName: 'Dev Patel',
            bibNumber: '102',
            teamName: 'Blue House',
            teamColorHex: '#3B82F6',
            status: AthleteStatus.checkedIn,
            finishTimeMillis: 11425,
            finishRank: 1,
          ),
          Lane(
            laneNumber: 3,
            participantId: 'p_1',
            participantName: 'Aryan Sharma',
            bibNumber: '101',
            teamName: 'Green House',
            teamColorHex: '#10B981',
            status: AthleteStatus.checkedIn,
            finishTimeMillis: 11434,
            finishRank: 2,
          ),
        ],
      );

      final raceJson = race.toJson();
      final restoredRace = Race.fromJson(raceJson);
      expect(restoredRace.id, equals(race.id));
      expect(restoredRace.state, equals(RaceLifecycleState.ready));
      expect(restoredRace.distanceMeters, equals(100));

      final heatJson = heat.toJson();
      final restoredHeat = Heat.fromJson(heatJson);
      expect(restoredHeat.id, equals(heat.id));
      expect(restoredHeat.lanes.length, equals(2));
      expect(restoredHeat.lanes[0].participantName, equals('Dev Patel'));
      expect(restoredHeat.lanes[0].finishTimeMillis, equals(11425));
      expect(restoredHeat.lanes[0].finishRank, equals(1));
    });

    test('OfficialResult JSON round-trip with referee signature & rankings', () {
      final officialResult = OfficialResult(
        id: 'res_100m_01',
        raceId: 'race_boys_100m_final',
        heatId: 'heat_100m_01',
        version: 1,
        refereeUserId: 'ref_gupta_99',
        refereeSignature: 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
        signedAt: DateTime(2026, 3, 10, 11, 45),
        isPublished: true,
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 4,
            bibNumber: '102',
            participantName: 'Dev Patel',
            teamName: 'Blue House',
            elapsedMillis: 11425,
            formattedTime: '11.425',
            points: 10,
          ),
          RankedAthlete(
            rank: 2,
            laneNumber: 3,
            bibNumber: '101',
            participantName: 'Aryan Sharma',
            teamName: 'Green House',
            elapsedMillis: 11434,
            formattedTime: '11.434',
            points: 7,
          ),
        ],
      );

      final json = officialResult.toJson();
      final restored = OfficialResult.fromJson(json);

      expect(restored.id, equals(officialResult.id));
      expect(restored.refereeUserId, equals('ref_gupta_99'));
      expect(restored.refereeSignature, equals(officialResult.refereeSignature));
      expect(restored.isPublished, isTrue);
      expect(restored.rankings.length, equals(2));
      expect(restored.rankings[0].rank, equals(1));
      expect(restored.rankings[0].points, equals(10));
      expect(restored.rankings[1].rank, equals(2));
      expect(restored.rankings[1].points, equals(7));
    });

    test('DeviceSession & TimingObservation JSON round-trip', () {
      final session = DeviceSession(
        deviceId: 'dev_pixel8_cam1',
        modelName: 'Google Pixel 8 Pro',
        role: DeviceRole.finishCamera,
        batteryLevel: 0.94,
        clockOffsetMillis: 0.25,
        uncertaintyMillis: 0.45,
        isReady: true,
        lastHeartbeat: DateTime(2026, 3, 10, 11, 30),
      );

      final sessionJson = session.toJson();
      final restoredSession = DeviceSession.fromJson(sessionJson);
      expect(restoredSession.deviceId, equals(session.deviceId));
      expect(restoredSession.role, equals(DeviceRole.finishCamera));
      expect(restoredSession.isReady, isTrue);

      final obs = TimingObservation(
        id: 'obs_lane4_01',
        raceId: 'race_boys_100m_final',
        heatId: 'heat_100m_01',
        laneNumber: 4,
        bibNumber: '102',
        source: TimingSourceType.photoFinishFrame,
        elapsedMillis: 11425,
        uncertaintyMillis: 0.8,
        recordedAt: DateTime(2026, 3, 10, 11, 32),
      );

      final obsJson = obs.toJson();
      final restoredObs = TimingObservation.fromJson(obsJson);
      expect(restoredObs.id, equals(obs.id));
      expect(restoredObs.source, equals(TimingSourceType.photoFinishFrame));
      expect(restoredObs.elapsedMillis, equals(11425));
      expect(restoredObs.uncertaintyMillis, equals(0.8));
    });

    test('Multi-Tenant Models JSON round-trip (OrganizationMember, EventCategory, TrackConfiguration, DisplaySession)', () {
      final member = OrganizationMember(
        userId: 'user_judge_01',
        organizationId: 'org_athletics_fed',
        roles: const [OrganizationRole.judge, OrganizationRole.timingOperator],
        displayName: 'Chief Judge John',
        email: 'judge@truelap.com',
        grantedAt: DateTime(2026, 1, 15),
      );
      final memberRestored = OrganizationMember.fromJson(member.toJson());
      expect(memberRestored.userId, equals(member.userId));
      expect(memberRestored.hasRole(OrganizationRole.judge), isTrue);
      expect(memberRestored.hasRole(OrganizationRole.owner), isFalse);

      const category = EventCategory(
        id: 'cat_u16',
        eventId: 'evt_olympic_2026',
        name: 'Boys U16',
        sportType: 'ATHLETICS',
        ageMinYears: 14,
        ageMaxYears: 16,
        genderEligibility: 'M',
      );
      final categoryRestored = EventCategory.fromJson(category.toJson());
      expect(categoryRestored.id, equals('cat_u16'));
      expect(categoryRestored.ageMaxYears, equals(16));

      const track = TrackConfiguration(
        id: 'track_1',
        eventId: 'evt_olympic_2026',
        trackNumber: 1,
        name: 'Lane 1',
        isAvailable: false,
        assignedTimingDeviceId: 'dev_cam1',
      );
      final trackRestored = TrackConfiguration.fromJson(track.toJson());
      expect(trackRestored.trackNumber, equals(1));
      expect(trackRestored.isAvailable, isFalse);

      final displaySession = DisplaySession(
        id: 'disp_stadium_main',
        eventId: 'evt_olympic_2026',
        activeRaceId: 'race_100m',
        activeHeatId: 'heat_1',
        activeScreenMode: DisplayScreenMode.finalists,
        autoRotate: true,
        rotationIntervalSeconds: 12,
        updatedAt: DateTime(2026, 3, 10, 12, 0),
      );
      final displaySessionRestored = DisplaySession.fromJson(displaySession.toJson());
      expect(displaySessionRestored.id, equals('disp_stadium_main'));
      expect(displaySessionRestored.activeScreenMode, equals(DisplayScreenMode.finalists));
      expect(displaySessionRestored.autoRotate, isTrue);
      expect(displaySessionRestored.rotationIntervalSeconds, equals(12));
    });
  });
}
