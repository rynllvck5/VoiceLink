import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../config/app_colors.dart';
import '../../models/session_info.dart';
import '../../services/settings_service.dart';
import '../../signaling/signaling_client.dart';
import '../../state/call_controller.dart';
import '../call/call_screen.dart';

enum _ScanStage {
  permission,
  denied,
  scanning,
  connecting,
  micDenied,
  error,
}

/// Screen: Join Connection (QR scanner).
///
/// Asks for the camera and microphone permissions, scans the host QR code,
/// connects to the host's local signaling server and opens the call screen.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen>
    with WidgetsBindingObserver {
  final MobileScannerController _scanner = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );

  _ScanStage _stage = _ScanStage.permission;
  bool _permanentlyDenied = false;
  bool _micPermanentlyDenied = false;
  String _errorMessage = '';
  SignalingClient? _client;
  SessionInfo? _pendingSession;
  bool _handlingScan = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_ensureCameraPermission());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final client = _client;
    _client = null;
    if (client != null) {
      unawaited(client.close());
    }
    unawaited(_scanner.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      if (_stage == _ScanStage.denied) {
        unawaited(_refreshPermission());
      } else if (_stage == _ScanStage.scanning) {
        unawaited(_startScanner());
      } else if (_stage == _ScanStage.micDenied) {
        unawaited(_refreshMicrophonePermission());
      }
    } else if (lifecycle == AppLifecycleState.paused) {
      if (_stage == _ScanStage.scanning) {
        unawaited(_scanner.stop());
      }
    }
  }

  Future<void> _startScanner() async {
    try {
      await _scanner.start();
    } on Object {
      // The scanner widget starts the camera itself when it is shown.
    }
  }

  Future<void> _ensureCameraPermission() async {
    final status = await Permission.camera.request();
    if (!mounted) {
      return;
    }
    if (status.isGranted) {
      setState(() {
        _stage = _ScanStage.scanning;
        _permanentlyDenied = false;
      });
    } else {
      setState(() {
        _stage = _ScanStage.denied;
        _permanentlyDenied =
            status.isPermanentlyDenied || status.isRestricted;
      });
    }
  }

  Future<void> _refreshPermission() async {
    final status = await Permission.camera.status;
    if (!mounted) {
      return;
    }
    if (status.isGranted && _stage == _ScanStage.denied) {
      setState(() {
        _stage = _ScanStage.scanning;
        _permanentlyDenied = false;
        _errorMessage = '';
        _handlingScan = false;
      });
    }
  }

  Future<void> _refreshMicrophonePermission() async {
    final status = await Permission.microphone.status;
    if (!mounted) {
      return;
    }
    if (status.isGranted && _stage == _ScanStage.micDenied) {
      final info = _pendingSession;
      if (info != null) {
        await _connectAfterPermissions(info);
      }
    }
  }

  Future<void> _requestMicrophoneAgain() async {
    final status = await Permission.microphone.request();
    if (!mounted) {
      return;
    }
    if (status.isGranted) {
      final info = _pendingSession;
      if (info != null) {
        await _connectAfterPermissions(info);
      }
    } else {
      setState(() {
        _micPermanentlyDenied =
            status.isPermanentlyDenied || status.isRestricted;
      });
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _scanner.toggleTorch();
    } on Object {
      // Torch is not available on this device.
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handlingScan || _stage != _ScanStage.scanning) {
      return;
    }
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) {
        continue;
      }
      final info = SessionInfo.tryParse(raw);
      if (info != null) {
        _handlingScan = true;
        unawaited(_connectToHost(info));
        return;
      }
    }
  }

  Future<void> _connectToHost(SessionInfo info) async {
    setState(() {
      _stage = _ScanStage.connecting;
      _errorMessage = '';
    });
    try {
      await _scanner.stop();
    } on Object {
      // The camera is already stopped.
    }
    final micStatus = await Permission.microphone.request();
    if (!mounted) {
      return;
    }
    if (!micStatus.isGranted) {
      _pendingSession = info;
      setState(() {
        _stage = _ScanStage.micDenied;
        _micPermanentlyDenied =
            micStatus.isPermanentlyDenied || micStatus.isRestricted;
      });
      return;
    }
    await _connectAfterPermissions(info);
  }

  Future<void> _connectAfterPermissions(SessionInfo info) async {
    _pendingSession = null;
    if (mounted) {
      setState(() {
        _stage = _ScanStage.connecting;
        _errorMessage = '';
      });
    }
    final settings = SettingsService();
    final deviceName = await settings.getDeviceName();
    final speakerOn = await settings.getSpeakerDefault();
    if (!mounted) {
      _handlingScan = false;
      return;
    }
    final client = SignalingClient(info: info, localName: deviceName);
    final controller = CallController(
      role: CallRole.guest,
      peerName: 'Other phone',
      speakerOn: speakerOn,
      sendSignal: client.send,
      messages: client.events
          .where((event) => event is SignalingClientMessage)
          .map((event) => (event as SignalingClientMessage).message),
      closed: client.events
          .where((event) => event is SignalingClientClosed)
          .map((event) => (event as SignalingClientClosed).reason),
      closeSignaling: () => client.close(reason: 'ended'),
    );
    _client = client;
    try {
      await client.connect();
    } on SignalingClientException catch (error) {
      controller.dispose();
      _resetClient();
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _ScanStage.error;
        _errorMessage = error.message;
        _handlingScan = false;
      });
      return;
    } on Object {
      controller.dispose();
      _resetClient();
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _ScanStage.error;
        _errorMessage =
            'Could not connect to the other phone. Scan the QR code again.';
        _handlingScan = false;
      });
      return;
    }
    if (!mounted) {
      controller.dispose();
      _resetClient();
      return;
    }
    if (client.isClosed) {
      controller.dispose();
      _resetClient();
      setState(() {
        _stage = _ScanStage.error;
        _errorMessage = 'The connection ended. Scan the QR code again.';
        _handlingScan = false;
      });
      return;
    }
    controller.peerName = client.hostName;
    _client = null;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => CallScreen(controller: controller)),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _resetClient() {
    final client = _client;
    _client = null;
    if (client != null) {
      unawaited(client.close());
    }
  }

  Future<void> _scanAgain() async {
    _resetClient();
    setState(() {
      _stage = _ScanStage.scanning;
      _errorMessage = '';
      _pendingSession = null;
      _handlingScan = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR code')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: switch (_stage) {
            _ScanStage.permission => _buildPermission(textTheme),
            _ScanStage.denied => _buildDenied(textTheme),
            _ScanStage.scanning => _buildScanner(textTheme),
            _ScanStage.connecting => _buildConnecting(textTheme),
            _ScanStage.micDenied => _buildMicDenied(textTheme),
            _ScanStage.error => _buildError(textTheme),
          },
        ),
      ),
    );
  }

  Widget _buildPermission(TextTheme textTheme) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(
          child: SizedBox(
            width: 48,
            height: 48,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Camera permission',
          textAlign: TextAlign.center,
          style: textTheme.titleLarge?.copyWith(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Allow camera access to scan the QR code.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 28),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _buildDenied(TextTheme textTheme) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.no_photography_outlined,
          size: 64,
          color: AppColors.textMuted,
        ),
        const SizedBox(height: 16),
        Text(
          'Camera permission is off',
          textAlign: TextAlign.center,
          style: textTheme.titleLarge?.copyWith(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _permanentlyDenied
              ? 'Open the phone settings for VoiceLink and allow Camera. '
                    'Then come back to this screen.'
              : 'Camera access is needed to scan the QR code on the other '
                    'phone.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _permanentlyDenied
              ? () => unawaited(openAppSettings())
              : () => unawaited(_ensureCameraPermission()),
          child: Text(_permanentlyDenied ? 'Open settings' : 'Allow camera'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _buildScanner(TextTheme textTheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 300,
                    maxHeight: 300,
                  ),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: AppColors.primary,
                          width: 3,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(21),
                        child: MobileScanner(
                          controller: _scanner,
                          onDetect: _onDetect,
                          errorBuilder: (context, error) =>
                              const _ScannerError(),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Only a VoiceLink QR code works.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
        Text(
          'Point at the QR code on the other phone.',
          textAlign: TextAlign.center,
          style: textTheme.bodyLarge?.copyWith(color: AppColors.textDark),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ValueListenableBuilder<MobileScannerState>(
                valueListenable: _scanner,
                builder: (context, state, _) {
                  final torchAvailable =
                      state.isRunning &&
                      state.torchState != TorchState.unavailable;
                  final torchOn =
                      state.torchState == TorchState.on ||
                      state.torchState == TorchState.auto;
                  return OutlinedButton.icon(
                    onPressed: torchAvailable
                        ? () => unawaited(_toggleTorch())
                        : null,
                    icon: Icon(
                      torchOn ? Icons.flashlight_on : Icons.flashlight_off,
                    ),
                    label: Text(torchOn ? 'Torch on' : 'Torch'),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildConnecting(TextTheme textTheme) {
    return _buildInfo(
      textTheme,
      busy: true,
      title: 'Connecting…',
      detail: 'Talking to the other phone. Keep both phones close.',
      buttons: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _buildMicDenied(TextTheme textTheme) {
    return _buildInfo(
      textTheme,
      busy: false,
      title: 'Microphone permission is off',
      detail: _micPermanentlyDenied
          ? 'Open the phone settings for VoiceLink and allow Microphone. '
                'Then come back to this screen.'
          : 'Microphone access is needed for the voice call.',
      buttons: [
        FilledButton(
          onPressed: _micPermanentlyDenied
              ? () => unawaited(openAppSettings())
              : () => unawaited(_requestMicrophoneAgain()),
          child: Text(
            _micPermanentlyDenied ? 'Open settings' : 'Allow microphone',
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _buildError(TextTheme textTheme) {
    return _buildInfo(
      textTheme,
      busy: false,
      title: 'Not connected',
      detail: _errorMessage,
      buttons: [
        FilledButton(
          onPressed: () => unawaited(_scanAgain()),
          child: const Text('Scan again'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  Widget _buildInfo(
    TextTheme textTheme, {
    required bool busy,
    required String title,
    required String detail,
    required List<Widget> buttons,
  }) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (busy)
          const Center(
            child: SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
          )
        else
          const Icon(Icons.link_off, size: 64, color: AppColors.textMuted),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: textTheme.titleLarge?.copyWith(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 28),
        ...buttons,
      ],
    );
  }
}

class _ScannerError extends StatelessWidget {
  const _ScannerError();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF0B1118),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videocam_off_outlined, size: 48, color: Colors.white54),
            SizedBox(height: 8),
            Text(
              'Camera is not available',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
