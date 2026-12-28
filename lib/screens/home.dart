import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../cubit/habit_cubit.dart';
import '../cubit/settings_cubit.dart';
import '../l10n/strings.dart';
import '../models/habit.dart';
import '../services/notifications.dart';
import 'profile.dart';
import 'weather_screen.dart';

class Home extends StatefulWidget {
  const Home(
      {super.key,
      required this.preferences,
      required this.scope,
      this.profile,
      this.email});
  final SharedPreferences preferences;
  final DocumentReference<Map<String, dynamic>>? profile;
  final String? email;
  final String scope;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int tab = 0;
  DateTime today = DateTime.now();
  late final Notifications notifications = Notifications(widget.preferences);
  late final Timer clock;
  final List<StreamSubscription<dynamic>> pushSubscriptions = [];
  String? synchronized;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    clock = Timer.periodic(const Duration(seconds: 30), (_) => refreshDate());
    if (widget.profile != null && notifications.canReceivePush) {
      pushSubscriptions.add(FirebaseMessaging.onMessage.listen((message) {
        if (!mounted) return;
        final text = message.notification?.title ??
            message.data['title']?.toString() ??
            'Habit Rhythm';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(text),
          action: SnackBarAction(
              label: tr(context, 'Открыть', 'Ашу', 'Open'),
              onPressed: openToday),
        ));
      }));
      pushSubscriptions
          .add(FirebaseMessaging.onMessageOpenedApp.listen((_) => openToday()));
      pushSubscriptions
          .add(FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        unawaited(widget.preferences.setString('fcm.token', token));
      }));
      unawaited(FirebaseMessaging.instance.getInitialMessage().then((message) {
        if (message != null) openToday();
      }).catchError((Object _) {}));
    }
  }

  void openToday() {
    if (mounted) setState(() => tab = 0);
  }

  void refreshDate() {
    final now = DateTime.now();
    if (dayKey(now) != dayKey(today)) setState(() => today = now);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refreshDate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock.cancel();
    for (final subscription in pushSubscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  void showError() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
      tr(
          context,
          'Не удалось сохранить. Повторите попытку.',
          'Сақтау мүмкін болмады. Қайталап көріңіз.',
          'Could not save. Try again.'),
    )));
  }

  Future<void> syncNotifications(HabitState state) async {
    if (state.loading || state.failed || state.saving) return;
    final key = state.habits
        .where((habit) => habit.reminderMinute != null)
        .map(
            (habit) => [habit.id, habit.title, habit.reminderMinute].toString())
        .join();
    if (key == synchronized) return;
    synchronized = key;
    try {
      await notifications.synchronize(state.habits, widget.scope);
    } catch (_) {
      synchronized = null;
      if (mounted) showError();
    }
  }

  Future<void> edit([Habit? habit]) async {
    final result = await showDialog<({String title, int? reminder})>(
      context: context,
      builder: (_) => HabitEditor(habit: habit),
    );
    if (!mounted || result == null) return;
    final success = await context
        .read<HabitCubit>()
        .save(habit, result.title, result.reminder);
    if (!mounted) return;
    if (!success) {
      showError();
    } else if (result.reminder != null) {
      try {
        await notifications.requestLocal();
      } catch (_) {
        if (mounted) showError();
      }
    }
  }

  Future<void> delete(Habit habit) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr(dialog, 'Удалить привычку?', 'Әдетті өшіру керек пе?',
            'Delete habit?')),
        content: Text(habit.title),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(tr(dialog, 'Отмена', 'Бас тарту', 'Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(tr(dialog, 'Удалить', 'Өшіру', 'Delete'))),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    if (!await context.read<HabitCubit>().delete(habit) && mounted) showError();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 880;
    final colors = Theme.of(context).colorScheme;
    final labels = [
      tr(context, 'Сегодня', 'Бүгін', 'Today'),
      tr(context, 'Статистика', 'Статистика', 'Activity'),
      tr(context, 'Погода', 'Ауа райы', 'Weather'),
      tr(context, 'Профиль', 'Профиль', 'Profile'),
    ];
    const icons = [
      Icons.today_outlined,
      Icons.bar_chart_rounded,
      Icons.wb_sunny_outlined,
      Icons.person_outline_rounded
    ];
    return BlocConsumer<HabitCubit, HabitState>(
      listener: (_, state) => unawaited(syncNotifications(state)),
      builder: (context, state) => Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF352642),
          foregroundColor: const Color(0xFFFAF1FF),
          title: Row(children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(10)),
              child: Icon(Icons.timelapse_rounded,
                  size: 20, color: Theme.of(context).colorScheme.onPrimary),
            ),
            const SizedBox(width: 10),
            const Text('Habit Rhythm',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ]),
          actions: [
            IconButton(
              tooltip: tr(context, 'Переключить тему', 'Тақырыпты ауыстыру',
                  'Toggle theme'),
              onPressed: () {
                final settings = context.read<SettingsCubit>();
                settings.dark(!settings.state.dark);
              },
              icon: const Icon(Icons.contrast_rounded),
            ),
            const SizedBox(width: 12),
          ],
        ),
        body: SafeArea(
          child: Row(children: [
            if (wide)
              NavigationRail(
                extended: true,
                minExtendedWidth: 220,
                groupAlignment: -0.85,
                backgroundColor: colors.surfaceContainer,
                selectedIndex: tab,
                onDestinationSelected: (value) => setState(() => tab = value),
                destinations: [
                  for (var i = 0; i < labels.length; i++)
                    NavigationRailDestination(
                        icon: Icon(icons[i]), label: Text(labels[i])),
                ],
              ),
            Expanded(
                child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: IndexedStack(index: tab, children: [
                  ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 105),
                      children: [
                        Text(
                            MaterialLocalizations.of(context)
                                .formatFullDate(today),
                            style: Theme.of(context).textTheme.labelLarge),
                        const SizedBox(height: 4),
                        Text(labels[0],
                            style: Theme.of(context)
                                .textTheme
                                .headlineLarge
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 16),
                        ProgressCard(
                            habits: state.habits,
                            today: today,
                            showActivity: () => setState(() => tab = 1)),
                        const SizedBox(height: 22),
                        Text(
                            tr(context, 'Мои привычки', 'Менің әдеттерім',
                                'My habits'),
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        if (state.loading)
                          const LinearProgressIndicator()
                        else if (state.failed)
                          OutlinedButton.icon(
                              onPressed: context.read<HabitCubit>().reload,
                              icon: const Icon(Icons.refresh),
                              label: Text(tr(
                                  context,
                                  'Ошибка загрузки. Повторить',
                                  'Жүктеу қатесі. Қайталау',
                                  'Loading failed. Retry')))
                        else if (state.habits.isEmpty)
                          Card(
                              child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(tr(
                                      context,
                                      'Добавьте первую привычку с помощью кнопки внизу.',
                                      'Төмендегі батырмамен бірінші әдетті қосыңыз.',
                                      'Add your first habit using the button below.'))))
                        else
                          for (final habit in state.habits)
                            habitTile(context, habit, state.saving),
                      ]),
                  ActivityScreen(habits: state.habits, today: today),
                  TickerMode(
                    enabled: tab == 2,
                    child: WeatherScreen(active: tab == 2),
                  ),
                  ProfileScreen(
                      profile: widget.profile,
                      email: widget.email,
                      preferences: widget.preferences,
                      notifications: notifications),
                ]),
              ),
            )),
          ]),
        ),
        floatingActionButton: tab == 0
            ? FloatingActionButton.extended(
                onPressed: state.saving || state.loading || state.failed
                    ? null
                    : () => edit(),
                icon: const Icon(Icons.add),
                label: Text(tr(context, 'Привычка', 'Әдет', 'Habit')))
            : null,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (value) => setState(() => tab = value),
                destinations: [
                  for (var i = 0; i < labels.length; i++)
                    NavigationDestination(
                        icon: Icon(icons[i]), label: labels[i]),
                ],
              ),
      ),
    );
  }

  Widget habitTile(BuildContext context, Habit habit, bool busy) {
    final done = habit.doneOn(today);
    final reminder = habit.reminderMinute;
    final localizations = MaterialLocalizations.of(context);
    final series = habit.streak(today);
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        leading: IconButton(
          tooltip: done
              ? tr(context, 'Снять отметку', 'Белгіні алу', 'Undo completion')
              : tr(context, 'Отметить выполнение', 'Орындалды деп белгілеу',
                  'Mark complete'),
          onPressed: busy
              ? null
              : () async {
                  if (!await context.read<HabitCubit>().toggle(habit, today) &&
                      mounted) {
                    showError();
                  }
                },
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Icon(
                done ? Icons.check_circle_rounded : Icons.circle_outlined,
                key: ValueKey(done),
                color: Theme.of(context).colorScheme.primary),
          ),
        ),
        title: Text(habit.title,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text([
            tr(context, 'Серия: $series', 'Қатарынан: $series',
                'Streak: $series'),
            if (reminder != null)
              '⏰ ${localizations.formatTimeOfDay(TimeOfDay(hour: reminder ~/ 60, minute: reminder % 60))}',
          ].join('  ·  ')),
          const SizedBox(height: 8),
          HabitWeek(habit: habit, today: today),
        ]),
        trailing: PopupMenuButton<String>(
          enabled: !busy,
          onSelected: (action) =>
              action == 'edit' ? edit(habit) : delete(habit),
          itemBuilder: (context) => [
            PopupMenuItem(
                value: 'edit',
                child: Text(tr(context, 'Изменить', 'Өңдеу', 'Edit'))),
            PopupMenuItem(
                value: 'delete',
                child: Text(tr(context, 'Удалить', 'Өшіру', 'Delete'))),
          ],
        ),
      ),
    );
  }
}

