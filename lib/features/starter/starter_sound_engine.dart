import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

enum StarterAudioMode {
  spokenVoice,          // Speaks: "On your marks", "Set", "Go!" / Gun, "False start!"
  hybridVoiceAndGun,    // Speaks: "On your marks", "Set", Gun Bang, "False start!"
  electronicTonesOnly,  // Tone chimes and electronic gun report
}

enum StarterSoundType {
  electronicGun,   // Official electronic athletics pistol impulse report
  startHorn,       // 1000 Hz electronic starting horn / buzzer
  pureBeep,        // High-pitch pure starting tone
}

class StarterSoundEngine {
  final AudioPlayer _player;
  final FlutterTts? _injectedTts;
  FlutterTts? _lazyTts;

  StarterAudioMode _audioMode = StarterAudioMode.spokenVoice;
  StarterSoundType _soundType = StarterSoundType.electronicGun;
  bool _isMuted = false;
  double _volume = 1.0;

  // Cached in-memory WAV buffers
  Uint8List? _gunWav;
  Uint8List? _hornWav;
  Uint8List? _setWav;
  Uint8List? _marksWav;
  Uint8List? _recallWav;

  StarterSoundEngine({AudioPlayer? player, FlutterTts? tts})
      : _player = player ?? AudioPlayer(),
        _injectedTts = tts {
    _initAudioContext();
    _initTts();
    _pregenerateWavBuffers();
  }

  FlutterTts get _tts => _injectedTts ?? (_lazyTts ??= FlutterTts());

  StarterAudioMode get audioMode => _audioMode;
  StarterSoundType get soundType => _soundType;
  bool get isMuted => _isMuted;
  double get volume => _volume;

  void setAudioMode(StarterAudioMode mode) {
    _audioMode = mode;
  }

  void setSoundType(StarterSoundType type) {
    _soundType = type;
  }

  void setMuted(bool muted) {
    _isMuted = muted;
  }

  void setVolume(double vol) {
    _volume = vol.clamp(0.0, 1.0);
    _player.setVolume(_volume).catchError((_) {});
    _tts.setVolume(_volume).catchError((_) {});
  }

  Future<void> _initTts() async {
    try {
      final tts = _tts;
      await tts.setLanguage("en-US");
      await tts.setSpeechRate(0.48); // Clear, authoritative athletics starter tempo
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
    } catch (e) {
      debugPrint('TTS init note: $e');
    }
  }

