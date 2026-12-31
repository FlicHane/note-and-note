import 'package:flutter/cupertino.dart';

/// Fluent 浅色主题的颜色 token。
///
/// 只有 [primary] 是品牌色；[caution]、[error]、[success] 只用于状态。
class FluentColors {
  const FluentColors._();

  static const Color primary = Color(0xFF0078D4);
  static const Color primaryHover = Color(0xFF106EBE);
  static const Color primaryPressed = Color(0xFF005A9E);
  static const Color primarySoft = Color(0xFFDEECF9);
  static const Color error = Color(0xFFE81123);
  static const Color errorHover = Color(0xFFC50F1F);
  static const Color errorSoft = Color(0xFFFDE7E9);
  static const Color caution = Color(0xFFFFB900);
  static const Color success = Color(0xFF00CC6A);

  static const Color textPrimary = Color(0xFF201F1E);
  static const Color textSecondary = Color(0xFF605E5C);
  static const Color textDisabled = Color(0xFFA19F9D);

  static const Color page = Color(0xFFF3F2F1);
  static const Color white = Color(0xFFFFFFFF);
  static const Color transparent = Color(0x00000000);
  static const Color subtleFill = Color(0xFFEDEBE9);
  static const Color border = Color(0xFFD1D1D1);
  static const Color borderHover = Color(0xFFB3B0AD);
  static const Color divider = Color(0xFFE1DFDD);

  static Color transparentOf(Color color) => color.withValues(alpha: 0);

  /// 亚克力：白 70%，hover 升到 85%。
  static const Color acrylicFill = Color(0xB3FFFFFF);
  static const Color acrylicFillHover = Color(0xD9FFFFFF);
  static const Color acrylicStroke = Color(0x4DFFFFFF);
  static const Color acrylicStrokeHover = Color(0x80FFFFFF);

  /// 浮层：白 85%，白 40% 描边。
  static const Color flyoutFill = Color(0xD9FFFFFF);
  static const Color flyoutStroke = Color(0x66FFFFFF);
  static const Color hoverWhite = Color(0x80FFFFFF);

  static const Color gridDot = Color(0xFFD2D0CE);
  static const Color relationLine = Color(0xFFA19F9D);
  static const Color relationArrow = Color(0xFF8A8886);
  static const Color parentBorder = Color(0x8C0078D4);
  static const Color doneCard = Color(0xFFF8F7F6);

  /// 画布卡片按“文字底色”呈现：默认、悬停、编辑/拖动、完成四种状态。
  static const Color noteFill = Color(0xFFE7E3DD);
  static const Color noteFillHover = Color(0xFFDCD7CF);
  static const Color noteFillActive = Color(0xFFD6E7F6);
  static const Color noteFillDone = Color(0xFFECE9E5);
  static const Color noteFillDoneHover = Color(0xFFE2DED8);
}

/// 圆角：按钮与输入框 2、菜单项 4、卡片与浮层 8、胶囊 999。
class FluentRadius {
  const FluentRadius._();

  static const double control = 2;
  static const double menuItem = 4;
  static const double card = 8;
  static const double pill = 999;
}

/// 4px 间距网格。
class FluentSpacing {
  const FluentSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
  static const double huge = 64;
  static const double section = 96;
}

class FluentLayout {
  const FluentLayout._();

  static const double pageMaxWidth = 1200;
  static const double formMaxWidth = 640;
  static const double pagePadding = 24;
  static const double sectionGap = 32;
}

class FluentBlur {
  const FluentBlur._();

  static const double acrylic = 20;
  static const double flyout = 30;
}

/// 动效 150–250ms，强调响应而不是表演。
class FluentMotion {
  const FluentMotion._();

  static const Duration fast = Duration(milliseconds: 150);
  static const Duration standard = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 250);
  static const Curve curve = Curves.easeOut;

  /// 系统开启“减少动态效果”时返回零时长。
  static Duration of(BuildContext context, Duration duration) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
  }
}