class HabitWeek extends StatelessWidget {
  const HabitWeek({super.key, required this.habit, required this.today});
  final Habit habit;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dates = List.generate(7, (index) => daysAgo(today, 6 - index));
    final count = dates.where(habit.doneOn).length;
    return Semantics(
      label: tr(context, 'За неделю: $count из 7',
          'Аптада: 7 күннің $count күні', 'This week: $count of 7'),
      child: Row(children: [
        for (final date in dates)
          Expanded(
              child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 5,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(
              color: habit.doneOn(date)
                  ? colors.primary
                  : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(5),
            ),
          )),
      ]),
    );
  }
}

class ProgressCard extends StatelessWidget {
  const ProgressCard(
      {super.key,
      required this.habits,
      required this.today,
      required this.showActivity});
  final List<Habit> habits;
  final DateTime today;
  final VoidCallback showActivity;

  @override
  Widget build(BuildContext context) {
    final done = habits.where((habit) => habit.doneOn(today)).length;
    final goal = habits.isEmpty ? 0.0 : done / habits.length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset('assets/habit-cover.jpg',
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                excludeFromSemantics: true),
          ),
          Positioned.fill(
            child: DecoratedBox(
                decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF24172D),
                  const Color(0xFF24172D).withValues(alpha: 0.44),
                ],
                stops: const [0.12, 1],
              ),
            )),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(21, 20, 21, 17),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          tr(context, 'Прогресс дня', 'Күндік нәтиже',
                              'Daily progress'),
                          style: const TextStyle(
                              color: Color(0xFFE4D4EC),
                              fontWeight: FontWeight.w600)),
                      Text('$done / ${habits.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 42,
                            height: 1.18,
                            letterSpacing: -1.2,
                          )),
                      const SizedBox(height: 4),
                      Text(
                          tr(context, 'привычек выполнено', 'әдет орындалды',
                              'habits completed'),
                          style: const TextStyle(color: Colors.white)),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF2A1B34),
                          backgroundColor: const Color(0xFFFFE3AA),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: showActivity,
                        icon: const Icon(Icons.insights_rounded, size: 18),
                        label: Text(tr(context, 'Итоги недели',
                            'Апта қорытындысы', 'Weekly summary')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: goal),
                  duration: const Duration(milliseconds: 420),
                  builder: (_, value, __) => Container(
                    width: 77,
                    height: 77,
                    decoration: const BoxDecoration(
                        color: Color(0xA624172D), shape: BoxShape.circle),
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned.fill(
                          child: CircularProgressIndicator(
                        value: value,
                        strokeWidth: 6,
                        backgroundColor: Colors.white30,
                        color: const Color(0xFFF0C9EF),
                      )),
                      Text('${(value * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          )),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key, required this.habits, required this.today});
  final List<Habit> habits;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final dateFormat = MaterialLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final dates = List.generate(7, (index) => daysAgo(today, 6 - index));
    final counts = [
      for (final day in dates) habits.where((habit) => habit.doneOn(day)).length
    ];
    final chart = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xFF2D213D),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr(context, 'Последние 7 дней', 'Соңғы 7 күн', 'Last 7 days'),
            style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Colors.white)),
        const SizedBox(height: 18),
        SizedBox(
          height: 148,
          child: Row(children: [
            for (var i = 0; i < dates.length; i++)
              Expanded(
                child: Semantics(
                  label: '${dateFormat.formatFullDate(dates[i])}: ${counts[i]}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(children: [
                      Text('${counts[i]}',
                          style: const TextStyle(
                            color: Color(0xFFF1D7F7),
                            fontWeight: FontWeight.w700,
                          )),
                      const SizedBox(height: 7),
                      Expanded(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 27),
                          decoration: BoxDecoration(
                            color: const Color(0xFF443553),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              widthFactor: 1,
                              heightFactor: habits.isEmpty
                                  ? 0
                                  : counts[i] / habits.length,
                              child: DecoratedBox(
                                  decoration: BoxDecoration(
                                color: i == dates.length - 1
                                    ? const Color(0xFFFFD997)
                                    : const Color(0xFFB098DF),
                                borderRadius: BorderRadius.circular(8),
                              )),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(dateFormat.narrowWeekdays[dates[i].weekday % 7],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xFFE0CDE9), fontSize: 11)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );

    final streaks =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
          tr(context, 'Серии по привычкам', 'Әдеттер сериясы', 'Habit streaks'),
          style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      if (habits.isEmpty)
        Text(tr(
            context,
            'Здесь появятся серии ваших привычек.',
            'Мұнда әдеттеріңіздің сериялары көрінеді.',
            'Your habit streaks will appear here.'))
      else
        for (final habit in habits)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(habit.title),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.local_fire_department_outlined,
                    color: colors.primary, size: 19),
                const SizedBox(width: 4),
                Text('${habit.streak(today)}',
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                    )),
              ]),
            ),
          ),
    ]);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(tr(context, 'Статистика', 'Статистика', 'Activity'),
            style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  chart,
                  const SizedBox(height: 20),
                  streaks,
                ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: chart),
            const SizedBox(width: 18),
            Expanded(child: streaks),
          ]);
        }),
      ],
    );
  }
}

