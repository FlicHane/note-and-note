import 'package:flutter/cupertino.dart';

import 'fluent_tokens.dart';

class FluentTheme {
  const FluentTheme._();

  static CupertinoThemeData light() {
    return const CupertinoThemeData(
      brightness: Brightness.light,
      primaryColor: FluentColors.primary,
      primaryContrastingColor: FluentColors.white,
      scaffoldBackgroundColor: FluentColors.page,
      barBackgroundColor: FluentColors.page,
      textTheme: CupertinoTextThemeData(
        primaryColor: FluentColors.textPrimary,
        textStyle: TextStyle(
          color: FluentColors.textPrimary,
          fontFamily: FluentType.fontFamily,
          fontFamilyFallback: FluentType.fontFallback,
          fontSize: 14,
          height: 1.55,
        ),
      ),
    );
  }
}
