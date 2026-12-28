import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../services/email_code_service.dart';

class AuthState {
  const AuthState({
    this.user,
    this.pendingUser,
    this.challengeId,
    this.demo = false,
    this.checking = false,
    this.busy = false,
    this.error,
  });

  final User? user;
  final User? pendingUser;
  final String? challengeId;
  final bool demo;
  final bool checking;
  final bool busy;
  final String? error;
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this.auth, this.emailCodes)
      : super(AuthState(checking: auth != null)) {
    _subscription = auth?.idTokenChanges().listen((user) {
      if (!isClosed && !state.busy) unawaited(_restore(user));
    });
  }

  final FirebaseAuth? auth;
  final EmailCodeService? emailCodes;
  StreamSubscription<User?>? _subscription;
  int _revision = 0;

  Future<bool> _confirmed(User user) async {
    final token = await user.getIdTokenResult();
    return token.signInProvider == 'custom' &&
        token.claims?['habit_email_otp'] == true;
  }

  Future<void> _restore(User? user) async {
    final revision = ++_revision;
    if (user == null) {
      if (!state.demo) emit(const AuthState());
      return;
    }
    try {
      final confirmed = await _confirmed(user);
      if (isClosed || revision != _revision) return;
      if (confirmed) {
        if (state.user?.uid != user.uid) emit(AuthState(user: user));
      } else if (state.pendingUser?.uid != user.uid) {
        emit(AuthState(pendingUser: user));
      }
    } catch (_) {
      if (!isClosed && revision == _revision) {
        emit(AuthState(pendingUser: user, error: 'network-request-failed'));
      }
    }
  }

  void clearError() {
    if (!state.busy && state.error != null && state.pendingUser == null) {
      emit(const AuthState());
    }
  }

  void enterDemo() {
    if (state.busy || state.pendingUser != null) return;
    ++_revision;
    emit(const AuthState(demo: true));
  }

  Future<void> submit(
    String email,
    String password,
    bool register,
    String language,
  ) async {
    final service = auth;
    if (service == null || state.busy) return;
    ++_revision;
    emit(const AuthState(busy: true));
    try {
      if (register) {
        await emailCodes!
            .call('register', {'email': email, 'password': password});
      }
      final credential = await service.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user == null) throw StateError('Firebase returned no user.');
      if (!isClosed) await _sendCode(user, language);
    } on FirebaseAuthException catch (error) {
      if (!isClosed) emit(AuthState(error: error.code));
    } on EmailCodeException catch (error) {
      if (!isClosed) emit(AuthState(error: error.code));
    } catch (_) {
      if (!isClosed) emit(const AuthState(error: 'unknown'));
    }
  }

  Future<void> sendCode(String language) async {
    final user = state.pendingUser;
    if (user == null || state.busy) return;
    ++_revision;
    await _sendCode(user, language, previous: state.challengeId);
  }

  Future<void> _sendCode(User user, String language, {String? previous}) async {
    emit(AuthState(pendingUser: user, challengeId: previous, busy: true));
    try {
      final challenge = await _call(
        'send',
        {'language': language},
        'challengeId',
      );
      if (!isClosed) emit(AuthState(pendingUser: user, challengeId: challenge));
    } on EmailCodeException catch (error) {
      if (!isClosed) {
        emit(AuthState(
          pendingUser: user,
          challengeId: error.code == 'unavailable' ? null : previous,
          error: 'send-${error.code}',
        ));
      }
    } catch (_) {
      if (!isClosed) {
        emit(AuthState(
            pendingUser: user, challengeId: previous, error: 'unknown'));
      }
    }
  }

  Future<void> verifyCode(String code) async {
    final service = auth;
    final user = state.pendingUser;
    final challenge = state.challengeId;
    if (service == null || user == null || challenge == null || state.busy) {
      return;
    }
    ++_revision;
    emit(AuthState(pendingUser: user, challengeId: challenge, busy: true));
    try {
      final token = await _call(
        'verify',
        {'challengeId': challenge, 'code': code},
        'token',
      );
      if (isClosed) return;
      final credential = await service.signInWithCustomToken(token);
      final confirmed = credential.user;
      if (confirmed == null ||
          confirmed.uid != user.uid ||
          !await _confirmed(confirmed)) {
        await service.signOut();
        if (!isClosed) emit(const AuthState(error: 'unknown'));
        return;
      }
      if (!isClosed) emit(AuthState(user: confirmed));
    } on EmailCodeException catch (error) {
      if (!isClosed) {
        final needsNewCode = error.code == 'failed-precondition' ||
            error.code == 'resource-exhausted';
        emit(AuthState(
          pendingUser: user,
          challengeId: needsNewCode ? null : challenge,
          error: 'verify-${error.code}',
        ));
      }
    } catch (_) {
      if (!isClosed) {
        emit(AuthState(
          pendingUser: service.currentUser?.uid == user.uid ? user : null,
          error: 'unknown',
        ));
      }
    }
  }

  Future<String> _call(
    String name,
    Map<String, String> payload,
    String key,
  ) async {
    final token = await auth?.currentUser?.getIdToken();
    if (token == null) throw const EmailCodeException('unauthenticated');
    final result = await emailCodes!.call(name, {...payload, 'idToken': token});
    final value = result[key];
    if (value is String && value.isNotEmpty) return value;
    throw const EmailCodeException('unavailable');
  }

  Future<void> signOut() async {
    if (state.busy) return;
    ++_revision;
    if (state.demo) {
      emit(const AuthState());
      return;
    }
    final previous = state;
    emit(AuthState(
      user: previous.user,
      pendingUser: previous.pendingUser,
      challengeId: previous.challengeId,
      busy: true,
    ));
    try {
      await auth?.signOut();
      if (!isClosed) emit(const AuthState());
    } catch (_) {
      if (!isClosed) {
        emit(AuthState(
          user: previous.user,
          pendingUser: previous.pendingUser,
          challengeId: previous.challengeId,
          error: 'unknown',
        ));
      }
    }
  }

  @override
  Future<void> close() async {
    ++_revision;
    await _subscription?.cancel();
    emailCodes?.close();
    return super.close();
  }
}
