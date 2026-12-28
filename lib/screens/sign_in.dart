import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/auth_cubit.dart';
import '../l10n/strings.dart';

class SignIn extends StatefulWidget {
  const SignIn({super.key, required this.firebaseUnavailable});
  final bool firebaseUnavailable;

  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  bool register = false;
  bool hidePassword = true;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void chooseMode(bool value) {
    if (register == value) return;
    context.read<AuthCubit>().clearError();
    setState(() => register = value);
  }

  void submit(AuthCubit auth) {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    auth.submit(
      email.text.trim(),
      password.text,
      register,
      Localizations.localeOf(context).languageCode,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AuthCubit>().state;
    final auth = context.read<AuthCubit>();
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final error = switch (state.error) {
      'invalid-credential' || 'wrong-password' || 'user-not-found' => tr(
          context,
          'Проверьте email и пароль',
          'Email мен құпиясөзді тексеріңіз',
          'Check your email and password'),
      'email-already-in-use' => tr(context, 'Email уже зарегистрирован',
          'Email бұрын тіркелген', 'Email is already registered'),
      'network-request-failed' => tr(context, 'Проверьте подключение к сети',
          'Желі қосылымын тексеріңіз', 'Check your internet connection'),
      'operation-not-allowed' => tr(
          context,
          'Включите Email/Password в Firebase Authentication.',
          'Firebase Authentication ішінде Email/Password қосыңыз.',
          'Enable Email/Password in Firebase Authentication.'),
      'weak-password' => tr(context, 'Введите более надёжный пароль.',
          'Сенімдірек құпиясөз енгізіңіз.', 'Choose a stronger password.'),
      'server-not-configured' => tr(
          context,
          'Сервер отправки кодов ещё не подключён.',
          'Код жіберу сервері әлі қосылмаған.',
          'The email verification server has not been configured.'),
      'resource-exhausted' => tr(
          context,
          'Лимит регистраций. Попробуйте позже.',
          'Тіркелу шегіне жеттіңіз. Кейінірек қайталаңыз.',
          'Registration limit reached. Try again later.'),
      null => null,
      _ => tr(
          context,
          'Не удалось выполнить запрос. Попробуйте ещё раз.',
          'Сұрау орындалмады. Қайталап көріңіз.',
          'The request failed. Try again.'),
    };

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _WelcomeCard(),
                  const SizedBox(height: 14),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: AutofillGroup(
                        child: Form(
                          key: form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SegmentedButton<bool>(
                                segments: [
                                  ButtonSegment(
                                      value: false,
                                      label: Text(tr(
                                          context, 'Вход', 'Кіру', 'Sign in'))),
                                  ButtonSegment(
                                      value: true,
                                      label: Text(tr(context, 'Регистрация',
                                          'Тіркелу', 'Register'))),
                                ],
                                selected: {register},
                                showSelectedIcon: false,
                                onSelectionChanged: state.busy
                                    ? null
                                    : (values) => chooseMode(values.first),
                              ),
                              const SizedBox(height: 18),
                              if (widget.firebaseUnavailable ||
                                  auth.auth == null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Text(
                                    tr(
                                        context,
                                        'Для входа подключите Firebase. Деморежим доступен сразу.',
                                        'Кіру үшін Firebase қосыңыз. Демо режимі қазір қолжетімді.',
                                        'Connect Firebase to sign in. You can use demo mode now.'),
                                    style: text.bodyMedium?.copyWith(
                                        color: colors.onSurfaceVariant),
                                  ),
                                ),
                              TextFormField(
                                controller: email,
                                enabled: !state.busy,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.email],
                                decoration: const InputDecoration(
                                    labelText: 'Email',
                                    prefixIcon: Icon(Icons.mail_outline)),
                                validator: (value) =>
                                    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                            .hasMatch(value?.trim() ?? '')
                                        ? null
                                        : tr(
                                            context,
                                            'Введите корректный email',
                                            'Дұрыс email енгізіңіз',
                                            'Enter a valid email'),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: password,
                                enabled: !state.busy,
                                obscureText: hidePassword,
                                textInputAction: TextInputAction.done,
                                autofillHints: [
                                  register
                                      ? AutofillHints.newPassword
                                      : AutofillHints.password
                                ],
                                onFieldSubmitted: (_) {
                                  if (!state.busy && auth.auth != null) {
                                    submit(auth);
                                  }
                                },
                                decoration: InputDecoration(
                                  labelText: tr(context, 'Пароль', 'Құпиясөз',
                                      'Password'),
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: hidePassword
                                        ? tr(
                                            context,
                                            'Показать пароль',
                                            'Құпиясөзді көрсету',
                                            'Show password')
                                        : tr(
                                            context,
                                            'Скрыть пароль',
                                            'Құпиясөзді жасыру',
                                            'Hide password'),
                                    onPressed: () => setState(
                                        () => hidePassword = !hidePassword),
                                    icon: Icon(hidePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined),
                                  ),
                                ),
                                validator: (value) => (value?.length ?? 0) >= 6
                                    ? null
                                    : tr(
                                        context,
                                        'Минимум 6 символов',
                                        'Кемінде 6 таңба',
                                        'At least 6 characters'),
                              ),
                              if (error != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Text(error,
                                      style: TextStyle(color: colors.error)),
                                ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: state.busy || auth.auth == null
                                    ? null
                                    : () => submit(auth),
                                child: state.busy
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
                                    : Text(register
                                        ? tr(context, 'Создать аккаунт',
                                            'Аккаунт ашу', 'Create account')
                                        : tr(context, 'Войти', 'Кіру',
                                            'Sign in')),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: state.busy ? null : auth.enterDemo,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: Text(tr(context, 'Открыть деморежим',
                        'Демо режимін ашу', 'Open demo mode')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFF352642),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Habit Rhythm',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: Color(0xFFF8F9EF),
                  )),
              const SizedBox(height: 6),
              Text(
                tr(
                    context,
                    'Привычки и ежедневный прогресс',
                    'Әдеттер және күн сайынғы нәтиже',
                    'Habits and daily progress'),
                style: const TextStyle(color: Color(0xFFE4D3ED), height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 62,
          height: 62,
          decoration: const BoxDecoration(
            color: Color(0xFF524061),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.timelapse_rounded,
              color: Color(0xFFF0D8F2), size: 35),
        ),
      ]),
    );
  }
}
