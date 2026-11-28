import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:stackfood_multivendor/common/widgets/custom_snackbar_widget.dart';
import 'package:stackfood_multivendor/util/dimensions.dart';
import 'package:stackfood_multivendor/util/styles.dart';

class OnlineCallScreen extends StatefulWidget {
  final String orderId;
  final String targetName;
  final String callerRole;
  final bool isIncoming;
  final String? roomId;

  const OnlineCallScreen({
    super.key,
    required this.orderId,
    required this.targetName,
    this.callerRole = 'customer',
    this.isIncoming = false,
    this.roomId,
  });

  @override
  State<OnlineCallScreen> createState() => _OnlineCallScreenState();
}

class _OnlineCallScreenState extends State<OnlineCallScreen> {
  static const String _wsUrl = 'wss://biteboxx-calling-service.onrender.com/ws/webrtc';

  static const Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {
        'urls': 'turn:openrelay.metered.ca:80',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443?transport=tcp',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ],
  };

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  WebSocket? _webSocket;
  StreamSubscription? _wsSubscription;

  String _statusText = 'Ringing';
  bool _isMuted = false;
  bool _isSpeakerOn = false;
  bool _callAccepted = false;
  bool _isDisposed = false;
  bool _offerSent = false;
  bool _remoteDescriptionSet = false;
  final List<RTCIceCandidate> _pendingCandidates = [];

  Timer? _durationTimer;
  int _elapsedSeconds = 0;

  String get _effectiveRoomId =>
      (widget.roomId != null && widget.roomId!.isNotEmpty)
          ? widget.roomId!
          : 'order_${widget.orderId}';

  @override
  void initState() {
    super.initState();
    _callAccepted = !widget.isIncoming;
    if (!widget.isIncoming) {
      _startCallFlow();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _durationTimer?.cancel();
    _cleanupResources();
    super.dispose();
  }

  Future<void> _startCallFlow() async {
    final micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) {
      if (mounted) {
        showCustomSnackBar('Microphone permission is required for online calling');
        Navigator.of(context).pop();
      }
      return;
    }

    await _initWebRTC();
    await _connectWebSocket();
  }

  Future<void> _acceptIncomingCall() async {
    if (_callAccepted) return;
    setState(() {
      _callAccepted = true;
      _statusText = 'Connecting';
    });
    await _startCallFlow();
  }

  Future<void> _declineIncomingCall() async {
    _sendSignalingMessage({
      'type': 'decline',
      'roomId': _effectiveRoomId,
      'orderId': widget.orderId,
      'role': widget.callerRole,
    });
    await _endCall(popImmediately: true);
  }

