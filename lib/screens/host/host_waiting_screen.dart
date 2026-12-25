import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../config/app_colors.dart';
import '../../models/session_info.dart';
import '../../services/local_address.dart';
import '../../services/settings_service.dart';
import '../../signaling/signaling_server.dart';
import '../../state/call_controller.dart';
import '../call/call_screen.dart';
import '../home/how_to_use_screen.dart';

enum _HostStage { loading, waiting, permissionDenied, error }

/// Screen 2: Waiting for Connection (host).
///
/// Asks for the microphone permission, starts the local signaling server,
/// shows the real QR code and session ID, and waits for the other phone to
/// join. When the guest joins, the call screen opens.
class HostWaitingScreen extends StatefulWidget {
  const HostWaitingScreen({super.key});

  @override
  State<HostWaitingScreen> createState() => _HostWaitingScreenState();
}

class _HostWaitingScreenState extends State<HostWaitingScreen>
    with WidgetsBindingObserver {
  _HostStage _stage = _HostStage.loading;
  SessionInfo? _session;
  SignalingServer? _server;
  StreamSubscription<SignalingServerEvent>? _serverEvents;
  bool _speakerDefault = true;
  bool _permanentlyDenied = false;
  bool _handedOff = false;
  String _errorTitle = '';
  String _errorDetail = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final events = _serverEvents;
    _serverEvents = null;
    if (events != null) {
      unawaited(events.cancel());
    }
    final server = _server;
    _server = null;
    if (server != null) {
      unawaited(server.close());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed &&
        _stage == _HostStage.permissionDenied) {
      unawaited(_refreshMicrophonePermission());
    }
  }

  Future<void> _refreshMicrophonePermission() async {
    final status = await Permission.microphone.status;
    if (!mounted) {
      return;
    }
    if (status.isGranted && _stage == _HostStage.permissionDenied) {
      await _start();
    }
  }

  Future<void> _start() async {
    setState(() {
      _stage = _HostStage.loading;
      _handedOff = false;
      _permanentlyDenied = false;
      _errorTitle = '';
      _errorDetail = '';
    });
    final micStatus = await Permission.microphone.request();
    if (!mounted) {
      return;
    }
    if (!micStatus.isGranted) {
      setState(() {
        _stage = _HostStage.permissionDenied;
        _permanentlyDenied =
            micStatus.isPermanentlyDenied || micStatus.isRestricted;
      });
      return;
    }
    try {
      final settings = SettingsService();
      final deviceName = await settings.getDeviceName();
      _speakerDefault = await settings.getSpeakerDefault();
      final ip = await const LocalAddressService().findLocalIpv4();
      final server = SignalingServer(hostIp: ip, localName: deviceName);
      final session = await server.start();
      if (!mounted) {
        await server.close();
        return;
      }
      _server = server;
      _session = session;
      _serverEvents = server.events.listen(_onServerEvent);
      setState(() => _stage = _HostStage.waiting);
    } on LocalAddressException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _HostStage.error;
        _errorTitle = 'No Wi-Fi connection';
        _errorDetail = error.message;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _HostStage.error;
        _errorTitle = 'Could not start the session';
        _errorDetail = 'Check that Wi-Fi or hotspot is on, then try again.';
      });
    }
  }

  Future<void> _allowMicrophone() async {
    final status = await Permission.microphone.request();
    if (!mounted) {
      return;
    }
    if (status.isGranted) {
      await _start();
    } else {
      setState(() {
        _permanentlyDenied =
            status.isPermanentlyDenied || status.isRestricted;
      });
    }
  }

  Future<void> _retry() async {
    final events = _serverEvents;
    _serverEvents = null;
    if (events != null) {
      await events.cancel();
    }
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close();
    }
    _session = null;
    if (mounted) {
      await _start();
    }
  }

  Future<void> _cancel() async {
    final events = _serverEvents;
    _serverEvents = null;
    if (events != null) {
      await events.cancel();
    }
    final server = _server;
    _server = null;
    if (server != null) {
      await server.close();
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _onServerEvent(SignalingServerEvent event) {
    if (!mounted || _handedOff) {
      return;
    }
    switch (event) {
      case GuestJoined(:final name):
        unawaited(_startCall(name));
      case GuestMessageReceived():
      case GuestLeft():
        // Handled by the CallController after the hand-off.
        break;
      case ConnectionRefused(:final code):
        if (code == 'invalid_token') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('A wrong or old QR code was refused.'),
            ),
          );
        }
    }
  }

  /// The guest signed in. Move the signaling link to a CallController and
  /// open the call screen.
  Future<void> _startCall(String guestName) async {
    final server = _server;
    if (server == null || _handedOff) {
      return;
    }
    _handedOff = true;
    final controller = CallController(
      role: CallRole.host,
      peerName: guestName,
      speakerOn: _speakerDefault,
      sendSignal: server.send,
      messages: server.events
          .where((event) => event is GuestMessageReceived)
          .map((event) => (event as GuestMessageReceived).message),
      closed: server.events
          .where((event) => event is GuestLeft)
          .map((_) => 'The other phone ended the call.'),
      closeSignaling: server.close,
    );
    _server = null;
    _session = null;
    final events = _serverEvents;
    _serverEvents = null;
    if (events != null) {
      unawaited(events.cancel());
    }
    if (!mounted) {
      controller.dispose();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CallScreen(controller: controller)),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Waiting for connection')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: switch (_stage) {
            _HostStage.loading => _buildLoading(textTheme),
            _HostStage.permissionDenied => _buildMicDenied(textTheme),
            _HostStage.error => _buildError(textTheme),
            _HostStage.waiting => _buildWaiting(textTheme),
          },
        ),
      ),
    );
  }

  Widget _buildLoading(TextTheme textTheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 20),
          Text(
            'Starting local connection…',
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge?.copyWith(color: AppColors.textDark),
          ),
        ],
      ),
    );
  }

  Widget _buildMicDenied(TextTheme textTheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.mic_off_outlined, size: 64, color: AppColors.textMuted),
          const SizedBox(height: 16),
          Text(
            'Microphone permission is off',
            textAlign: TextAlign.center,
            style: textTheme.titleLarge?.copyWith(
              color: AppColors.textDark,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _permanentlyDenied
                ? 'Open the phone settings for VoiceLink and allow '
                      'Microphone. Then come back to this screen.'
                : 'Microphone access is needed for the voice call.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _permanentlyDenied
                ? () => unawaited(openAppSettings())
                : () => unawaited(_allowMicrophone()),
            child: Text(
              _permanentlyDenied ? 'Open settings' : 'Allow microphone',
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => unawaited(_cancel()),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildError(TextTheme textTheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.wifi_off, size: 64, color: AppColors.textMuted),
          const SizedBox(height: 16),
          Text(
            _errorTitle,
            textAlign: TextAlign.center,
            style: textTheme.titleLarge?.copyWith(
              color: AppColors.textDark,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorDetail,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => unawaited(_retry()),
            child: const Text('Try again'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => unawaited(_cancel()),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildWaiting(TextTheme textTheme) {
    final session = _session!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: QrImageView(
              data: session.toQrPayload(),
              version: QrVersions.auto,
              size: 240,
              backgroundColor: Colors.white,
              errorCorrectionLevel: QrErrorCorrectLevel.M,
              semanticsLabel: 'Connection QR code',
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Session ID: ${session.sessionId}',
          textAlign: TextAlign.center,
          style: textTheme.titleMedium?.copyWith(
            color: AppColors.textDark,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Address: ${session.address}',
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'Waiting for the other phone to scan this QR code…',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _InstructionsCard(textTheme: textTheme),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const HowToUseScreen()),
          ),
          icon: const Icon(Icons.help_outline),
          label: const Text('How to use'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => unawaited(_cancel()),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _InstructionsCard extends StatelessWidget {
  const _InstructionsCard({required this.textTheme});

  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Instructions',
            style: textTheme.titleMedium?.copyWith(
              color: AppColors.textDark,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '1. Connect both phones the same way: to the same Wi-Fi '
            'network, or connect the other phone to this phone\'s hotspot.\n'
            '2. On the other phone, tap Join Connection, then scan this QR '
            'code. Allow camera and microphone access.\n'
            '3. The call starts when the other phone scans the code. Keep '
            'this screen open until then.\n'
            '4. Tap How to use below to choose hotspot or same Wi-Fi and see '
            'all the steps.',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textDark,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
