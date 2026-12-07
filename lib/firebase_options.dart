// Firebase configuration generated from android/app/google-services.json
// Project: nexus-service-pmn-2026 (Android package: com.nexus.service)
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with Firebase in `app_nexus_service`.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have only been configured for Android.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyC6kFBYFEp0jZIXTYBAJbfW8Hlai92igbA',
    appId: '1:961609977143:android:e808052b9c7c0211a4deb2',
    messagingSenderId: '961609977143',
    projectId: 'nexus-service-pmn-2026',
    storageBucket: 'nexus-service-pmn-2026.firebasestorage.app',
  );
}
