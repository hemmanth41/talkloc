import 'package:flutter/material.dart';

import 'setup_screen.dart';
import 'theme.dart';

void main() {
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
      home: const SetupScreen(),
    );
  }
}
