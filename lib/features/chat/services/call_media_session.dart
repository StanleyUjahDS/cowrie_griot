import 'dart:async';

import 'package:zego_express_engine/zego_express_engine.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'realtime_call_service.dart';

/// Engine lifetime belongs to the app's call controller, never a route.
class CallMediaSession {
  static const _engineChannel = MethodChannel(
    'plugins.zego.im/zego_express_engine',
  );
  static const _screenShareChannel = MethodChannel('griot/screen_share');
  bool created = false;
  String? roomId;
  Future<void>? _closing;
  int _lifecycleGeneration = 0;
  final Set<String> streams = {};
  bool screenSharing = false;
  // Native capture can be active briefly before the publisher source switch
  // succeeds. Keep this separate from `screenSharing` so failed starts are
  // still stopped and cannot leave the privacy indicator/capture service on.
  bool _captureStarted = false;

  Future<void> create(RealtimeCallSession session) async {
    if (created) return;
    if (session.appId == 0) {
      throw StateError('Realtime calling is not configured.');
    }
    await ZegoExpressEngine.createEngineWithProfile(
      ZegoEngineProfile(
        session.appId,
        // Campfires are one-to-many rooms: listeners should receive streams,
        // while only hosts/speakers publish. Keep ordinary calls on the
        // chatroom profile.
        session.contextType == 'space'
            ? ZegoScenario.Broadcast
            : ZegoScenario.HighQualityChatroom,
      ),
    );
    created = true;
  }

  Future<void> join(RealtimeCallSession session) async {
    roomId = session.roomId;
    final config = ZegoRoomConfig.defaultConfig()
      ..token = session.token
      ..isUserStatusNotify = true;
    final result = await ZegoExpressEngine.instance.loginRoom(
      session.roomId,
      ZegoUser(session.userId, session.userId),
      config: config,
    );
    if (result.errorCode != 0) {
      throw StateError('Unable to join call (code ${result.errorCode}).');
    }
  }

  Future<String> publish(String userId) async {
    final streamId = 'griot-$userId-${DateTime.now().millisecondsSinceEpoch}';
    // Keep the sender at the SDK's normal full capture level.  A reduced
    // capture level is otherwise carried into Campfires and makes the host
    // sound quiet even when listeners select loudspeaker.
    await ZegoExpressEngine.instance.setCaptureVolume(100);
    await ZegoExpressEngine.instance.startPublishingStream(streamId);
    return streamId;
  }

  /// ReplayKit runs a second ZEGO engine inside the broadcast extension.  It
  /// publishes the stream ID that the host engine has configured in the shared
  /// app group, so the host publisher must be stopped first on iOS.  Otherwise
  /// the extension can show the native “Broadcasting” indicator while ZEGO
  /// rejects its duplicate publisher and remote users receive no frames.
  Future<void> pausePublisherForSystemShare() async {
    if (!Platform.isIOS || !created) return;
    await ZegoExpressEngine.instance.stopPublishingStream();
  }

  /// Give the ReplayKit extension a moment to finish its publisher teardown
  /// before reclaiming the same stream ID in the host process.
  Future<void> resumePublisherAfterSystemShare(String streamId) async {
    if (!Platform.isIOS || !created) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await ZegoExpressEngine.instance.startPublishingStream(streamId);
  }

