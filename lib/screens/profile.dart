import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../cubit/auth_cubit.dart';
import '../cubit/settings_cubit.dart';
import '../l10n/strings.dart';
import '../services/notifications.dart';
import '../services/profile_photo.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen(
      {super.key,
      required this.preferences,
      required this.notifications,
      this.profile,
      this.email});
  final SharedPreferences preferences;
  final Notifications notifications;
  final DocumentReference<Map<String, dynamic>>? profile;
  final String? email;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final name = TextEditingController();
  final goal = TextEditingController();
  bool loading = true;
  bool failed = false;
  bool saving = false;
  bool picking = false;
  bool photoChanged = false;
  Uint8List? photo;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    name.dispose();
    goal.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final data =
          (await widget.profile?.get().timeout(const Duration(seconds: 10)))
              ?.data();
      if (!mounted) return;
      final encoded = data?['avatar'] ??
          (widget.profile == null
              ? widget.preferences.getString('demo.avatar')
              : null);
      if (encoded is String && encoded.length <= 400000) {
        try {
          photo = base64Decode(encoded);
        } on FormatException {
          photo = null;
        }
      }
      photoChanged = false;
      name.text = data?['name'] as String? ??
          (widget.profile == null
              ? widget.preferences.getString('demo.name') ?? ''
              : '');
      goal.text = data?['goal'] as String? ??
          (widget.profile == null
              ? widget.preferences.getString('demo.goal') ?? ''
              : '');
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> choosePhoto() async {
    setState(() => picking = true);
    try {
      final selected = await pickProfilePhoto();
      if (mounted && selected != null) {
        setState(() {
          photo = selected;
          photoChanged = true;
        });
      }
    } catch (_) {
      if (mounted) {
        message(tr(
            context,
            'Выберите фото JPG, PNG или WebP до 8 МБ.',
            '8 МБ-қа дейінгі JPG, PNG немесе WebP таңдаңыз.',
            'Choose a JPG, PNG or WebP photo up to 8 MB.'));
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> save() async {
    setState(() => saving = true);
    final avatar = photo;
    final encoded =
        photoChanged && avatar != null ? base64Encode(avatar) : null;
    final data = <String, dynamic>{
      'name': name.text.trim(),
      'goal': goal.text.trim(),
      if (photoChanged) 'avatar': encoded,
    };
    try {
      final profile = widget.profile;
      if (profile == null) {
        final prefs = widget.preferences;
        final changes = await Future.wait([
          prefs.setString('demo.name', data['name'] as String),
          prefs.setString('demo.goal', data['goal'] as String),
          if (photoChanged)
            encoded == null
                ? prefs.remove('demo.avatar')
                : prefs.setString('demo.avatar', encoded),
        ]);
        if (changes.contains(false)) {
          throw StateError('Could not save local profile');
        }
      } else {
        await profile
            .set(data, SetOptions(merge: true))
            .timeout(const Duration(seconds: 10));
      }
      if (mounted) {
        setState(() => photoChanged = false);
        message(tr(
            context, 'Профиль сохранён', 'Профиль сақталды', 'Profile saved'));
      }
    } catch (_) {
      if (mounted) {
        message(tr(context, 'Не удалось сохранить профиль',
            'Профильді сақтау мүмкін болмады', 'Could not save profile'));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> copyPushToken() async {
    try {
      if (await widget.notifications.registerPush()) {
        final token = widget.preferences.getString('fcm.token');
        if (token != null) await Clipboard.setData(ClipboardData(text: token));
        if (mounted) {
          message(tr(context, 'FCM-токен скопирован', 'FCM токені көшірілді',
              'FCM token copied'));
        }
        return;
      }
    } catch (_) {
      // The device can be missing Google Play Services or be offline.
    }
    if (mounted) {
      message(tr(
          context,
          'FCM недоступен. Проверьте разрешения и сеть.',
          'FCM қолжетімсіз. Рұқсаттар мен желіні тексеріңіз.',
          'FCM unavailable. Check permissions and network.'));
    }
  }

  Future<void> signOut() async {
    try {
      await widget.notifications.synchronize([], '');
      if (mounted) await context.read<AuthCubit>().signOut();
    } catch (_) {
      if (mounted) {
        message(tr(context, 'Не удалось выйти', 'Шығу мүмкін болмады',
            'Could not sign out'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsCubit>();
    final state = context.watch<SettingsCubit>().state;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final editable = !loading && !failed && !saving && !picking;

    final personal = section(
      context,
      icon: Icons.badge_outlined,
      title: tr(context, 'Личные данные', 'Жеке деректер', 'Personal details'),
      children: [
        if (loading)
          const LinearProgressIndicator()
        else if (failed)
          OutlinedButton.icon(
            onPressed: load,
            icon: const Icon(Icons.refresh),
            label: Text(tr(context, 'Ошибка загрузки. Повторить',
                'Жүктеу қатесі. Қайталау', 'Loading failed. Retry')),
          )
        else ...[
          TextField(
            controller: name,
            enabled: editable,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr(context, 'Имя', 'Есім', 'Name'),
              prefixIcon: const Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: goal,
            enabled: editable,
            maxLength: 120,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText:
                  tr(context, 'Личная цель', 'Жеке мақсат', 'Personal goal'),
              prefixIcon: const Icon(Icons.flag_outlined),
            ),
          ),
          FilledButton.icon(
            onPressed: editable ? save : null,
            icon: saving
                ? const SizedBox.square(
                    dimension: 17,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check_rounded),
            label: Text(tr(context, 'Сохранить профиль', 'Профильді сақтау',
                'Save profile')),
          ),
        ],
      ],
    );

    final preferences = section(
      context,
      icon: Icons.tune_rounded,
      title: tr(context, 'Настройки', 'Баптаулар', 'Preferences'),
      children: [
        DropdownButtonFormField<String>(
          initialValue: state.language,
          decoration: InputDecoration(
            labelText: tr(context, 'Язык', 'Тіл', 'Language'),
            prefixIcon: const Icon(Icons.language_rounded),
          ),
          items: const [
            DropdownMenuItem(value: 'ru', child: Text('Русский')),
            DropdownMenuItem(value: 'kk', child: Text('Қазақша')),
            DropdownMenuItem(value: 'en', child: Text('English')),
          ],
          onChanged: (language) {
            if (language != null) settings.language(language);
          },
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.dark_mode_outlined),
          value: state.dark,
          title:
              Text(tr(context, 'Тёмная тема', 'Қараңғы тақырып', 'Dark theme')),
          onChanged: settings.dark,
        ),
        const Divider(),
        if (widget.profile != null && widget.notifications.canReceivePush)
          OutlinedButton(
            onPressed: copyPushToken,
            child: Text(tr(context, 'Скопировать FCM-токен',
                'FCM токенін көшіру', 'Copy FCM token')),
          ),
        TextButton.icon(
          onPressed: saving || picking ? null : signOut,
          style: TextButton.styleFrom(foregroundColor: colors.error),
          icon: const Icon(Icons.logout),
          label: Text(widget.profile == null
              ? tr(context, 'К экрану входа', 'Кіру бетіне', 'Back to sign in')
              : tr(context, 'Выйти', 'Шығу', 'Sign out')),
        ),
      ],
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Text(tr(context, 'Профиль', 'Профиль', 'Profile'),
            style: text.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        accountHeader(context, editable),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [personal, const SizedBox(height: 12), preferences],
            );
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 6, child: personal),
            const SizedBox(width: 12),
            Expanded(flex: 5, child: preferences),
          ]);
        }),
      ],
    );
  }

  Widget accountHeader(BuildContext context, bool editable) {
    final email = widget.email;
    final displayName = name.text.trim().isNotEmpty
        ? name.text.trim()
        : email?.split('@').first ?? tr(context, 'Гость', 'Қонақ', 'Guest');
    final initials = displayName
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first)
        .join()
        .toUpperCase();
    final avatar = photo;
    final fallback = Center(
        child: Text(initials.isEmpty ? 'H' : initials,
            style: const TextStyle(
                color: Color(0xFF382648),
                fontSize: 26,
                fontWeight: FontWeight.w800)));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
            colors: [Color(0xFF352642), Color(0xFF634878)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 80,
            height: 80,
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
                color: Color(0xFFDEC8EC), shape: BoxShape.circle),
            child: ClipOval(
              child: avatar == null
                  ? fallback
                  : Image.memory(avatar,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => fallback),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 25,
                        color: Colors.white)),
                const SizedBox(height: 3),
                Text(
                    email ??
                        tr(context, 'Деморежим', 'Демо режимі', 'Demo mode'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFF0DDF4))),
              ])),
        ]),
        const SizedBox(height: 14),
        Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: editable ? choosePhoto : null,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(
                    tr(context, 'Выбрать фото', 'Фото таңдау', 'Choose photo')),
              ),
              if (avatar != null)
                IconButton(
                  onPressed: editable
                      ? () => setState(() {
                            photo = null;
                            photoChanged = true;
                          })
                      : null,
                  color: Colors.white,
                  tooltip: tr(
                      context, 'Удалить фото', 'Фотоны өшіру', 'Remove photo'),
                  icon: const Icon(Icons.delete_outline),
                ),
              if (photoChanged)
                Text(
                    tr(context, 'Изменения не сохранены',
                        'Өзгерістер сақталмады', 'Unsaved changes'),
                    style: const TextStyle(color: Color(0xFFF0DDF4))),
            ]),
      ]),
    );
  }

  Widget section(
    BuildContext context, {
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
                child: Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 14),
          ...children,
        ]),
      ),
    );
  }
}