  Future<void> _initAudioContext() async {
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setVolume(1.0);

      // Route directly to active output (Bluetooth A2DP / PA speaker / phone speakerphone)
      final AudioContext audioContext = AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false, // Allows Bluetooth SCO/A2DP routing
          stayAwake: true,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.assistanceSonification,
          audioFocus: AndroidAudioFocus.gainTransientExclusive,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: const {},
        ),
      );
      await AudioPlayer.global.setAudioContext(audioContext);
    } catch (e) {
      debugPrint('AudioContext init note: $e');
    }
  }

  void _pregenerateWavBuffers() {
    _gunWav = _generateGunShotWav();
    _hornWav = _generateToneWav(frequencyHz: 1000, durationMs: 400);
    _setWav = _generateToneWav(frequencyHz: 880, durationMs: 250);
    _marksWav = _generateDualToneWav(freq1: 520, freq2: 780, durationMs: 300);
    _recallWav = _generateRecallWav();
  }

  void _playWav(Uint8List wav) {
    unawaited(
      _player.stop().then((_) => _player.play(BytesSource(wav))).catchError((e) {
        debugPrint('Audio playback notice: $e');
      }),
    );
  }

  /// Announces "On your marks" via spoken voice or chime
  Future<void> speakMarks() async {
    if (_isMuted) return;
    try {
      HapticFeedback.lightImpact();
      if (_audioMode == StarterAudioMode.electronicTonesOnly) {
        await playMarksTone();
      } else {
        unawaited(_player.stop().catchError((_) {}));
        unawaited(_tts.stop().catchError((_) {}));
        unawaited(_tts.speak("On your marks").catchError((_) {}));
      }
    } catch (e) {
      debugPrint('speakMarks note: $e');
      await playMarksTone();
    }
  }

  /// Announces "Set" via spoken voice or attention tone
  Future<void> speakSet() async {
    if (_isMuted) return;
    try {
      HapticFeedback.mediumImpact();
      if (_audioMode == StarterAudioMode.electronicTonesOnly) {
        await playSetTone();
      } else {
        unawaited(_player.stop().catchError((_) {}));
        unawaited(_tts.stop().catchError((_) {}));
        unawaited(_tts.speak("Set").catchError((_) {}));
      }
    } catch (e) {
      debugPrint('speakSet note: $e');
      await playSetTone();
    }
  }

  /// Plays the primary start signal (Electronic Gun Report / Horn, with optional "Go!" voice)
  Future<void> playStartSignal() async {
    if (_isMuted) return;
    try {
      HapticFeedback.heavyImpact();

      // Play sharp electronic gun shot WAV report
      final wav = _soundType == StarterSoundType.electronicGun
          ? (_gunWav ?? _generateGunShotWav())
          : (_hornWav ?? _generateToneWav(frequencyHz: 1000, durationMs: 400));

      _playWav(wav);
    } catch (e) {
      debugPrint('playStartSignal notice: $e');
    }
  }

  /// Announces "False start! Stand up!" and sounds double recall blast
  Future<void> speakRecall() async {
    if (_isMuted) return;
    try {
      HapticFeedback.heavyImpact();
      if (_audioMode == StarterAudioMode.electronicTonesOnly) {
        await playRecallSignal();
      } else {
        unawaited(_player.stop().catchError((_) {}));
        unawaited(_tts.stop().catchError((_) {}));
        unawaited(_tts.speak("False start. Stand up.").catchError((_) {}));
        await playRecallSignal();
      }
    } catch (e) {
      debugPrint('speakRecall note: $e');
      await playRecallSignal();
    }
  }

  /// Plays "SET" attention tone (880 Hz beep)
  Future<void> playSetTone() async {
    if (_isMuted) return;
    try {
      HapticFeedback.mediumImpact();
      final wav = _setWav ?? _generateToneWav(frequencyHz: 880, durationMs: 250);
      _playWav(wav);
    } catch (e) {
      debugPrint('playSetTone notice: $e');
    }
  }

  /// Plays "ON YOUR MARKS" chime
  Future<void> playMarksTone() async {
    if (_isMuted) return;
    try {
      HapticFeedback.lightImpact();
      final wav = _marksWav ?? _generateDualToneWav(freq1: 520, freq2: 780, durationMs: 300);
      _playWav(wav);
    } catch (e) {
      debugPrint('playMarksTone notice: $e');
    }
  }

  /// Plays World Athletics TR16.7 False Start Recall Double Blast
  Future<void> playRecallSignal() async {
    if (_isMuted) return;
    try {
      HapticFeedback.heavyImpact();
      final wav = _recallWav ?? _generateRecallWav();
      _playWav(wav);
    } catch (e) {
      debugPrint('playRecallSignal notice: $e');
    }
  }

  /// Test speaker output with spoken confirmation or tone
  Future<void> playTestOutput() async {
    try {
      if (_audioMode != StarterAudioMode.electronicTonesOnly) {
        unawaited(_tts.stop().catchError((_) {}));
        unawaited(_tts.speak("TrueLap starter ready. Bluetooth speaker connected.").catchError((_) {}));
      } else {
        await playTestTone();
      }
    } catch (e) {
      await playTestTone();
    }
  }

  /// Test speaker output tone for Bluetooth pairing verification
  Future<void> playTestTone() async {
    try {
      final wav = _generateToneWav(frequencyHz: 1000, durationMs: 300);
      _playWav(wav);
    } catch (e) {
      debugPrint('playTestTone notice: $e');
    }
  }

  void dispose() {
    _player.dispose();
    _tts.stop().catchError((_) {});
  }

  // -------------------------------------------------------------
  // IN-MEMORY WAV PCM GENERATORS (Zero network, zero assets)
  // -------------------------------------------------------------

  /// Synthesizes a World Athletics electronic start gun impulse report:
  /// High-energy transient onset followed by exponential decay with resonant body.
  static Uint8List _generateGunShotWav({int sampleRate = 22050, int durationMs = 350}) {
    final int numSamples = (sampleRate * (durationMs / 1000)).round();
    final Int16List pcmSamples = Int16List(numSamples);
    final random = math.Random(42);

    for (int i = 0; i < numSamples; i++) {
      final double t = i / sampleRate;
      // Sharp attack envelope
      final double decay = math.exp(-t * 22.0); // fast decay
      // Noise burst for the "crack"
      final double noise = (random.nextDouble() * 2.0 - 1.0) * decay;
      // Low-frequency boom (120 Hz)
      final double lowBoom = math.sin(2 * math.pi * 120 * t) * math.exp(-t * 8.0);
      // Mid-frequency horn ring (650 Hz)
      final double midRing = math.sin(2 * math.pi * 650 * t) * math.exp(-t * 14.0);

      final double sample = (noise * 0.65 + lowBoom * 0.45 + midRing * 0.35) * 32767.0;
      pcmSamples[i] = sample.clamp(-32768.0, 32767.0).toInt();
    }

    return createWavContainer(pcmSamples, sampleRate: sampleRate);
  }

  /// Synthesizes pure electronic starting horn / beep
  static Uint8List _generateToneWav({required double frequencyHz, required int durationMs, int sampleRate = 22050}) {
    final int numSamples = (sampleRate * (durationMs / 1000)).round();
    final Int16List pcmSamples = Int16List(numSamples);

    for (int i = 0; i < numSamples; i++) {
      final double t = i / sampleRate;
      // Smooth attack and release to prevent speaker clicks
      double envelope = 1.0;
      if (i < 150) envelope = i / 150.0;
      if (i > numSamples - 150) envelope = (numSamples - i) / 150.0;

      final double sample = math.sin(2 * math.pi * frequencyHz * t) * envelope * 32000.0;
      pcmSamples[i] = sample.clamp(-32768.0, 32767.0).toInt();
    }

    return createWavContainer(pcmSamples, sampleRate: sampleRate);
  }

  /// Synthesizes dual chime
  static Uint8List _generateDualToneWav({required double freq1, required double freq2, required int durationMs, int sampleRate = 22050}) {
    final int numSamples = (sampleRate * (durationMs / 1000)).round();
    final int half = numSamples ~/ 2;
    final Int16List pcmSamples = Int16List(numSamples);

    for (int i = 0; i < numSamples; i++) {
      final double t = i / sampleRate;
      final double freq = i < half ? freq1 : freq2;
      double envelope = 1.0;
      if (i < 100) envelope = i / 100.0;
      if (i > numSamples - 100) envelope = (numSamples - i) / 100.0;

      final double sample = math.sin(2 * math.pi * freq * t) * envelope * 28000.0;
      pcmSamples[i] = sample.clamp(-32768.0, 32767.0).toInt();
    }

    return createWavContainer(pcmSamples, sampleRate: sampleRate);
  }

  /// Synthesizes false start double blast recall (TR16.7)
  static Uint8List _generateRecallWav({int sampleRate = 22050}) {
    const int blastMs = 150;
    const int gapMs = 80;
    final int blastSamples = (sampleRate * (blastMs / 1000)).round();
    final int gapSamples = (sampleRate * (gapMs / 1000)).round();
    final int totalSamples = (blastSamples * 2) + gapSamples;
    final Int16List pcmSamples = Int16List(totalSamples);

    // Blast 1
    for (int i = 0; i < blastSamples; i++) {
      final double t = i / sampleRate;
      pcmSamples[i] = (math.sin(2 * math.pi * 600 * t) * 32000.0).toInt();
    }
    // Gap: zeros
    // Blast 2
    for (int i = 0; i < blastSamples; i++) {
      final double t = i / sampleRate;
      pcmSamples[blastSamples + gapSamples + i] = (math.sin(2 * math.pi * 600 * t) * 32000.0).toInt();
    }

    return createWavContainer(pcmSamples, sampleRate: sampleRate);
  }

  /// Wraps 16-bit PCM samples into standard 44-byte RIFF WAV container
  @visibleForTesting
  static Uint8List createWavContainer(Int16List samples, {required int sampleRate}) {
    final int numChannels = 1; // Mono
    final int bytesPerSample = 2; // 16-bit
    final int dataSize = samples.length * bytesPerSample;
    final int fileSize = 36 + dataSize;
    final int byteRate = sampleRate * numChannels * bytesPerSample;
    final int blockAlign = numChannels * bytesPerSample;

    final ByteData byteData = ByteData(44 + dataSize);

    // RIFF Header
    byteData.setUint8(0, 0x52); // 'R'
    byteData.setUint8(1, 0x49); // 'I'
    byteData.setUint8(2, 0x46); // 'F'
    byteData.setUint8(3, 0x46); // 'F'
    byteData.setUint32(4, fileSize, Endian.little);
    byteData.setUint8(8, 0x57);  // 'W'
    byteData.setUint8(9, 0x41);  // 'A'
    byteData.setUint8(10, 0x56); // 'V'
    byteData.setUint8(11, 0x45); // 'E'

    // fmt subchunk
    byteData.setUint8(12, 0x66); // 'f'
    byteData.setUint8(13, 0x6D); // 'm'
    byteData.setUint8(14, 0x74); // 't'
    byteData.setUint8(15, 0x20); // ' '
    byteData.setUint32(16, 16, Endian.little); // Subchunk1Size (16 for PCM)
    byteData.setUint16(20, 1, Endian.little);  // AudioFormat (1 for PCM)
    byteData.setUint16(22, numChannels, Endian.little);
    byteData.setUint32(24, sampleRate, Endian.little);
    byteData.setUint32(28, byteRate, Endian.little);
    byteData.setUint16(32, blockAlign, Endian.little);
    byteData.setUint16(34, 16, Endian.little); // BitsPerSample

    // data subchunk
    byteData.setUint8(36, 0x64); // 'd'
    byteData.setUint8(37, 0x61); // 'a'
    byteData.setUint8(38, 0x74); // 't'
    byteData.setUint8(39, 0x61); // 'a'
    byteData.setUint32(40, dataSize, Endian.little);

    // Copy PCM sample bytes
    for (int i = 0; i < samples.length; i++) {
      byteData.setInt16(44 + (i * 2), samples[i], Endian.little);
    }

    return byteData.buffer.asUint8List();
  }
}
