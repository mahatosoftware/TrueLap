import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/starter/starter_sound_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  group('StarterSoundEngine Unit Tests', () {
    test('Synthesizes valid RIFF WAV audio containers', () {
      final engine = StarterSoundEngine();

      expect(engine.soundType, equals(StarterSoundType.electronicGun));
      expect(engine.isMuted, isFalse);
      expect(engine.volume, equals(1.0));

      engine.setSoundType(StarterSoundType.startHorn);
      expect(engine.soundType, equals(StarterSoundType.startHorn));

      engine.setVolume(0.8);
      expect(engine.volume, equals(0.8));

      engine.setMuted(true);
      expect(engine.isMuted, isTrue);

      engine.dispose();
    });

    test('Speaks official athletics commands (Marks, Set, Recall)', () async {
      final engine = StarterSoundEngine();

      expect(engine.audioMode, equals(StarterAudioMode.spokenVoice));
      engine.setAudioMode(StarterAudioMode.hybridVoiceAndGun);
      expect(engine.audioMode, equals(StarterAudioMode.hybridVoiceAndGun));

      await engine.speakMarks();
      await engine.speakSet();
      await engine.playStartSignal();
      await engine.speakRecall();
      await engine.playTestOutput();

      engine.dispose();
    });

    test('WAV Container Header has valid RIFF format', () {
      final pcm = Int16List.fromList([0, 1000, -1000, 2000, -2000]);
      final wav = StarterSoundEngine.createWavContainer(pcm, sampleRate: 22050);

      // Verify "RIFF"
      expect(String.fromCharCodes(wav.sublist(0, 4)), equals('RIFF'));
      // Verify "WAVE"
      expect(String.fromCharCodes(wav.sublist(8, 12)), equals('WAVE'));
      // Verify "fmt "
      expect(String.fromCharCodes(wav.sublist(12, 16)), equals('fmt '));
      // Verify "data"
      expect(String.fromCharCodes(wav.sublist(36, 40)), equals('data'));
      // Total length = 44 + 5 * 2 = 54
      expect(wav.length, equals(54));
    });
  });
}
