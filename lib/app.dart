import 'package:material_ui/material_ui.dart';

import 'screens/home/home_screen.dart';
import 'theme/app_theme.dart';

/// Root widget of the VoiceLink app.
class OfflineVoiceApp extends StatelessWidget {
  const OfflineVoiceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoiceLink',
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(),
      home: const HomeScreen(),
    );
  }
}
