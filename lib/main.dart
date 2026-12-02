import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/router/app_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

void main() {
  runApp(const NexusApp());
}

/// Root application widget for Nexus Service Marketing System (Apple Light Bento UI).
class NexusApp extends StatelessWidget {
  const NexusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Nexus',
      debugShowCheckedModeBanner: false,
      theme: buildNexusLightTheme(),
      themeMode: ThemeMode.light,
      routerConfig: appRouter,
    );
  }
}
