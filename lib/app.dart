import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/home/home_screen.dart';
import 'services/activation_revalidator.dart';
import 'services/share_music_activation.dart';
import 'services/update_service.dart';
import 'theme/app_theme.dart';
import 'widgets/update_required_dialog.dart';

/// Root widget of the VoiceLink app.
///
/// It also runs two background checks:
/// - Share Music key revalidation (about every 7 days, when online).
/// - Update check. When a newer version is on GitHub Releases, a mandatory
///   update dialog covers the app and cannot be closed.
class OfflineVoiceApp extends StatefulWidget {
  const OfflineVoiceApp({
    super.key,
    this.updateService = const UpdateService(),
    this.shareMusicActivation,
  });

  /// Optional injection for tests.
  final UpdateService updateService;

  /// Optional injection for tests.
  final ShareMusicActivation? shareMusicActivation;

  @override
  State<OfflineVoiceApp> createState() => _OfflineVoiceAppState();
}

class _OfflineVoiceAppState extends State<OfflineVoiceApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final ActivationRevalidator _revalidator = ActivationRevalidator(
    activation: widget.shareMusicActivation,
  );

  bool _checkingUpdate = false;
  bool _updateDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _revalidator.start();
    unawaited(_checkForUpdate());
  }

  @override
  void dispose() {
    _revalidator.stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkForUpdate());
    }
  }

  Future<void> _checkForUpdate() async {
    if (_checkingUpdate || _updateDialogOpen) {
      return;
    }
    _checkingUpdate = true;
    UpdateInfo? info;
    try {
      info = await widget.updateService.checkForUpdate();
    } finally {
      _checkingUpdate = false;
    }
    if (!mounted || info == null || _updateDialogOpen) {
      return;
    }
    _updateDialogOpen = true;
    // Let the current frame finish, then show the dialog on the root
    // navigator so it sits above every screen and dialog.
    await Future<void>.delayed(Duration.zero);
    if (!mounted) {
      _updateDialogOpen = false;
      return;
    }
    final navigatorContext = _navigatorKey.currentContext;
    if (!mounted || navigatorContext == null || !navigatorContext.mounted) {
      _updateDialogOpen = false;
      return;
    }
    await showGeneralDialog<void>(
      context: navigatorContext,
      barrierDismissible: false,
      barrierLabel: UpdateRequiredDialog.title,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (context, animation, secondaryAnimation) =>
          const UpdateRequiredDialog(),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _updateDialogOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoiceLink',
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(),
      home: const HomeScreen(),
    );
  }
}
