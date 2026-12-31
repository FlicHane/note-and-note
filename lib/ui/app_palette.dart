import 'package:flutter/cupertino.dart';

import 'fluent/fluent_tokens.dart';

/// 现有调用点沿用的调色板名称，值统一指向 Fluent token。
class AppPalette {
  const AppPalette._();

  static const Color paper = FluentColors.page;
  static const Color panel = FluentColors.subtleFill;
  static const Color card = FluentColors.white;
  static const Color ink = FluentColors.textPrimary;
  static const Color muted = FluentColors.textSecondary;
  static const Color line = FluentColors.border;
  static const Color accent = FluentColors.primary;
  static const Color accentSoft = FluentColors.primarySoft;
  static const Color danger = FluentColors.error;
  static const Color success = FluentColors.success;
  static const Color dot = FluentColors.gridDot;
  static const Color parentBorder = FluentColors.parentBorder;
  static const Color treeLine = FluentColors.relationLine;
  static const Color arrow = FluentColors.relationArrow;
  static const Color arrowActive = FluentColors.primary;
  static const Color surfaceStrong = FluentColors.white;
  static const Color doneCard = FluentColors.doneCard;
  static const Color noteFill = FluentColors.noteFill;
  static const Color noteFillHover = FluentColors.noteFillHover;
  static const Color noteFillActive = FluentColors.noteFillActive;
  static const Color noteFillDone = FluentColors.noteFillDone;
  static const Color noteFillDoneHover = FluentColors.noteFillDoneHover;
}
