import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/font_settings_store.dart';

class FontSettingsController extends ChangeNotifier {
  FontSettingsController({
    FontSettingsStore? store,
    FontSettings initial = const FontSettings(),
  }) : _store = store,
       _settings = initial;

  final FontSettingsStore? _store;
  FontSettings _settings;

  FontSettings get settings => _settings;

  void setFontFamily(String fontFamily) {
    if (fontFamily == _settings.fontFamily) {
      return;
    }
    _settings = _settings.copyWith(fontFamily: fontFamily);
    notifyListeners();
    _save();
  }

  void setFontSize(double fontSize) {
    final next = fontSize.clamp(12.0, 22.0).toDouble();
    if (next == _settings.fontSize) {
      return;
    }
    _settings = _settings.copyWith(fontSize: next);
    notifyListeners();
    _save();
  }

  void _save() {
    final store = _store;
    if (store != null) {
      unawaited(store.save(_settings));
    }
  }
}
