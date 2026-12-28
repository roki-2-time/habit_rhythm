import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/habit.dart';

abstract class HabitRepository {
  Stream<List<Habit>> watch();
  Future<void> save(Habit habit);
  Future<void> toggle(Habit habit, DateTime date);
  Future<void> delete(String id);
}

class LocalHabitRepository implements HabitRepository {
  LocalHabitRepository(this.preferences);
  final SharedPreferences preferences;
  static const _key = 'demo.habits';

  List<Habit> _read() {
    final raw = preferences.getString(_key);
    if (raw != null) {
      return (jsonDecode(raw) as List)
          .map((entry) => Habit.fromJson(entry as Map<String, dynamic>))
          .toList();
    }
    final now = DateTime.now();
    final yesterday = dayKey(daysAgo(now, 1));
    return [
      Habit(
          id: 'walk',
          title: 'Прогулка 20 минут',
          createdAt: 1,
          completed: {yesterday, dayKey(daysAgo(now, 2))}),
      Habit(
          id: 'read',
          title: 'Прочитать 10 страниц',
          createdAt: 2,
          completed: {dayKey(now), yesterday}),
      Habit(id: 'water', title: 'Выпить стакан воды', createdAt: 3),
    ];
  }

  @override
  Stream<List<Habit>> watch() async* {
    yield _read();
  }

  Future<void> _write(List<Habit> habits) async {
    if (!await preferences.setString(_key, jsonEncode(habits))) {
      throw StateError('Could not save habits');
    }
  }

  @override
  Future<void> save(Habit habit) async {
    final habits = _read();
    final index = habits.indexWhere((item) => item.id == habit.id);
    if (index < 0) {
      habits.add(habit);
    } else {
      habits[index] = habits[index].edit(habit.title, habit.reminderMinute);
    }
    await _write(habits);
  }

  @override
  Future<void> toggle(Habit habit, DateTime date) => _write([
        for (final item in _read())
          item.id == habit.id ? item.toggle(date) : item,
      ]);

  @override
  Future<void> delete(String id) =>
      _write(_read().where((habit) => habit.id != id).toList());
}

class FirestoreHabitRepository implements HabitRepository {
  FirestoreHabitRepository(this.profile);
  final DocumentReference<Map<String, dynamic>> profile;

  CollectionReference<Map<String, dynamic>> get _habits =>
      profile.collection('habits');

  @override
  Stream<List<Habit>> watch() => _habits.orderBy('createdAt').snapshots().map(
        (snapshot) =>
            snapshot.docs.map((doc) => Habit.fromJson(doc.data())).toList(),
      );

  @override
  Future<void> save(Habit habit) {
    final data = habit.toJson()..remove('completed');
    return _habits.doc(habit.id).set(data, SetOptions(merge: true));
  }

  @override
  Future<void> toggle(Habit habit, DateTime date) {
    final day = dayKey(date);
    return _habits.doc(habit.id).update({
      'completed': habit.doneOn(date)
          ? FieldValue.arrayRemove([day])
          : FieldValue.arrayUnion([day]),
    });
  }

  @override
  Future<void> delete(String id) => _habits.doc(id).delete();
}
