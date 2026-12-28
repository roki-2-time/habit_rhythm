import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/auth_cubit.dart';
import '../l10n/strings.dart';

class EmailCode extends StatefulWidget {
  const EmailCode({super.key});

  @override
  State<EmailCode> createState() => _EmailCodeState();
}

class _EmailCodeState extends State<EmailCode> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _verify(AuthCubit auth) {
    if (_form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    auth.verifyCode(_code.text);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthCubit>();
    final state = context.watch<AuthCubit>().state;
    final sent = state.challengeId != null;
    final theme = Theme.of(context);
    final error = _errorText(context, state.error);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          tr(context, 'Подтвердите вход', 'Кіруді растаңыз',
                              'Confirm your sign-in'),
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(sent
                            ? tr(
                                context,
                                'Введите код из письма. Код действует 10 минут.',
                                'Хаттағы кодты енгізіңіз. Код 10 минут жарамды.',
                                'Enter the code from your email. It expires in 10 minutes.',
                              )
                            : tr(
                                context,
                                'Код придёт на адрес, привязанный к аккаунту.',
                                'Код аккаунтқа тіркелген мекенжайға жіберіледі.',
                                'The code goes to the email address linked to your account.',
                              )),
                        if (sent) ...[
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _code,
                            enabled: !state.busy,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            decoration: InputDecoration(
                              labelText: tr(context, 'Шестизначный код',
                                  'Алты таңбалы код', 'Six-digit code'),
                              prefixIcon: const Icon(Icons.pin_outlined),
                            ),
                            validator: (value) => value?.length == 6
                                ? null
                                : tr(context, 'Введите 6 цифр',
                                    '6 сан енгізіңіз', 'Enter 6 digits'),
                            onFieldSubmitted: (_) {
                              if (!state.busy) _verify(auth);
                            },
                          ),
                        ],
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              error,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        const SizedBox(height: 16),
                        if (state.busy) const LinearProgressIndicator(),
                        if (sent)
                          FilledButton(
                            onPressed: state.busy ? null : () => _verify(auth),
                            child: Text(tr(context, 'Подтвердить', 'Растау',
                                'Verify code')),
                          ),
                        TextButton(
                          onPressed: state.busy
                              ? null
                              : () {
                                  _code.clear();
                                  auth.sendCode(Localizations.localeOf(context)
                                      .languageCode);
                                },
                          child: Text(sent
                              ? tr(context, 'Отправить код ещё раз',
                                  'Кодты қайта жіберу', 'Resend code')
                              : tr(context, 'Отправить код', 'Кодты жіберу',
                                  'Send code')),
                        ),
                        TextButton(
                          onPressed: state.busy ? null : auth.signOut,
                          child: Text(tr(context, 'Вернуться ко входу',
                              'Кіру бетіне оралу', 'Back to sign-in')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _errorText(BuildContext context, String? error) => switch (error) {
        null => null,
        'verify-invalid-argument' =>
          tr(context, 'Неверный код.', 'Код дұрыс емес.', 'Incorrect code.'),
        'verify-failed-precondition' => tr(context, 'Запросите новый код.',
            'Жаңа код сұраңыз.', 'Request a new code.'),
        'verify-resource-exhausted' => tr(
            context,
            'Попытки закончились. Запросите новый код.',
            'Әрекет саны таусылды. Жаңа код сұраңыз.',
            'No attempts left. Request a new code.'),
        'send-resource-exhausted' => tr(
            context,
            'Лимит отправок. Попробуйте позже.',
            'Жіберу шегіне жеттіңіз. Кейінірек қайталаңыз.',
            'Sending limit reached. Try again later.'),
        'send-unauthenticated' || 'verify-unauthenticated' => tr(
            context,
            'Сеанс истёк. Вернитесь ко входу и введите пароль.',
            'Сеанс аяқталды. Кіру бетіне оралып, құпиясөзді енгізіңіз.',
            'This session expired. Go back and enter your password.'),
        'send-unavailable' => tr(
            context,
            'Письмо не отправилось. Повторите через минуту.',
            'Хат жіберілмеді. Бір минуттан кейін қайталаңыз.',
            'The email could not be sent. Try again in a minute.'),
        'send-server-not-configured' || 'verify-server-not-configured' => tr(
            context,
            'Сервер отправки кодов ещё не подключён.',
            'Код жіберу сервері әлі қосылмаған.',
            'The email verification server has not been configured.'),
        'send-failed-precondition' => tr(
            context,
            'Адрес для кода ещё не настроен. Попробуйте чуть позже.',
            'Код жіберілетін мекенжай әлі бапталмаған. Кейінірек қайталаңыз.',
            'Your verification address is still being set up. Try again shortly.'),
        _ => tr(
            context,
            'Не удалось выполнить запрос. Попробуйте ещё раз.',
            'Сұрау орындалмады. Қайталап көріңіз.',
            'The request failed. Try again.'),
      };
}
