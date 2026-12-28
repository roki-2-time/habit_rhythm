import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_rhythm/main.dart';
import 'package:habit_rhythm/models/habit.dart';
import 'package:habit_rhythm/repositories/habit_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('streak uses consecutive calendar dates across a month boundary', () {
    final habit = Habit(
        id: 'walk',
        title: 'Walk',
        createdAt: 0,
        completed: {'2026-02-27', '2026-02-28'});
    expect(habit.streak(DateTime(2026, 3, 1)), 2);
    expect(habit.streak(DateTime(2026, 3, 2)), 0);
    expect(habit.toggle(DateTime(2026, 3, 1)).streak(DateTime(2026, 3, 1)), 3);
  });

  test('demo repository persists edits, dates and deletion', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = LocalHabitRepository(prefs);
    final date = DateTime(2026, 3, 1);
    final habit = Habit(id: 'test', title: 'New', createdAt: 4);
    await store.save(habit);
    await store.toggle(habit, date);
    await store.save(habit.edit('Edited', 540));
    final reopened = LocalHabitRepository(prefs);
    final result =
        (await reopened.watch().first).singleWhere((item) => item.id == 'test');
    expect(result.title, 'Edited');
    expect(result.reminderMinute, 540);
    expect(result.doneOn(date), isTrue);
    await reopened.delete(habit.id);
    expect((await store.watch().first).any((item) => item.id == habit.id),
        isFalse);
  });

  testWidgets('demo app exposes four tabs and changes language in place',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(460, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(RhythmApp(preferences: prefs));
    await tester.pumpAndSettle();
    expect(find.text('Вход'), findsOneWidget);
    await tester.tap(find.text('Регистрация'));
    await tester.pumpAndSettle();
    expect(find.text('Создать аккаунт'), findsOneWidget);
    await tester.tap(find.text('Открыть деморежим'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.text('Прогулка 20 минут'), findsOneWidget);
    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(find.text('Weather'), findsOneWidget);
    expect(prefs.getString('language'), 'en');
    tester.view.physicalSize = const Size(1200, 860);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(find.text('Today').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly summary'));
    await tester.pumpAndSettle();
    expect(find.text('Last 7 days'), findsOneWidget);
  });
}