class HabitEditor extends StatefulWidget {
  const HabitEditor({super.key, this.habit});
  final Habit? habit;

  @override
  State<HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<HabitEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.habit?.title);
  late int? reminder = widget.habit?.reminderMinute;

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final minute = reminder;
    final time =
        TimeOfDay(hour: (minute ?? 540) ~/ 60, minute: (minute ?? 540) % 60);
    return AlertDialog(
      title: Text(widget.habit == null
          ? tr(context, 'Новая привычка', 'Жаңа әдет', 'New habit')
          : tr(context, 'Изменить привычку', 'Әдетті өңдеу', 'Edit habit')),
      content: Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
              controller: title,
              maxLength: 80,
              autofocus: true,
              decoration: InputDecoration(
                  labelText: tr(context, 'Название', 'Атауы', 'Name')),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? tr(context, 'Введите название', 'Атау енгізіңіз',
                      'Enter a name')
                  : null),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_none),
            title: Text(tr(context, 'Напоминание', 'Еске салу', 'Reminder')),
            subtitle: Text(minute == null
                ? tr(
                    context, 'Выбрать время', 'Уақытты таңдау', 'Choose a time')
                : time.format(context)),
            onTap: () async {
              final value =
                  await showTimePicker(context: context, initialTime: time);
              if (mounted && value != null) {
                setState(() => reminder = value.hour * 60 + value.minute);
              }
            },
            trailing: minute == null
                ? null
                : IconButton(
                    onPressed: () => setState(() => reminder = null),
                    icon: const Icon(Icons.close),
                    tooltip: tr(context, 'Убрать напоминание',
                        'Еске салуды өшіру', 'Remove reminder'),
                  ),
          ),
          if (!Notifications.supported)
            Text(tr(
                context,
                'Уведомления доступны в Android-приложении.',
                'Хабарландырулар Android қолданбасында қолжетімді.',
                'Notifications are available in the Android app.')),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, 'Отмена', 'Бас тарту', 'Cancel'))),
        FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(
                    context, (title: title.text.trim(), reminder: reminder));
              }
            },
            child: Text(tr(context, 'Сохранить', 'Сақтау', 'Save'))),
      ],
    );
  }
}
