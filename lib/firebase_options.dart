import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }

    // Native platforms continue using the bundled Firebase config files.
    throw UnsupportedError(
      'DefaultFirebaseOptions are only defined for web in this project.',
    );
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBQUGJTIjkTxR1opNDj4_27JvX7M66aL4g',
    appId: '1:985325209308:web:47652ab1abd6a8d1121619',
    messagingSenderId: '985325209308',
    projectId: 'investiq-6c8e2',
    authDomain: 'investiq-6c8e2.firebaseapp.com',
    storageBucket: 'investiq-6c8e2.firebasestorage.app',
  );
}