class FluentShadows {
  const FluentShadows._();

  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0A000000), offset: Offset(0, 2), blurRadius: 4),
    BoxShadow(color: Color(0x14000000), offset: Offset(0, 8), blurRadius: 16),
  ];

  static const List<BoxShadow> cardHover = [
    BoxShadow(color: Color(0x0F000000), offset: Offset(0, 4), blurRadius: 8),
    BoxShadow(color: Color(0x24000000), offset: Offset(0, 16), blurRadius: 32),
  ];

  static const List<BoxShadow> flyout = [
    BoxShadow(color: Color(0x1F000000), offset: Offset(0, 8), blurRadius: 24),
  ];

  static const List<BoxShadow> button = [
    BoxShadow(color: Color(0x4D0078D4), offset: Offset(0, 2), blurRadius: 4),
  ];

  static const List<BoxShadow> buttonHover = [
    BoxShadow(color: Color(0x660078D4), offset: Offset(0, 4), blurRadius: 8),
  ];

  static const List<BoxShadow> dangerButton = [
    BoxShadow(color: Color(0x4DE81123), offset: Offset(0, 2), blurRadius: 4),
  ];

  static const List<BoxShadow> dangerButtonHover = [
    BoxShadow(color: Color(0x66E81123), offset: Offset(0, 4), blurRadius: 8),
  ];

  static const List<BoxShadow> anchor = [
    BoxShadow(color: Color(0x1F000000), offset: Offset(0, 1), blurRadius: 2),
  ];
}

/// 字号与行高。字重只用 400 和 600；字体族由主题与字体设置统一提供。
class FluentType {
  const FluentType._();

  static const String fontFamily = 'Segoe UI Variable';
  static const List<String> fontFallback = [
    'Segoe UI',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
  ];

  static const TextStyle display = TextStyle(
    fontSize: 68,
    fontWeight: FontWeight.w600,
    height: 1.1,
    letterSpacing: -0.68,
  );

  static const TextStyle headingLarge = TextStyle(
    fontSize: 40,
    fontWeight: FontWeight.w600,
    height: 1.15,
  );

  static const TextStyle heading = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  static const TextStyle subheading = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );

  static const TextStyle bodyLarge = TextStyle(fontSize: 16, height: 1.55);

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.55,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  static const TextStyle label = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.4,
    letterSpacing: 0.24,
  );

  static const TextStyle button = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  /// 卡片正文：15px 与字体设置页的字号缩放基准（15）一致。
  static const TextStyle cardText = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.42,
  );

  static const TextStyle mono = TextStyle(
    fontFamily: 'Consolas',
    fontSize: 12.5,
    height: 1.45,
  );
}

/// 常用表面装饰，供需要自己管理动画的组件（卡片、结果行）复用。
class FluentDecoration {
  const FluentDecoration._();

  static BoxDecoration solidCard({
    Color color = FluentColors.white,
    bool hovered = false,
    Border? border,
    double radius = FluentRadius.card,
    bool shadow = true,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border:
          border ??
          Border.all(
            color: hovered ? FluentColors.borderHover : FluentColors.border,
            width: 1,
          ),
      boxShadow: shadow
          ? (hovered ? FluentShadows.cardHover : FluentShadows.card)
          : null,
    );
  }

  static BoxDecoration acrylic({
    double radius = FluentRadius.card,
    bool hovered = false,
    BoxBorder? border,
  }) {
    return BoxDecoration(
      color: hovered ? FluentColors.acrylicFillHover : FluentColors.acrylicFill,
      borderRadius: BorderRadius.circular(radius),
      border:
          border ??
          Border.all(
            color: hovered
                ? FluentColors.acrylicStrokeHover
                : FluentColors.acrylicStroke,
            width: 1,
          ),
    );
  }

  static BoxDecoration flyout({
    double radius = FluentRadius.card,
    BoxBorder? border,
  }) {
    return BoxDecoration(
      color: FluentColors.flyoutFill,
      borderRadius: BorderRadius.circular(radius),
      border: border ?? Border.all(color: FluentColors.flyoutStroke, width: 1),
    );
  }
}
