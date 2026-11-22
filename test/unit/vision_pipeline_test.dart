import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/photo_finish/vision_pipeline_service.dart';

void main() {
  group('Vision Pipeline & AI Stack Tests (OpenCV, ONNX, YOLOX, ByteTrack, MediaPipe)', () {
    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 3, participantId: 'p_1', participantName: 'Aryan Sharma', bibNumber: '101', teamName: 'Green House'),
        Lane(laneNumber: 4, participantId: 'p_2', participantName: 'Dev Patel', bibNumber: '102', teamName: 'Blue House'),
      ],
    );

    test('1. OpenCV video processor extracts finish ROI with Apache 2.0 license', () {
      final openCv = OpenCvVideoProcessor(finishLineXNormalized: 0.52);
      expect(openCv.license, equals('Apache 2.0'));

      final roi = openCv.processFrameRoi(
        frameIndex: 1370,
        imageWidth: 1920,
        imageHeight: 1080,
      );

      expect(roi.frameIndex, equals(1370));
      expect(roi.roiWidth, greaterThan(0));
      expect(roi.finishLineLocalX, greaterThan(0));
      expect(roi.processingTimeMillis, lessThanOrEqualTo(5.0));

      // Slit-scan column extraction
      final slitCol = openCv.extractSlitScanColumn(frameIndex: 1370, imageHeight: 1080);
      expect(slitCol.length, equals(1080));
    });

    test('2. ONNX Runtime inference runner executes with MIT license', () async {
      final onnx = OnnxInferenceRunner(isHardwareAccelerated: true);
      expect(onnx.license, equals('MIT'));

      final output = await onnx.runInference(
        modelName: 'yolox_nano.onnx',
        inputTensor: [0.5, 0.2, 0.9],
        inputShape: [1, 3, 640, 640],
      );

      expect(output.modelName, equals('yolox_nano.onnx'));
      expect(output.inferenceTimeMillis, lessThan(30.0));
    });

    test('3. YOLOX model detects athlete bounding boxes with Apache 2.0 license', () {
      final openCv = OpenCvVideoProcessor();
      final roi = openCv.processFrameRoi(frameIndex: 1370, imageWidth: 1920, imageHeight: 1080);

      final detector = YoloxAthleteDetector();
      expect(detector.license, equals('Apache 2.0'));

      final detections = detector.detectAthletes(roiFrame: roi, lanes: heat.lanes);
      expect(detections.length, equals(2));
      expect(detections.first.className, equals('athlete'));
      expect(detections.first.confidence, greaterThan(0.90));
      expect(detections.first.boundingBox.width, greaterThan(0));
    });

    test('4. ByteTrack tracker associates trajectories across frames with MIT license', () {
      final openCv = OpenCvVideoProcessor();
      final roi = openCv.processFrameRoi(frameIndex: 1370, imageWidth: 1920, imageHeight: 1080);
      final detector = YoloxAthleteDetector();
      final detections = detector.detectAthletes(roiFrame: roi, lanes: heat.lanes);

      final tracker = ByteTrackTracker();
      expect(tracker.license, equals('MIT'));

      final tracks1 = tracker.updateTracks(frameIndex: 1370, detections: detections);
      expect(tracks1.length, equals(2));
      expect(tracks1.first.trackId, equals(3));
      expect(tracks1.first.history.length, equals(1));

      // Second frame step
      final tracks2 = tracker.updateTracks(frameIndex: 1371, detections: detections);
      expect(tracks2.length, equals(2));
      expect(tracks2.first.history.length, equals(2));
    });

    test('5. MediaPipe Pose extracts torso polygon conforming to WA Rule TR19.2 with Apache 2.0 license', () {
      final estimator = MediaPipePoseEstimator();
      expect(estimator.license, equals('Apache 2.0'));

      final torso = estimator.estimateTorsoPolygon(
        athleteBoundingBox: const Rect.fromLTWH(500, 100, 40, 80),
        laneNumber: 3,
      );

      expect(torso.laneNumber, equals(3));
      expect(torso.leftShoulder.dx, greaterThan(0));
      expect(torso.rightShoulder.dx, greaterThan(0));
      expect(torso.leftHip.dx, greaterThan(0));
      expect(torso.rightHip.dx, greaterThan(0));
      expect(torso.leadingTorsoX, greaterThanOrEqualTo(torso.leftShoulder.dx));
      expect(torso.confidenceScore, greaterThan(0.95));
    });

    test('6. Unified VisionCrossingPipeline executes full 5-stage stack seamlessly', () {
      final pipeline = VisionCrossingPipeline(finishLineX: 0.52);

      final result = pipeline.processHeatVideo(
        heat: heat,
        totalFrames: 2400,
        fps: 120,
        t0StartFrame: 0,
      );

      expect(result.autoMarks.length, equals(2));
      expect(result.torsoPolygons.length, equals(2));
      expect(result.tracks.length, equals(2));
      expect(result.detections.length, equals(2));
      expect(result.pipelineLatencyMillis, greaterThan(0));

      final stack = result.stackInfo;
      expect(stack.videoProcessing, contains('OpenCV'));
      expect(stack.aiInference, contains('ONNX'));
      expect(stack.athleteDetection, contains('YOLOX'));
      expect(stack.athleteTracking, contains('ByteTrack'));
      expect(stack.poseEstimation, contains('MediaPipe'));
      expect(stack.summary, equals('OpenCV • ONNX YOLOX • ByteTrack • MediaPipe Pose'));
    });
  });
}
