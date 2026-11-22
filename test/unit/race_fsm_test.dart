import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/timing/race_lifecycle_controller.dart';

void main() {
  group('RaceLifecycleController Unit Tests', () {
    test('Allows valid progression through race lifecycle', () {
      var race = const Race(
        id: 'race_1',
        eventId: 'evt_1',
        sportType: 'ATHLETICS',
        category: 'Boys U-16',
        discipline: '100m',
        distanceMeters: 100,
        state: RaceLifecycleState.draft,
      );

      // Draft -> Scheduled
      race = RaceLifecycleController.transition(
        race: race,
        targetState: RaceLifecycleState.scheduled,
        actorRole: 'RACE_CONTROLLER',
      );
      expect(race.state, equals(RaceLifecycleState.scheduled));

      // Scheduled -> DeviceCheck
      race = RaceLifecycleController.transition(
        race: race,
        targetState: RaceLifecycleState.deviceCheck,
        actorRole: 'RACE_CONTROLLER',
      );
      expect(race.state, equals(RaceLifecycleState.deviceCheck));

      // DeviceCheck -> Ready
      race = RaceLifecycleController.transition(
        race: race,
        targetState: RaceLifecycleState.ready,
        actorRole: 'STARTER',
      );
      expect(race.state, equals(RaceLifecycleState.ready));

      // Ready -> Countdown
      race = RaceLifecycleController.transition(
        race: race,
        targetState: RaceLifecycleState.countdown,
        actorRole: 'STARTER',
      );
      expect(race.state, equals(RaceLifecycleState.countdown));

      // Countdown -> Started
      race = RaceLifecycleController.transition(
        race: race,
        targetState: RaceLifecycleState.started,
        actorRole: 'STARTER',
      );
      expect(race.state, equals(RaceLifecycleState.started));
      expect(race.attemptNumber, equals(1));
    });

    test('Throws exception on illegal state transitions', () {
      const race = Race(
        id: 'race_1',
        eventId: 'evt_1',
        sportType: 'ATHLETICS',
        category: 'Boys U-16',
        discipline: '100m',
        distanceMeters: 100,
        state: RaceLifecycleState.draft,
      );

      // Cannot jump from DRAFT straight to PUBLISHED
      expect(
        () => RaceLifecycleController.transition(
          race: race,
          targetState: RaceLifecycleState.published,
          actorRole: 'SPECTATOR',
        ),
        throwsA(isA<StateTransitionException>()),
      );
    });

    test('Increments attempt counter on restart from false start', () {
      var race = const Race(
        id: 'race_1',
        eventId: 'evt_1',
        sportType: 'ATHLETICS',
        category: 'Boys U-16',
        discipline: '100m',
        distanceMeters: 100,
        state: RaceLifecycleState.countdown,
        attemptNumber: 1,
      );

      // Countdown -> RestartPending (False start)
      race = RaceLifecycleController.transition(
        race: race,
        targetState: RaceLifecycleState.restartPending,
        actorRole: 'STARTER',
      );
      expect(race.state, equals(RaceLifecycleState.restartPending));
      expect(race.attemptNumber, equals(1));

      // RestartPending -> Ready (Attempt increments!)
      race = RaceLifecycleController.transition(
        race: race,
        targetState: RaceLifecycleState.ready,
        actorRole: 'STARTER',
      );
      expect(race.state, equals(RaceLifecycleState.ready));
      expect(race.attemptNumber, equals(2));
    });
  });
}
