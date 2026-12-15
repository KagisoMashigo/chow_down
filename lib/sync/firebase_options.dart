import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// The Firebase project Chow Down has always used. These values identify the app, they
/// are not secrets: what protects the data is sign-in plus `firestore.rules`.
FirebaseOptions get firebaseOptions =>
    defaultTargetPlatform == TargetPlatform.iOS ? _ios : _android;

const _android = FirebaseOptions(
  apiKey: 'AIzaSyCTlynKJl8RZGQamwiQ84twWTVIMsCvuzM',
  appId: '1:873973766406:android:41b497e9e23d69be8ea687',
  messagingSenderId: '873973766406',
  projectId: 'chow-down-d9b94',
);

const _ios = FirebaseOptions(
  apiKey: 'AIzaSyAk3O0vtQHVAf-PiVWaHdNIrv-36yzo7qA',
  appId: '1:873973766406:ios:5f0ea1eb42740ff98ea687',
  messagingSenderId: '873973766406',
  projectId: 'chow-down-d9b94',
  iosBundleId: 'com.codewithkakes.chowDown',
);

/// Google sign-in: the iOS client, and the web client Firebase checks tokens against.
const googleIosClientId =
    '873973766406-7incvrooh783efo0h4fkdkhfjpe2q552.apps.googleusercontent.com';
const googleServerClientId =
    '873973766406-phd850se9l4o0375md3bfbilbsn8sslv.apps.googleusercontent.com';
