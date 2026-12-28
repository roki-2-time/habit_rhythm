import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsState {
  const SettingsState(this.language, this.dark);
  final String language;
  final bool dark;
}

class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit(this.preferences)
      : super(SettingsState(preferences.getString('language') ?? 'ru',
            preferences.getBool('dark') ?? false));
  final SharedPreferences preferences;

  Future<void> language(String value) async {
    await preferences.setString('language', value);
    if (!isClosed) emit(SettingsState(value, state.dark));
  }

  Future<void> dark(bool value) async {
    await preferences.setBool('dark', value);
    if (!isClosed) emit(SettingsState(state.language, value));
  }
}
