import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'cubit/auth_cubit.dart';
import 'cubit/settings_cubit.dart';
import 'services/email_code_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final available = await initializeFirebase();
  runApp(RhythmApp(preferences: preferences, firebaseUnavailable: !available));
}

Future<bool> initializeFirebase() async {
  if (!const bool.fromEnvironment('USE_FIREBASE', defaultValue: true)) {
    return false;
  }
  try {
    if (kIsWeb) {
      final options = await loadWebFirebaseOptions();
      if (options == null) return false;
      await Firebase.initializeApp(options: options);
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      // Android получает настройки из android/app/google-services.json.
      await Firebase.initializeApp();
    } else {
      return false;
    }
    return true;
  } on FirebaseException catch (error) {
    debugPrint('Firebase initialization failed (${error.code}).');
    return false;
  }
}

Future<FirebaseOptions?> loadWebFirebaseOptions() async {
  final fromBuild = firebaseOptionsFrom({
    'FIREBASE_WEB_API_KEY': const String.fromEnvironment(
      'FIREBASE_WEB_API_KEY',
    ),
    'FIREBASE_WEB_APP_ID': const String.fromEnvironment('FIREBASE_WEB_APP_ID'),
    'FIREBASE_WEB_SENDER_ID': const String.fromEnvironment(
      'FIREBASE_WEB_SENDER_ID',
    ),
    'FIREBASE_WEB_PROJECT_ID': const String.fromEnvironment(
      'FIREBASE_WEB_PROJECT_ID',
    ),
    'FIREBASE_WEB_AUTH_DOMAIN': const String.fromEnvironment(
      'FIREBASE_WEB_AUTH_DOMAIN',
    ),
  });
  if (fromBuild != null) return fromBuild;

  // Flutter serves files in web/ in both Chrome debug and web release builds.
  final client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 4),
    ),
  );
  try {
    final response = await client.get<Object?>(
      Uri.base.resolve('web-firebase.local.json').toString(),
    );
    final data = response.data;
    return data is Map<String, dynamic> ? firebaseOptionsFrom(data) : null;
  } on DioException {
    return null;
  } finally {
    client.close();
  }
}

FirebaseOptions? firebaseOptionsFrom(Map<String, dynamic> settings) {
  final apiKey = settings['FIREBASE_WEB_API_KEY'];
  final appId = settings['FIREBASE_WEB_APP_ID'];
  final senderId = settings['FIREBASE_WEB_SENDER_ID'];
  final projectId = settings['FIREBASE_WEB_PROJECT_ID'];
  final authDomain = settings['FIREBASE_WEB_AUTH_DOMAIN'];
  if (apiKey is! String ||
      appId is! String ||
      senderId is! String ||
      projectId is! String ||
      authDomain is! String) {
    return null;
  }
  if ([
    apiKey,
    appId,
    senderId,
    projectId,
    authDomain,
  ].any((value) => value.isEmpty)) {
    return null;
  }

  return FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: senderId,
    projectId: projectId,
    authDomain: authDomain,
  );
}

class RhythmApp extends StatelessWidget {
  const RhythmApp({
    super.key,
    required this.preferences,
    this.firebaseUnavailable = false,
  });
  final SharedPreferences preferences;
  final bool firebaseUnavailable;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) {
          final auth = firebaseAuth();
          return AuthCubit(
            auth,
            auth == null
                ? null
                : EmailCodeService(
                    const String.fromEnvironment('HABIT_EMAIL_ENDPOINT'),
                  ),
          );
        }),
        BlocProvider(create: (_) => SettingsCubit(preferences)),
      ],
      child: BlocBuilder<SettingsCubit, SettingsState>(
        builder: (context, state) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Habit Rhythm',
          locale: Locale(state.language),
          supportedLocales: const [Locale('ru'), Locale('kk'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: rhythmTheme(Brightness.light),
          darkTheme: rhythmTheme(Brightness.dark),
          themeMode: state.dark ? ThemeMode.dark : ThemeMode.light,
          home: AppGate(
            preferences: preferences,
            firebaseUnavailable: firebaseUnavailable,
          ),
        ),
      ),
    );
  }
}

ThemeData rhythmTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF715384),
        brightness: brightness,
      ).copyWith(
        surface: light ? const Color(0xFFFFFCFF) : const Color(0xFF241E29),
        onSurface: light ? const Color(0xFF292330) : const Color(0xFFEDE4F0),
        outlineVariant: light
            ? const Color(0xFFE7DEEA)
            : const Color(0xFF4C3F53),
      );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: light
        ? const Color(0xFFF6F2F8)
        : const Color(0xFF1A1520),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: colors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.secondaryContainer,
      elevation: 0,
      height: 72,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    useMaterial3: true,
  );
}
