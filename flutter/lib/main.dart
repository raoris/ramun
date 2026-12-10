// ignore_for_file: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'src/app_engine.dart';
import 'src/core_db.dart';
import 'src/theme_hud_papyrus.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await CoreDb.instance.init();
  runApp(const AlShefaApp());
}

class AlShefaApp extends StatelessWidget {
  const AlShefaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Al-Shefa Physiotherapy Center',
      debugShowCheckedModeBanner: false,
      theme: buildHudPapyrusTheme(),
      home: const AppEngine(),
    );
  }
}
