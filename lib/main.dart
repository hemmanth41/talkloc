import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth_screens.dart';
import 'firebase_setup.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: firebaseOptions);
  runApp(const PinTalkApp());
}

class PinTalkApp extends StatelessWidget {
  const PinTalkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PinTalk',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const AuthGate(),
    );
  }
}