  /// Starts ZEGO's native mobile screen-capture source and switches the
  /// existing publisher to it. The native Express plugin requests the
  /// Android MediaProjection/iOS ReplayKit permission when required.
  Future<void> startScreenSharing({bool inApp = false}) async {
    if (screenSharing) return;
    if (!created || _closing != null) {
      throw StateError('The call is no longer active.');
    }
    final generation = _lifecycleGeneration;
    if (Platform.isIOS) {
      await _engineChannel.invokeMethod<void>(
        'setAppGroupIDScreenCaptureSource',
        {'groupID': 'group.com.griotcowrie.griot_cowrie'},
      );
    }
    // The native permission UI is asynchronous. Switching Zego's published
    // sources immediately after requesting capture races Android MediaProjection
    // and iOS ReplayKit, producing a subscribed stream with no video frames.
    final captureStarted = Completer<void>();
    final previousCaptureStart = ZegoExpressEngine.onMobileScreenCaptureStart;
    final previousCaptureError =
        ZegoExpressEngine.onMobileScreenCaptureExceptionOccurred;
    ZegoExpressEngine.onMobileScreenCaptureStart = () {
      previousCaptureStart?.call();
      if (!captureStarted.isCompleted) captureStarted.complete();
    };
    ZegoExpressEngine.onMobileScreenCaptureExceptionOccurred = (error) {
      previousCaptureError?.call(error);
      if (!captureStarted.isCompleted) {
        captureStarted.completeError(
          StateError('Screen capture failed (code ${error.index}).'),
        );
      }
    };
    try {
      await _engineChannel.invokeMethod<void>(
        'startCaptureScreenCaptureSource',
        {
          // false requests system-wide capture on iOS (ReplayKit) and
          // MediaProjection capture on Android. The native permission prompt
          // is shown by ZEGO.
          'inApp': inApp,
          'config': {
            'captureVideo': true,
            'captureAudio': true,
            'applicationVolume': 100,
            'microphoneVolume': 100,
            'orientation': ZegoScreenCaptureOrientation.Auto.index,
            'audioDeviceMode': ZegoScreenCaptureAudioDeviceMode.None.index,
            'audioParam': null,
            'cropRect': null,
            'muteExtensMicrophone': false,
          },
        },
      );
      await captureStarted.future.timeout(const Duration(seconds: 20));
      // The native source is live as soon as the callback resolves. Mark it
      // before checking lifecycle state so a call ending at this exact point
      // still reaches the native stop path.
      _captureStarted = true;
      if (!created || _closing != null || generation != _lifecycleGeneration) {
        await _stopNativeCapture();
        await _stopReplayKitBroadcast();
        throw StateError('The call ended while screen sharing was starting.');
      }
    } finally {
      ZegoExpressEngine.onMobileScreenCaptureStart = previousCaptureStart;
      ZegoExpressEngine.onMobileScreenCaptureExceptionOccurred =
          previousCaptureError;
    }

    // ZEGO requires the audio source to be switched after capture has really
    // started. Doing it earlier is rejected on some devices and silently
    // leaves the remote screen stream empty.
    final audioSourceResult = await ZegoExpressEngine.instance.setAudioSource(
      ZegoAudioSourceType.ScreenCapture,
    );
    if (!created || _closing != null || generation != _lifecycleGeneration) {
      await _stopNativeCapture();
      await _stopReplayKitBroadcast();
      throw StateError('The call ended while screen sharing was starting.');
    }
    if (audioSourceResult != 0) {
      await _stopNativeCapture();
      throw StateError(
        'Unable to enable shared-screen audio (code $audioSourceResult).',
      );
    }
    final result = await ZegoExpressEngine.instance.setVideoSource(
      ZegoVideoSourceType.ScreenCapture,
    );
    if (result != 0) {
      await _stopNativeCapture();
      await _stopReplayKitBroadcast();
      throw StateError(
        'Unable to switch the call to screen sharing (code $result).',
      );
    }
    if (!created || _closing != null || generation != _lifecycleGeneration) {
      await stopScreenSharing();
      throw StateError('The call ended while screen sharing was starting.');
    }
    screenSharing = true;
  }

  Future<void> stopScreenSharing() async {
    if (!screenSharing && !_captureStarted) {
      // A permission denial or native capture error can happen after the
      // audio source has already been switched. Always restore microphone
      // audio so the call does not become silent after a failed attempt.
      await ZegoExpressEngine.instance.setAudioSource(
        ZegoAudioSourceType.Microphone,
      );
      await _stopReplayKitBroadcast();
      return;
    }
    if (screenSharing) {
      try {
        await ZegoExpressEngine.instance.setVideoSource(
          ZegoVideoSourceType.Camera,
        );
      } finally {
        await _stopNativeCapture();
      }
    } else {
      await _stopNativeCapture();
    }
    await ZegoExpressEngine.instance.setAudioSource(
      ZegoAudioSourceType.Microphone,
    );
    await _stopReplayKitBroadcast();
    screenSharing = false;
  }

  Future<void> _stopReplayKitBroadcast() async {
    // Android has no handler for this channel; iOS uses it to signal the
    // separate ReplayKit extension. Keep it best-effort so a missing native
    // bridge never prevents the media source from being restored.
    // The extension runs in another process. A single Darwin notification can
    // be missed while it is starting or stopping, so repeat this idempotent
    // request briefly during teardown.
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _screenShareChannel.invokeMethod<void>('stopReplayKitBroadcast');
      } catch (_) {}
      if (attempt < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
    }
  }

  Future<void> _stopNativeCapture() async {
    try {
      // ReplayKit may already be broadcasting even when the host callback was
      // delayed. The native stop operation is safe and idempotent.
      await _engineChannel.invokeMethod<void>('stopCaptureScreenCaptureSource');
    } finally {
      _captureStarted = false;
    }
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    _lifecycleGeneration++;
    // Always signal ReplayKit, even if the call ended while the engine was
    // still being created or the permission picker was on screen.
    await _stopReplayKitBroadcast();
    if (!created) return;
    ZegoExpressEngine.onRoomStreamUpdate = null;
    ZegoExpressEngine.onPublisherStateUpdate = null;
    ZegoExpressEngine.onPlayerStateUpdate = null;
    ZegoExpressEngine.onAudioRouteChange = null;
    for (final stream in streams.toList()) {
      try {
        await ZegoExpressEngine.instance.stopPlayingStream(stream);
      } catch (_) {}
    }
    streams.clear();
    try {
      await stopScreenSharing();
    } catch (_) {}
    try {
      await ZegoExpressEngine.instance.stopPreview();
    } catch (_) {}
    try {
      await ZegoExpressEngine.instance.stopPublishingStream();
    } catch (_) {}
    if (roomId != null) {
      try {
        await ZegoExpressEngine.instance.logoutRoom(roomId!);
      } catch (_) {}
    }
    try {
      await ZegoExpressEngine.destroyEngine();
    } finally {
      created = false;
    }
  }
}
