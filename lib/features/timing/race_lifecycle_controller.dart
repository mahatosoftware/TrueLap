import 'package:truelap/core/models/domain_models.dart';

class StateTransitionException implements Exception {
  final String message;
  const StateTransitionException(this.message);

  @override
  String toString() => 'StateTransitionException: $message';
}

class RaceLifecycleController {
  /// Defines all valid state transitions allowed in TrueLap
  static const Map<RaceLifecycleState, Set<RaceLifecycleState>> _allowedTransitions = {
    RaceLifecycleState.draft: {
      RaceLifecycleState.scheduled,
      RaceLifecycleState.cancelled,
    },
    RaceLifecycleState.scheduled: {
      RaceLifecycleState.deviceCheck,
      RaceLifecycleState.cancelled,
    },
    RaceLifecycleState.deviceCheck: {
      RaceLifecycleState.ready,
      RaceLifecycleState.scheduled,
      RaceLifecycleState.cancelled,
    },
    RaceLifecycleState.ready: {
      RaceLifecycleState.countdown,
      RaceLifecycleState.deviceCheck,
      RaceLifecycleState.cancelled,
    },
    RaceLifecycleState.countdown: {
      RaceLifecycleState.started,
      RaceLifecycleState.restartPending,
      RaceLifecycleState.ready,
    },
    RaceLifecycleState.started: {
      RaceLifecycleState.inProgress,
      RaceLifecycleState.aborted,
    },
    RaceLifecycleState.inProgress: {
      RaceLifecycleState.finished,
      RaceLifecycleState.aborted,
    },
    RaceLifecycleState.finished: {
      RaceLifecycleState.evidenceReview,
      RaceLifecycleState.provisionalResults,
    },
    RaceLifecycleState.evidenceReview: {
      RaceLifecycleState.provisionalResults,
    },
    RaceLifecycleState.provisionalResults: {
      RaceLifecycleState.judging,
    },
    RaceLifecycleState.judging: {
      RaceLifecycleState.approved,
      RaceLifecycleState.underDispute,
    },
    RaceLifecycleState.underDispute: {
      RaceLifecycleState.judging,
    },
    RaceLifecycleState.approved: {
      RaceLifecycleState.published,
      RaceLifecycleState.underDispute,
    },
    RaceLifecycleState.published: {
      RaceLifecycleState.amended,
    },
    RaceLifecycleState.amended: {
      RaceLifecycleState.published,
    },
    RaceLifecycleState.restartPending: {
      RaceLifecycleState.ready,
      RaceLifecycleState.cancelled,
    },
    RaceLifecycleState.aborted: {
      RaceLifecycleState.restartPending,
      RaceLifecycleState.cancelled,
    },
    RaceLifecycleState.cancelled: {},
  };

  /// Validates whether a state transition is legal
  static bool canTransition({
    required RaceLifecycleState currentState,
    required RaceLifecycleState targetState,
  }) {
    final validTargets = _allowedTransitions[currentState];
    return validTargets != null && validTargets.contains(targetState);
  }

  /// Executes a validated state transition, creating a new linked attempt if restarting
  static Race transition({
    required Race race,
    required RaceLifecycleState targetState,
    required String actorRole,
  }) {
    if (!canTransition(currentState: race.state, targetState: targetState)) {
      throw StateTransitionException(
        'Illegal state transition from ${race.state.name} to ${targetState.name}',
      );
    }

    int nextAttempt = race.attemptNumber;
    if (race.state == RaceLifecycleState.restartPending && targetState == RaceLifecycleState.ready) {
      nextAttempt += 1; // Increment attempt counter on restart
    }

    return race.copyWith(
      state: targetState,
      attemptNumber: nextAttempt,
    );
  }
}
