import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 한국형 모던 모바일 디자인 토큰 (라이트 · 다크 모드 완벽 대응)
class AppColors {
  static bool _isDark = false;

  static bool get isDark => _isDark;

  static void setDark(bool value) {
    _isDark = value;
  }

  /// 현재 BuildContext의 Theme brightness와 동기화하며 테마 변경 시 자동 리빌드를 구독합니다.
  static bool sync(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    _isDark = dark;
    return dark;
  }

  static Color get canvas =>
      _isDark ? const Color(0xFF101318) : const Color(0xFFF3F5F8);
  static Color get surface =>
      _isDark ? const Color(0xFF1A1F27) : Colors.white;
  static Color get surfaceSubtle =>
      _isDark ? const Color(0xFF242B35) : const Color(0xFFF7F8FA);
  static Color get surfaceElevated =>
      _isDark ? const Color(0xFF2C3440) : Colors.white;

  static Color get primary =>
      _isDark ? const Color(0xFF4593FC) : const Color(0xFF3182F6);
  static Color get primaryDark =>
      _isDark ? const Color(0xFF78B3FF) : const Color(0xFF1B64DA);
  static Color get primarySoft =>
      _isDark ? const Color(0xFF1B2B44) : const Color(0xFFE8F3FF);

  static Color get ink =>
      _isDark ? const Color(0xFFF2F4F8) : const Color(0xFF191F28);
  static Color get onInk =>
      _isDark ? const Color(0xFF101318) : Colors.white;
  static Color get subInk =>
      _isDark ? const Color(0xFFB0B8C1) : const Color(0xFF4E5968);
  static Color get muted =>
      _isDark ? const Color(0xFF7A8594) : const Color(0xFF8B95A1);
  static Color get line =>
      _isDark ? const Color(0xFF2F3744) : const Color(0xFFE5E8EB);
  static Color get lineLight =>
      _isDark ? const Color(0xFF242B35) : const Color(0xFFF2F4F6);

  static Color get green =>
      _isDark ? const Color(0xFF15C4A3) : const Color(0xFF00A889);
  static Color get greenSoft =>
      _isDark ? const Color(0xFF132E2B) : const Color(0xFFE6F8F4);

  static Color get red =>
      _isDark ? const Color(0xFFFF616D) : const Color(0xFFF04452);
  static Color get redSoft =>
      _isDark ? const Color(0xFF351B21) : const Color(0xFFFFEEF0);

  static Color get amber =>
      _isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
  static Color get amberSoft =>
      _isDark ? const Color(0xFF332715) : const Color(0xFFFFF8EB);
}

extension KoreanWordBreak on String {
  /// 한글 단어가 글자 중간(예: '공항버 / 스')에서 끊기지 않고
  /// 반드시 띄어쓰기(어절) 단위로 자연스럽게 내려쓰기 되도록 처리합니다.
  String get keepAll {
    if (isEmpty) return this;
    return split(' ')
        .map((word) => word.split('').join('\u2060'))
        .join(' ');
  }
}

class AppTheme {
  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final canvas = isDark ? const Color(0xFF101318) : const Color(0xFFF3F5F8);
    final surface = isDark ? const Color(0xFF1A1F27) : Colors.white;
    final primary = isDark ? const Color(0xFF4593FC) : const Color(0xFF3182F6);
    final ink = isDark ? const Color(0xFFF2F4F8) : const Color(0xFF191F28);
    final subInk = isDark ? const Color(0xFFB0B8C1) : const Color(0xFF4E5968);
    final muted = isDark ? const Color(0xFF7A8594) : const Color(0xFF8B95A1);
    final lineLight =
        isDark ? const Color(0xFF242B35) : const Color(0xFFF2F4F6);

    final baseScheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      surface: surface,
      onSurface: ink,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: canvas,
      colorScheme: baseScheme,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: ink),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor:
            isDark ? const Color(0xFF1B2B44) : const Color(0xFFE8F3FF),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? primary : muted,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 17.5,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: TextStyle(
          color: subInk,
          fontSize: 13.5,
          height: 1.45,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: lineLight,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isDark ? const Color(0xFF2C3440) : const Color(0xFF191F28),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 테두리 과잉을 없앤 정갈한 소프트 카드 컨테이너
class CleanCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Border? border;
  final VoidCallback? onTap;

  const CleanCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.border,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: border,
      ),
      child: child,
    );

    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: box,
      ),
    );
  }
}

/// 정갈한 소프트 배지
class SoftBadge extends StatelessWidget {
  final String text;
  final Color? backgroundColor;
  final Color? textColor;

  const SoftBadge({
    super.key,
    required this.text,
    this.backgroundColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.primarySoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: textColor ?? AppColors.primaryDark,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}
