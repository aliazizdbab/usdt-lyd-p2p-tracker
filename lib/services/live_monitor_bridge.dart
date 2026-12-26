import 'package:flutter/services.dart';

class LiveMonitorBridge {
  LiveMonitorBridge._();

  static const MethodChannel _channel =
      MethodChannel('ly.p2p.usdt_lyd_tracker/monitor');

  static Future<void> start() async {
    try {
      await _channel.invokeMethod<bool>('start');
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (_) {}
  }

  static Future<bool> isRunning() async {
    try {
      return (await _channel.invokeMethod<bool>('isRunning')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> updateNotification({
    required String title,
    required String body,
  }) async {
    try {
      await _channel.invokeMethod<bool>('updateNotification', {
        'title': title,
        'body': body,
      });
    } catch (_) {}
  }

  static Future<void> setKeepScreenOn(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } catch (_) {}
  }
}
