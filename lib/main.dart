import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart'; // created by: flutterfire configure
import 'm1_auth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(MaterialApp(
    title: 'SHAS Masjid Activities',
    theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6B53)),
    home: const AuthGate(),
  ));
}
