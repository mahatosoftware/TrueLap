// File generated for TrueLap Firebase Configuration
// Based on google-services.json for project: truelap-prod
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Example:
/// ```dart
/// import 'firebase_options.dart';
/// // ...
/// await Firebase.initializeApp(
///   options: DefaultFirebaseOptions.currentPlatform,
/// );
/// ```
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return linux;
      default:
        return android;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBX0MxU0aJ28Fg3UMqJgeQkRXt1iCXGmbI',
    appId: '1:855061052413:web:c0700822eeb67152abb794',
    messagingSenderId: '855061052413',
    projectId: 'truelap-prod',
    authDomain: 'truelap-prod.firebaseapp.com',
    storageBucket: 'truelap-prod.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBX0MxU0aJ28Fg3UMqJgeQkRXt1iCXGmbI',
    appId: '1:855061052413:android:c0700822eeb67152abb794',
    messagingSenderId: '855061052413',
    projectId: 'truelap-prod',
    storageBucket: 'truelap-prod.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBX0MxU0aJ28Fg3UMqJgeQkRXt1iCXGmbI',
    appId: '1:855061052413:ios:c0700822eeb67152abb794',
    messagingSenderId: '855061052413',
    projectId: 'truelap-prod',
    storageBucket: 'truelap-prod.firebasestorage.app',
    androidClientId: '855061052413-7aeki10ksba1pdoscnhb49mablfuhhta.apps.googleusercontent.com',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyBX0MxU0aJ28Fg3UMqJgeQkRXt1iCXGmbI',
    appId: '1:855061052413:ios:c0700822eeb67152abb794',
    messagingSenderId: '855061052413',
    projectId: 'truelap-prod',
    storageBucket: 'truelap-prod.firebasestorage.app',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBX0MxU0aJ28Fg3UMqJgeQkRXt1iCXGmbI',
    appId: '1:855061052413:web:c0700822eeb67152abb794',
    messagingSenderId: '855061052413',
    projectId: 'truelap-prod',
    storageBucket: 'truelap-prod.firebasestorage.app',
  );

  static const FirebaseOptions linux = FirebaseOptions(
    apiKey: 'AIzaSyBX0MxU0aJ28Fg3UMqJgeQkRXt1iCXGmbI',
    appId: '1:855061052413:web:c0700822eeb67152abb794',
    messagingSenderId: '855061052413',
    projectId: 'truelap-prod',
    storageBucket: 'truelap-prod.firebasestorage.app',
  );
}
