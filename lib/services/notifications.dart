import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/habit.dart';

class Notifications {
  Notifications(this.prefs);
  final SharedPreferences prefs;
  static const _native = MethodChannel('habit_rhythm/reminders');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get canReceivePush => supported;

  Future<void> synchronize(List<Habit> habits, String scope) async {
    if (!supported) return;
    await _native.invokeMethod<void>('sync', [
      for (final habit in habits)
        if (habit.reminderMinute != null)
          {
            'id': '$scope:${habit.id}',
            'title': habit.title,
            'minute': habit.reminderMinute,
          },
    ]);
  }

  Future<void> requestLocal() async {
    if (supported) await _native.invokeMethod<void>('permission');
  }

  Future<bool> registerPush() async {
    if (!canReceivePush) return false;
    final service = FirebaseMessaging.instance;
    final permission = await service.requestPermission();
    if (permission.authorizationStatus == AuthorizationStatus.denied) {
      return false;
    }
    final token = await service.getToken();
    if (token == null) return false;
    return prefs.setString('fcm.token', token);
  }
}
