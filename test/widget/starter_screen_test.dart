import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/starter/starter_screen.dart';

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (call) async => 1,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async => 1,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (call) async => 1,
    );
  });
  testWidgets('StarterScreen interactive countdown and false-start recall', (tester) async {
    bool startCalled = false;
    bool falseStartCalled = false;

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(
          laneNumber: 3,
          participantId: 'p_1',
          participantName: 'Runner A',
          bibNumber: '101',
          teamName: 'Green House',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: StarterScreen(
          race: race,
          heat: heat,
          onStartTriggered: () {
            startCalled = true;
          },
          onFalseStartAborted: () {
            falseStartCalled = true;
          },
        ),
      ),
    );

    // Initial state
    expect(find.text('ALL SYSTEMS READY'), findsOneWidget);
    expect(find.byKey(const Key('btn_marks')), findsOneWidget);

    // 1. Tap "ON YOUR MARKS"
    await tester.tap(find.byKey(const Key('btn_marks')));
    await tester.pump();
    expect(find.text('ON YOUR MARKS'), findsOneWidget);

    // 2. Tap "SET"
    await tester.tap(find.byKey(const Key('btn_set')));
    await tester.pump();
    expect(find.text('SET'), findsOneWidget);

    // 3. Tap "START GUN"
    await tester.tap(find.byKey(const Key('btn_start')));
    await tester.pump();
    expect(startCalled, isTrue);

    // 4. Tap "FALSE START / RECALL"
    await tester.tap(find.byKey(const Key('btn_false_start')));
    await tester.pump();
    expect(falseStartCalled, isTrue);
  });

  testWidgets('StarterScreen provides Bluetooth speaker audio controls and test pulse', (tester) async {
    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: StarterScreen(
          race: race,
          heat: heat,
          onStartTriggered: () {},
          onFalseStartAborted: () {},
        ),
      ),
    );

    // Verify Bluetooth Speaker / PA Horn header is displayed
    expect(find.textContaining('Bluetooth Speaker Output'), findsOneWidget);
    expect(find.text('Speaker Output: ON'), findsOneWidget);

    // Tap "Test Voice" button
    expect(find.byKey(const Key('btn_test_speaker')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_test_speaker')));
    await tester.pump();

    // Verify feedback
    expect(find.textContaining('Playing test voice speech'), findsOneWidget);
  });

  testWidgets('StarterScreen renders without overflow on narrow mobile viewport', (tester) async {
    tester.view.physicalSize = const Size(360, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Senior Women',
      discipline: '100m Hurdles Final',
      distanceMeters: 100,
    );
    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 1, participantId: 'p1', participantName: 'Meera', bibNumber: '101', teamName: 'Alpha Athletics Club'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: StarterScreen(
          race: race,
          heat: heat,
          onStartTriggered: () {},
          onFalseStartAborted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ALL SYSTEMS READY'), findsOneWidget);
    expect(find.byKey(const Key('btn_marks')), findsOneWidget);
    expect(find.byKey(const Key('btn_false_start')), findsOneWidget);
  });

  testWidgets('StarterScreen allows setting active race and heat and notifies callback', (tester) async {
    const heat1 = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 1, participantId: 'p1', participantName: 'Aryan', bibNumber: '101', teamName: 'Alpha'),
      ],
    );
    const race1 = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m',
      distanceMeters: 100,
    );

    const heat2 = Heat(
      id: 'heat_2',
      raceId: 'race_2',
      heatNumber: 2,
      lanes: [
        Lane(laneNumber: 4, participantId: 'p2', participantName: 'Meera', bibNumber: '205', teamName: 'Beta'),
      ],
    );
    const race2 = Race(
      id: 'race_2',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Girls U-18',
      discipline: '200m',
      distanceMeters: 200,
    );

    Race? selectedRace;
    Heat? selectedHeat;

    await tester.pumpWidget(
      MaterialApp(
        home: StarterScreen(
          race: race1,
          heat: heat1,
          availableRaces: const [race1, race2],
          availableHeats: const [heat1, heat2],
          onRaceHeatSelected: (r, h) async {
            selectedRace = r;
            selectedHeat = h;
          },
          onStartTriggered: () {},
          onFalseStartAborted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Boys U-16 100m — Heat 1'), findsOneWidget);
    expect(find.textContaining('L1:'), findsOneWidget);
    expect(find.text('#101 • Alpha'), findsOneWidget);

    await tester.tap(find.byKey(const Key('starter_set_race_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('starter_pick_race_2_heat_2')));
    await tester.pumpAndSettle();

    expect(selectedRace?.id, 'race_2');
    expect(selectedHeat?.id, 'heat_2');
    expect(find.text('Girls U-18 200m — Heat 2'), findsOneWidget);
    expect(find.textContaining('L4:'), findsOneWidget);
    expect(find.text('#205 • Beta'), findsOneWidget);
  });
}
