// Firebase Project: aurobindo-e72af
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        throw UnsupportedError(
          'Firebase is not configured for iOS in this project yet. '
          'Add GoogleService-Info.plist and configure iOS options here.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  /// Firebase configuration for project: aurobindo-e72af

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAp0baOEdMUSX8Rb4vuNofCgNONnkA4jLE',
    appId: '1:773281831134:web:7b3d6efa5a31c9da7d8a4f',
    messagingSenderId: '773281831134',
    projectId: 'aurobindo-e72af',
    authDomain: 'aurobindo-e72af.firebaseapp.com',
    storageBucket: 'aurobindo-e72af.firebasestorage.app',
    measurementId: 'G-5B5BMQ92R7',
  );

static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBCUTk77piX0FDIyZS86-nkAodh2iV9eG4',
    appId: '1:773281831134:android:fbedb3b36ce43b367d8a4f',
    messagingSenderId: '773281831134',
    projectId: 'aurobindo-e72af',
    storageBucket: 'aurobindo-e72af.firebasestorage.app',
  );
}
