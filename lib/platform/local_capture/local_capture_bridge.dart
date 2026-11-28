/// Android 原生本地短信与通知栏监听桥接层（免 Root）
library;

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class CapturePermissionStatus {
  final bool smsGranted;
  final bool notificationListenerEnabled;

  const CapturePermissionStatus({
    this.smsGranted = false,
    this.notificationListenerEnabled = false,
  });
}

class RawCaptureEvent {
  final String channel; // 'sms' | 'notification'
  final String sender;
  final String body;
  final DateTime timestamp;

  const RawCaptureEvent({
    required this.channel,
    required this.sender,
    required this.body,
    required this.timestamp,
  });

  factory RawCaptureEvent.fromMap(Map<dynamic, dynamic> map) {
    final ts = map['timestamp'];
    final ms = ts is int ? ts : int.tryParse(ts?.toString() ?? '') ?? 0;
    return RawCaptureEvent(
      channel: (map['channel'] ?? 'notification').toString(),
      sender: (map['sender'] ?? '').toString(),
      body: (map['body'] ?? '').toString(),
      timestamp: ms > 0
          ? DateTime.fromMillisecondsSinceEpoch(ms)
          : DateTime.now(),
    );
  }
}

class LocalCaptureBridge {
  static const _methodChannel = MethodChannel('com.example.pickup_app/local_capture');
  static const _eventChannel = EventChannel('com.example.pickup_app/local_capture_events');

  Future<CapturePermissionStatus> getPermissionStatus() async {
    try {
      final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('getPermissionStatus');
      if (raw == null) return const CapturePermissionStatus();
      return CapturePermissionStatus(
        smsGranted: raw['smsGranted'] == true,
        notificationListenerEnabled: raw['notificationListenerEnabled'] == true,
      );
    } catch (e) {
      debugPrint('[LocalCaptureBridge] getPermissionStatus unavailable: $e');
      return const CapturePermissionStatus();
    }
  }

  Future<bool> requestSmsPermission() async {
    try {
      return await _methodChannel.invokeMethod<bool>('requestSmsPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openNotificationListenerSettings() async {
    try {
      return await _methodChannel.invokeMethod<bool>('openNotificationListenerSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setCapturePrefs({
    required bool smsEnabled,
    required bool notifEnabled,
  }) async {
    try {
      await _methodChannel.invokeMethod('setCapturePrefs', {
        'smsEnabled': smsEnabled,
        'notifEnabled': notifEnabled,
      });
    } catch (_) {}
  }

  Future<List<RawCaptureEvent>> drainPendingCaptures() async {
    try {
      final raw = await _methodChannel.invokeMethod<List<dynamic>>('drainPendingCaptures');
      if (raw == null) return const [];
      return [
        for (final item in raw)
          if (item is Map) RawCaptureEvent.fromMap(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<List<RawCaptureEvent>> scanRecentSms({int days = 7}) async {
    try {
      final raw = await _methodChannel.invokeMethod<List<dynamic>>(
        'scanRecentSms',
        {'days': days},
      );
      if (raw == null) return const [];
      return [
        for (final item in raw)
          if (item is Map) RawCaptureEvent.fromMap(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  Stream<RawCaptureEvent> liveEvents() {
    try {
      return _eventChannel.receiveBroadcastStream().map((event) {
        if (event is Map) return RawCaptureEvent.fromMap(event);
        return RawCaptureEvent(
          channel: 'notification',
          sender: '',
          body: '',
          timestamp: DateTime.now(),
        );
      }).where((e) => e.body.isNotEmpty);
    } catch (_) {
      return const Stream.empty();
    }
  }
}
