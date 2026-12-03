import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/preference_service.dart';

class LocaleCubit extends Cubit<Locale> {
  final PreferenceService preferenceService;

  LocaleCubit(this.preferenceService)
      : super(Locale(preferenceService.getLanguageCode()));

  void changeLocale(String languageCode) async {
    await preferenceService.setLanguageCode(languageCode);
    emit(Locale(languageCode));
  }
}
