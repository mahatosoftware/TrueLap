import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/hardware/hardware_adapter.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/reports/certificate_generator.dart';
import 'package:truelap/features/timing/race_lifecycle_controller.dart';
import 'package:truelap/features/timing/timing_engine.dart';

void main() {
  group('TrueLap End-to-End Race Simulation Integration Test', () {
    test('Simulates complete race lifecycle: Setup -> Start -> Sensor Crossings -> Photo-Finish -> Referee Sign-off -> Certificate', () async {
      // 1. Setup Organization, Event & Roster of 8 Athletes
      final event = Event(
        id: 'evt_sports_day_2026',
        orgId: 'org_st_jude',
        name: 'St. Jude Annual Athletics Championship 2026',
        venue: 'Main Synthetic Track',
        laneCount: 8,
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 1)),
      );

      final athletes = [
        const Participant(id: 'p_1', eventId: 'evt_1', name: 'Aryan Sharma', gender: 'M', dob: '2010-04-12', teamName: 'Green House', bibNumber: '101', seedTimeSeconds: 11.45),
        const Participant(id: 'p_2', eventId: 'evt_1', name: 'Dev Patel', gender: 'M', dob: '2010-06-20', teamName: 'Blue House', bibNumber: '102', seedTimeSeconds: 11.48),
        const Participant(id: 'p_3', eventId: 'evt_1', name: 'Rohan Gupta', gender: 'M', dob: '2010-01-15', teamName: 'Red House', bibNumber: '103', seedTimeSeconds: 11.60),
        const Participant(id: 'p_4', eventId: 'evt_1', name: 'Aditya Verma', gender: 'M', dob: '2010-08-04', teamName: 'Yellow House', bibNumber: '104', seedTimeSeconds: 11.75),
        const Participant(id: 'p_5', eventId: 'evt_1', name: 'Kabir Khan', gender: 'M', dob: '2010-03-30', teamName: 'Green House', bibNumber: '105', seedTimeSeconds: 11.90),
        const Participant(id: 'p_6', eventId: 'evt_1', name: 'Vihaan Joshi', gender: 'M', dob: '2010-11-18', teamName: 'Blue House', bibNumber: '106', seedTimeSeconds: 12.10),
        const Participant(id: 'p_7', eventId: 'evt_1', name: 'Arjun Reddy', gender: 'M', dob: '2010-07-22', teamName: 'Red House', bibNumber: '107', seedTimeSeconds: 12.25),
        const Participant(id: 'p_8', eventId: 'evt_1', name: 'Reyansh Roy', gender: 'M', dob: '2010-09-09', teamName: 'Yellow House', bibNumber: '108', seedTimeSeconds: 12.50),
      ];

      var race = const Race(
        id: 'race_boys_100m',
        eventId: 'evt_sports_day_2026',
        sportType: 'ATHLETICS',
        category: 'Boys U-16',
        discipline: '100m Sprint',
        distanceMeters: 100,
        state: RaceLifecycleState.draft,
      );

      // 2. Generate Heat & Assign Preferred Lanes
      final heats = HeatGenerator.generateHeats(
        raceId: race.id,
        participants: athletes,
        laneCount: 8,
        mode: SeedingMode.serpentine,
      );

      expect(heats.length, equals(1));
      final heat = heats.first;
      expect(heat.lanes.length, equals(8));

      // Advance State: DRAFT -> SCHEDULED -> DEVICE_CHECK -> READY
      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.scheduled, actorRole: 'RACE_CONTROLLER');
      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.deviceCheck, actorRole: 'RACE_CONTROLLER');
      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.ready, actorRole: 'STARTER');

      // 3. Hardware Arming & Start Gun Fire
      final hardware = MockHardwareAdapter();
      await hardware.arm();
      expect(hardware.isArmed, isTrue);

      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.countdown, actorRole: 'STARTER');

      final t0Micros = DateTime.now().microsecondsSinceEpoch;
      hardware.simulateStartGunFired(t0Micros);

      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.started, actorRole: 'STARTER');
      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.inProgress, actorRole: 'STARTER');

      // 4. Sensor Finish Crossings (Lane 4: 11.420s, Lane 5: 11.428s - 8ms apart!)
      final observations = [
        TimingObservation(
          id: 'obs_1',
          raceId: race.id,
          heatId: heat.id,
          laneNumber: 4,
          bibNumber: '101',
          source: TimingSourceType.infraredPhotocell,
          elapsedMillis: 11420,
          uncertaintyMillis: 10.0,
          recordedAt: DateTime.now(),
        ),
        TimingObservation(
          id: 'obs_2',
          raceId: race.id,
          heatId: heat.id,
          laneNumber: 5,
          bibNumber: '102',
          source: TimingSourceType.infraredPhotocell,
          elapsedMillis: 11428,
          uncertaintyMillis: 10.0,
          recordedAt: DateTime.now(),
        ),
        TimingObservation(
          id: 'obs_3',
          raceId: race.id,
          heatId: heat.id,
          laneNumber: 3,
          bibNumber: '103',
          source: TimingSourceType.infraredPhotocell,
          elapsedMillis: 11600,
          uncertaintyMillis: 10.0,
          recordedAt: DateTime.now(),
        ),
      ];

      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.finished, actorRole: 'TIMING_ENGINE');

      // 5. Timing Engine Ranking & Close Finish Escalation
      final timingResult = TimingEngine.calculateRankings(
        lanes: heat.lanes,
        observations: observations,
      );

      // Verify that close finish between Lane 4 and Lane 5 is detected!
      expect(timingResult.hasCloseFinishReviewRequired, isTrue);
      expect(timingResult.lanesRequiringReview, containsAll([4, 5]));

      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.evidenceReview, actorRole: 'TIMING_ENGINE');

      // 6. Finish Judge Reviews Photo-Finish & Confirms Torso Alignment
      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.provisionalResults, actorRole: 'FINISH_JUDGE');
      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.judging, actorRole: 'FINISH_JUDGE');

      // 7. Chief Referee Sign-off & Digital Signature
      final signedAt = DateTime.utc(2026, 11, 22, 13, 0, 0);
      final signature = TimingEngine.generateRefereeSignature(
        raceId: race.id,
        heatId: heat.id,
        refereeUserId: 'ref_col_nair',
        refereePin: '8819',
        rankings: timingResult.rankings,
        signedAt: signedAt,
      );

      expect(signature, isNotEmpty);

      final officialResult = OfficialResult(
        id: 'res_official_001',
        raceId: race.id,
        heatId: heat.id,
        version: 1,
        rankings: timingResult.rankings,
        refereeUserId: 'ref_col_nair',
        refereeSignature: signature,
        signedAt: signedAt,
        isPublished: true,
      );

      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.approved, actorRole: 'REFEREE');
      race = RaceLifecycleController.transition(race: race, targetState: RaceLifecycleState.published, actorRole: 'REFEREE');

      expect(race.state, equals(RaceLifecycleState.published));
      expect(officialResult.rankings.first.rank, equals(1));
      expect(officialResult.rankings.first.bibNumber, equals('101'));
      expect(officialResult.rankings.first.points, equals(10));

      // 8. Generate Printable PDF Certificate for the Champion
      final winner = officialResult.rankings.first;
      final pdfBytes = await CertificateGenerator.generateAthleteCertificate(
        event: event,
        race: race,
        athlete: winner,
        refereeName: 'Col. Rajesh Nair',
        refereeSignatureHash: signature,
      );

      expect(pdfBytes.length, greaterThan(1000));
      expect(pdfBytes.sublist(0, 4), equals([0x25, 0x50, 0x44, 0x46])); // %PDF

      hardware.dispose();
    });
  });
}
