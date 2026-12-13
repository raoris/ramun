// ignore_for_file: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'hardware_system.dart';
import 'src/app_screens.dart';
import 'src/core_db.dart';
import 'src/stark_hud_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.edgeToEdge,
  );
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  ));
  final hardware = HardwareSystem();
  await hardware.getCameraLocation();
  await hardware.manageSystemNavigation();
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await CoreDb.instance.init();
  runApp(const AlShefaStarkApp());
}

class AlShefaStarkApp extends StatelessWidget {
  const AlShefaStarkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Al-Shefa Physiotherapy Center',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: StarkColors.bgTop,
        colorScheme: const ColorScheme.dark(primary: StarkColors.cyan, secondary: StarkColors.gold, surface: StarkColors.panel, error: StarkColors.danger),
        useMaterial3: true,
      ),
      home: const AppScreens(),
    );
  }
}
