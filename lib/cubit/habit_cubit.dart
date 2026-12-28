import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/habit.dart';
import '../repositories/habit_repository.dart';

class HabitState {
  const HabitState({
    this.habits = const [],
    this.loading = true,
    this.saving = false,
    this.failed = false,
  });
  final List<Habit> habits;
  final bool loading;
  final bool saving;
  final bool failed;
}

class HabitCubit extends Cubit<HabitState> {
  HabitCubit(this.repository) : super(const HabitState()) {
    reload();
  }
  final HabitRepository repository;
  StreamSubscription<List<Habit>>? _subscription;

  void reload() {
    unawaited(_subscription?.cancel());
    emit(HabitState(habits: state.habits));
    _subscription = repository.watch().listen(
          (habits) => emit(
              HabitState(habits: habits, loading: false, saving: state.saving)),
          onError: (Object _) => emit(HabitState(
              habits: state.habits,
              loading: false,
              saving: state.saving,
              failed: true)),
        );
  }

  Future<bool> save(Habit? previous, String title, int? reminder) {
    final now = DateTime.now();
    final habit = previous?.edit(title, reminder) ??
        Habit(
            id: now.microsecondsSinceEpoch.toString(),
            title: title,
            reminderMinute: reminder,
            createdAt: now.millisecondsSinceEpoch);
    return _change(() => repository.save(habit));
  }

  Future<bool> toggle(Habit habit, DateTime date) =>
      _change(() => repository.toggle(habit, date));

  Future<bool> delete(Habit habit) =>
      _change(() => repository.delete(habit.id));

  Future<bool> _change(Future<void> Function() action) async {
    if (state.saving) return false;
    emit(
        HabitState(habits: state.habits, loading: state.loading, saving: true));
    try {
      await action().timeout(const Duration(seconds: 12));
      if (!isClosed) {
        emit(HabitState(habits: state.habits, loading: false));
        if (repository is LocalHabitRepository) reload();
      }
      return true;
    } catch (_) {
      if (!isClosed) emit(HabitState(habits: state.habits, loading: false));
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