  Future<void> _initWebRTC() async {
    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': false,
      });

      _peerConnection = await createPeerConnection(_iceServers);

      for (final track in _localStream!.getAudioTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }

      await Helper.setSpeakerphoneOn(_isSpeakerOn);

      _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
        if (candidate.candidate == null) return;
        _sendSignalingMessage({
          'type': 'ice-candidate',
          'roomId': _effectiveRoomId,
          'orderId': widget.orderId,
          'payload': {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        });
      };

      _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
        if (_isDisposed || !mounted) return;
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnecting) {
          setState(() => _statusText = 'Connecting');
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _onConnected();
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _endCall();
        }
      };

      _peerConnection!.onIceConnectionState = (RTCIceConnectionState state) {
        if (_isDisposed || !mounted) return;
        if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
            state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
          _onConnected();
        } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed ||
            state == RTCIceConnectionState.RTCIceConnectionStateClosed) {
          _endCall();
        }
      };
    } catch (e) {
      if (kDebugMode) {
        print('[OnlineCallScreen] WebRTC init error: $e');
      }
      if (mounted) {
        showCustomSnackBar('Unable to initialize audio call');
        _endCall(popImmediately: true);
      }
    }
  }

  Future<void> _connectWebSocket() async {
    try {
      _webSocket = await WebSocket.connect(_wsUrl).timeout(const Duration(seconds: 45));
      if (_isDisposed) {
        await _webSocket?.close();
        return;
      }

      _sendSignalingMessage({
        'type': 'join',
        'roomId': _effectiveRoomId,
        'orderId': widget.orderId,
        'role': widget.callerRole,
      });

      _wsSubscription = _webSocket!.listen(
        (dynamic raw) {
          if (_isDisposed) return;
          try {
            final Map<String, dynamic> data = jsonDecode(raw as String);
            _handleSignalingMessage(data);
          } catch (e) {
            if (kDebugMode) {
              print('[OnlineCallScreen] Signaling parse error: $e');
            }
          }
        },
        onError: (Object error) {
          if (kDebugMode) {
            print('[OnlineCallScreen] WebSocket error: $error');
          }
          if (!_isDisposed && mounted) {
            _endCall();
          }
        },
        onDone: () {
          if (!_isDisposed && mounted && _statusText != 'Ended') {
            _endCall();
          }
        },
      );
    } catch (e) {
      if (kDebugMode) {
        print('[OnlineCallScreen] WebSocket connect error: $e');
      }
      if (!_isDisposed && mounted) {
        showCustomSnackBar('Call server unavailable. Please try again.');
        _endCall(popImmediately: true);
      }
    }
  }

  Future<void> _handleSignalingMessage(Map<String, dynamic> data) async {
    final String? type = data['type']?.toString();

    switch (type) {
      case 'ready_to_call':
      case 'peer_joined':
      case 'ready':
        if (mounted && _statusText == 'Ringing') {
          setState(() => _statusText = 'Connecting');
        }
        if (!widget.isIncoming && !_offerSent) {
          await _createAndSendOffer();
        }
        break;

      case 'offer':
        final dynamic offerPayload = data['payload'] ?? data['offer'] ?? data;
        final String? sdp = (offerPayload is Map ? offerPayload['sdp']?.toString() : null) ?? data['sdp']?.toString();
        if (sdp == null || _peerConnection == null) return;
        final fromRole = data['fromRole']?.toString() ?? '';
        if (_peerConnection!.signalingState == RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
          if (widget.callerRole.compareTo(fromRole) < 0) return;
          await _peerConnection!.setLocalDescription(RTCSessionDescription('', 'rollback'));
        }
        if (mounted) {
          setState(() => _statusText = 'Connecting');
        }
        await _peerConnection!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();

        final RTCSessionDescription answer = await _peerConnection!.createAnswer();
        await _peerConnection!.setLocalDescription(answer);
        _sendSignalingMessage({
          'type': 'answer',
          'roomId': _effectiveRoomId,
          'orderId': widget.orderId,
          'payload': {'sdp': answer.sdp, 'type': 'answer'},
          'sdp': answer.sdp,
        });
        break;

      case 'answer':
        final dynamic answerPayload = data['payload'] ?? data['answer'] ?? data;
        final String? sdp = (answerPayload is Map ? answerPayload['sdp']?.toString() : null) ?? data['sdp']?.toString();
        if (sdp == null || _peerConnection == null) return;
        await _peerConnection!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();
        break;

      case 'ice-candidate':
      case 'candidate':
      case 'ice_candidate':
        final dynamic candidatePayload = data['payload'] ?? data['candidate'];
        if (candidatePayload is Map<String, dynamic>) {
          final String? candStr = candidatePayload['candidate']?.toString();
          final String? sdpMid = candidatePayload['sdpMid']?.toString();
          final int? sdpMLineIndex = candidatePayload['sdpMLineIndex'] is int
              ? candidatePayload['sdpMLineIndex'] as int
              : int.tryParse(candidatePayload['sdpMLineIndex']?.toString() ?? '');
          if (candStr != null) {
            final candidate = RTCIceCandidate(candStr, sdpMid, sdpMLineIndex);
            if (_remoteDescriptionSet && _peerConnection != null) {
              await _peerConnection!.addCandidate(candidate);
            } else {
              _pendingCandidates.add(candidate);
            }
          }
        }
        break;

      case 'hangup':
      case 'peer_disconnected':
      case 'end':
      case 'call_ended':
      case 'decline':
        await _endCall();
        break;
    }
  }

  Future<void> _createAndSendOffer() async {
    if (_peerConnection == null || _offerSent) return;
    _offerSent = true;
    try {
      final RTCSessionDescription offer = await _peerConnection!.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': false,
      });
      await _peerConnection!.setLocalDescription(offer);
      _sendSignalingMessage({
        'type': 'offer',
        'roomId': _effectiveRoomId,
        'orderId': widget.orderId,
        'payload': {'sdp': offer.sdp, 'type': 'offer'},
        'sdp': offer.sdp,
      });
    } catch (e) {
      if (kDebugMode) {
        print('[OnlineCallScreen] Create offer error: $e');
      }
    }
  }

  Future<void> _flushPendingCandidates() async {
    if (_peerConnection == null) return;
    for (final candidate in _pendingCandidates) {
      await _peerConnection!.addCandidate(candidate);
    }
    _pendingCandidates.clear();
  }

  void _sendSignalingMessage(Map<String, dynamic> payload) {
    if (_webSocket != null && _webSocket!.readyState == WebSocket.open) {
      _webSocket!.add(jsonEncode(payload));
    }
  }

  void _onConnected() {
    if (_statusText == 'Connected') return;
    setState(() => _statusText = 'Connected');
    _durationTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isDisposed && mounted) {
        setState(() => _elapsedSeconds++);
      }
    });
  }

  void _toggleMute() {
    if (_localStream == null) return;
    final nextMuted = !_isMuted;
    for (final track in _localStream!.getAudioTracks()) {
      track.enabled = !nextMuted;
    }
    setState(() => _isMuted = nextMuted);
  }

  Future<void> _toggleSpeaker() async {
    final nextSpeaker = !_isSpeakerOn;
    await Helper.setSpeakerphoneOn(nextSpeaker);
    if (mounted) {
      setState(() => _isSpeakerOn = nextSpeaker);
    }
  }

  Future<void> _hangup() async {
    _sendSignalingMessage({
      'type': 'hangup',
      'roomId': _effectiveRoomId,
      'orderId': widget.orderId,
      'role': widget.callerRole,
    });
    await _endCall(popImmediately: true);
  }

  Future<void> _endCall({bool popImmediately = false}) async {
    _durationTimer?.cancel();
    if (mounted && _statusText != 'Ended') {
      setState(() => _statusText = 'Ended');
    }
    await _cleanupResources();
    if (mounted) {
      if (!popImmediately) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _cleanupResources() async {
    await _wsSubscription?.cancel();
    _wsSubscription = null;

    if (_webSocket != null) {
      try {
        await _webSocket!.close();
      } catch (_) {}
      _webSocket = null;
    }

    if (_localStream != null) {
      for (final track in _localStream!.getTracks()) {
        try {
          await track.stop();
        } catch (_) {}
      }
      try {
        await _localStream!.dispose();
      } catch (_) {}
      _localStream = null;
    }

    if (_peerConnection != null) {
      try {
        await _peerConnection!.close();
      } catch (_) {}
      try {
        await _peerConnection!.dispose();
      } catch (_) {}
      _peerConnection = null;
    }
  }

  String _formatDuration(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final bool showIncomingActions = widget.isIncoming && !_callAccepted;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _hangup();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF101820),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Dimensions.paddingSizeLarge,
              vertical: Dimensions.paddingSizeExtraLarge,
            ),
            child: Column(
              children: [
                // Top privacy badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline, color: Colors.greenAccent, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        'Online Encrypted Audio • Order #${widget.orderId}',
                        style: robotoMedium.copyWith(
                          color: Colors.greenAccent,
                          fontSize: Dimensions.fontSizeSmall,
                        ),
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                // Avatar & Caller Info
                CircleAvatar(
                  radius: 52,
                  backgroundColor: Theme.of(context).primaryColor.withValues(alpha: 0.2),
                  child: Icon(
                    Icons.person,
                    size: 54,
                    color: Theme.of(context).primaryColor,
                  ),
                ),
                const SizedBox(height: Dimensions.paddingSizeLarge),
                Text(
                  widget.targetName,
                  textAlign: TextAlign.center,
                  style: robotoBold.copyWith(
                    color: Colors.white,
                    fontSize: 24,
                  ),
                ),
                const SizedBox(height: Dimensions.paddingSizeSmall),
                Text(
                  _statusText == 'Connected'
                      ? '$_statusText • ${_formatDuration(_elapsedSeconds)}'
                      : _statusText,
                  style: robotoMedium.copyWith(
                    color: _statusText == 'Connected'
                        ? Colors.greenAccent
                        : Colors.white70,
                    fontSize: Dimensions.fontSizeLarge,
                  ),
                ),

                const Spacer(),

                if (showIncomingActions)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _CallActionButton(
                        icon: Icons.call_end,
                        label: 'Decline',
                        backgroundColor: Colors.redAccent,
                        onTap: _declineIncomingCall,
                      ),
                      _CallActionButton(
                        icon: Icons.call,
                        label: 'Accept',
                        backgroundColor: Colors.green,
                        onTap: _acceptIncomingCall,
                      ),
                    ],
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _CallActionButton(
                        icon: _isMuted ? Icons.mic_off : Icons.mic,
                        label: _isMuted ? 'Unmute' : 'Mute',
                        backgroundColor: _isMuted ? Colors.white24 : Colors.white12,
                        onTap: _toggleMute,
                      ),
                      _CallActionButton(
                        icon: Icons.call_end,
                        label: 'End',
                        backgroundColor: Colors.redAccent,
                        iconSize: 30,
                        buttonSize: 68,
                        onTap: _hangup,
                      ),
                      _CallActionButton(
                        icon: _isSpeakerOn ? Icons.volume_up : Icons.volume_down,
                        label: 'Speaker',
                        backgroundColor: _isSpeakerOn ? Colors.white24 : Colors.white12,
                        onTap: _toggleSpeaker,
                      ),
                    ],
                  ),
                const SizedBox(height: Dimensions.paddingSizeLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CallActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final VoidCallback onTap;
  final double buttonSize;
  final double iconSize;

  const _CallActionButton({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.onTap,
    this.buttonSize = 58,
    this.iconSize = 26,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(buttonSize / 2),
          child: Container(
            width: buttonSize,
            height: buttonSize,
            decoration: BoxDecoration(
              color: backgroundColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: iconSize),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: robotoRegular.copyWith(
            color: Colors.white70,
            fontSize: Dimensions.fontSizeSmall,
          ),
        ),
      ],
    );
  }
}
