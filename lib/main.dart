import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'auth_screens.dart';
import 'firebase_setup.dart';
import 'privacy.dart';
import 'push.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: firebaseOptions);
  await Privacy.load();
  FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
  runApp(const PinTalkApp());
}

class PinTalkApp extends StatelessWidget {
  const PinTalkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PinTalk',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const AuthGate(),
    );
  }
}
