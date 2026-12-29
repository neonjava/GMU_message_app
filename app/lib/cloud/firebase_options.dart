import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Which Firebase project the app belongs to. To use your own, replace these
/// with what `firebase apps:sdkconfig` prints.
///
/// These values are public by design: they name the project and grant nothing.
/// Access is decided by the sign-in settings in the Firebase console.
FirebaseOptions? get firebaseOptions {
  if (kIsWeb) return _web;
  if (defaultTargetPlatform == TargetPlatform.android) return _android;
  return null;
}

const _web = FirebaseOptions(
  apiKey: 'AIzaSyDcbx6VThpcSdGyGZkDWPmiwo519B9eYOI',
  appId: '1:1036467110132:web:6872186f5214a2bacd9ea1',
  messagingSenderId: '1036467110132',
  projectId: 'gmu-message-app',
  authDomain: 'gmu-message-app.firebaseapp.com',
);

const _android = FirebaseOptions(
  apiKey: 'AIzaSyAmWGVb3XC1NvX8-pYdY-ALvWW3J9NWbDo',
  appId: '1:1036467110132:android:0b5ff322234287aecd9ea1',
  messagingSenderId: '1036467110132',
  projectId: 'gmu-message-app',
);
