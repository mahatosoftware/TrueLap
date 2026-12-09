import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/scoreboard/scoreboard_tv_screen.dart';

void main() {
  testWidgets('ScoreboardTvScreen renders landscape podium cards and official status', (tester) async {
    // 1080p Landscape Viewport
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'Inter-House Athletics Championship 2026',
      venue: 'Main Synthetic Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m Sprint',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [],
    );

    final rankings = [
      const RankedAthlete(
        rank: 1,
        laneNumber: 3,
        bibNumber: '104',
        participantName: 'Aryan Sharma',
        teamName: 'Green House',
        elapsedMillis: 11428,
        formattedTime: '11.428',
        points: 10,
      ),
      const RankedAthlete(
        rank: 2,
        laneNumber: 4,
        bibNumber: '108',
        participantName: 'Dev Patel',
        teamName: 'Blue House',
        elapsedMillis: 11436,
        formattedTime: '11.436',
        points: 7,
      ),
      const RankedAthlete(
        rank: 3,
        laneNumber: 2,
        bibNumber: '102',
        participantName: 'Rohan Gupta',
        teamName: 'Red House',
        elapsedMillis: 11580,
        formattedTime: '11.580',
        points: 5,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ScoreboardTvScreen(
          event: event,
          race: race,
          heat: heat,
          rankings: rankings,
          isOfficial: true,
        ),
      ),
    );

    expect(find.text('TRUELAP LIVE'), findsOneWidget);
    expect(find.text('OFFICIAL RESULT — APPROVED'), findsOneWidget);
    expect(find.text('Boys U-16 — 100m Sprint (Heat 1)'), findsOneWidget);

    // Verify athletes & formatted times
    expect(find.text('Aryan Sharma'), findsOneWidget);
    expect(find.text('11.428'), findsOneWidget);
    expect(find.text('+10'), findsOneWidget);

    expect(find.text('Dev Patel'), findsOneWidget);
    expect(find.text('11.436'), findsOneWidget);
    expect(find.text('+7'), findsOneWidget);

    expect(find.text('Rohan Gupta'), findsOneWidget);
    expect(find.text('11.580'), findsOneWidget);
    expect(find.text('+5'), findsOneWidget);
  });

  testWidgets('ScoreboardTvScreen renders cleanly on compact viewports with long titles without overflow', (tester) async {
    tester.view.physicalSize = const Size(800, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'St. Jude Annual National Athletics Championship 2026 Invitational Meet',
      venue: 'Main Synthetic Track Stadium',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys Under-16 Senior State Championship',
      discipline: '4x100m Relay Finals with Preferred Lanes',
      distanceMeters: 400,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [],
    );

    final rankings = [
      const RankedAthlete(
        rank: 1,
        laneNumber: 3,
        bibNumber: '104',
        participantName: 'Aryan Sharma With Very Long Athlete Name',
        teamName: 'Green House Athletics Academy Elite Division',
        elapsedMillis: 11428,
        formattedTime: '11.428 (±0.8ms)',
        points: 10,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ScoreboardTvScreen(
          event: event,
          race: race,
          heat: heat,
          rankings: rankings,
          isOfficial: true,
        ),
      ),
    );

    expect(find.text('TRUELAP LIVE'), findsOneWidget);
  });

  testWidgets('ScoreboardTvScreen renders without overflow on narrow mobile portrait screen', (tester) async {
    tester.view.physicalSize = const Size(360, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'St. Jude Annual Championship 2026',
      venue: 'Main Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m Final',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [],
    );

    final rankings = [
      const RankedAthlete(
        rank: 1,
        laneNumber: 3,
        bibNumber: '104',
        participantName: 'Aryan Sharma',
        teamName: 'Green House',
        elapsedMillis: 11428,
        formattedTime: '11.428',
        points: 10,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ScoreboardTvScreen(
          event: event,
          race: race,
          heat: heat,
          rankings: rankings,
          isOfficial: true,
        ),
      ),
    );

    expect(find.textContaining('LIVE'), findsOneWidget);
    expect(find.text('OFFICIAL'), findsOneWidget);
  });

  testWidgets('ScoreboardTvScreen updates live when officialResultsStream publishes winner', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final streamCtrl = StreamController<List<OfficialResult>>();
    addTearDown(streamCtrl.close);

    final event = Event(
      id: 'evt_live',
      orgId: 'org_1',
      name: 'State Meet',
      venue: 'Olympic Stadium',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );
    const race = Race(
      id: 'race_live',
      eventId: 'evt_live',
      sportType: 'ATHLETICS',
      category: 'Men Open',
      discipline: '100m',
      distanceMeters: 100,
    );
    const heat = Heat(id: 'heat_live_1', raceId: 'race_live', heatNumber: 1, lanes: []);

    await tester.pumpWidget(
      MaterialApp(
        home: ScoreboardTvScreen(
          event: event,
          race: race,
          heat: heat,
          rankings: const [],
          isOfficial: false,
          officialResultsStream: streamCtrl.stream,
        ),
      ),
    );

    expect(find.textContaining('PROVISIONAL'), findsOneWidget);

    streamCtrl.add([
      OfficialResult(
        id: 'res_1',
        raceId: 'race_live',
        heatId: 'heat_live_1',
        version: 1,
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 4,
            bibNumber: '201',
            participantName: 'Vikram Rao',
            teamName: 'Titans',
            elapsedMillis: 10890,
            formattedTime: '10.890',
            points: 10,
          ),
        ],
        refereeUserId: 'judge_1',
        refereeSignature: 'SIG_1',
        signedAt: DateTime.now(),
        isPublished: true,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.textContaining('OFFICIAL RESULT'), findsOneWidget);
    expect(find.text('Vikram Rao'), findsOneWidget);
    expect(find.text('10.890'), findsOneWidget);
  });
}
