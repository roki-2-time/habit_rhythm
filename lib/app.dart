import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cubit/auth_cubit.dart';
import 'cubit/habit_cubit.dart';
import 'repositories/habit_repository.dart';
import 'screens/email_code.dart';
import 'screens/home.dart';
import 'screens/sign_in.dart';

FirebaseAuth? firebaseAuth() =>
    Firebase.apps.isEmpty ? null : FirebaseAuth.instance;

class AppGate extends StatelessWidget {
  const AppGate(
      {super.key,
      required this.preferences,
      required this.firebaseUnavailable});
  final SharedPreferences preferences;
  final bool firebaseUnavailable;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state.checking) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        if (state.pendingUser != null) return const EmailCode();
        final user = state.user;
        if (user == null && !state.demo) {
          return SignIn(firebaseUnavailable: firebaseUnavailable);
        }
        final profile = user == null
            ? null
            : FirebaseFirestore.instance.collection('users').doc(user.uid);
        return BlocProvider(
          key: ValueKey(user?.uid ?? 'demo'),
          create: (_) => HabitCubit(profile == null
              ? LocalHabitRepository(preferences)
              : FirestoreHabitRepository(profile)),
          child: Home(
              preferences: preferences,
              profile: profile,
              email: user?.email,
              scope: user?.uid ?? 'demo'),
        );
      },
    );
  }
}
