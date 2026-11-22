import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/photo_finish/photo_finish_screen.dart';

void main() {
  testWidgets('PhotoFinishScreen frame stepping and hairline adjustment', (tester) async {
    bool submitted = false;

    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
          participantName: 'Aryan Sharma',
          bibNumber: '104',
          teamName: 'Green House',
        ),
        Lane(
          laneNumber: 4,
          participantId: 'p_2',
          participantName: 'Dev Patel',
          bibNumber: '108',
          teamName: 'Blue House',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoFinishScreen(
          race: race,
          heat: heat,
          onAdjudicationSubmitted: (lanes) {
            submitted = true;
          },
        ),
      ),
    );

    // Initial frame index is 1371
    expect(find.textContaining('Frame: #1371'), findsOneWidget);

    // Tap +1f button
    await tester.tap(find.byKey(const Key('btn_next_1f')));
    await tester.pump();
    expect(find.textContaining('Frame: #1372'), findsOneWidget);

    // Tap -5f button
    await tester.tap(find.byKey(const Key('btn_prev_5f')));
    await tester.pump();
    expect(find.textContaining('Frame: #1367'), findsOneWidget);

    // Submit photo-finish adjudication
    await tester.tap(find.byKey(const Key('btn_submit_adjudication')));
    await tester.pump();
    expect(submitted, isTrue);
  });

  testWidgets('PhotoFinishScreen on compact phone viewport does not overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640); // Compact mobile
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16 Long Distance',
      discipline: '100m Championship Final',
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
          participantName: 'Aryan Sharma Long Athlete Name',
          bibNumber: '104',
          teamName: 'Green House Athletics',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoFinishScreen(
          race: race,
          heat: heat,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Toggle Live Camera feed
    await tester.tap(find.byKey(const Key('btn_toggle_camera_mode')));
    await tester.pumpAndSettle();

    expect(find.textContaining('LIVE CAMERA STREAM'), findsOneWidget);
  });
}
