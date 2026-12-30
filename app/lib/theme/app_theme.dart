import 'package:flutter/material.dart';

/// 한국형 모던 모바일 디자인 토큰 (정갈한 여백 · 명확한 위계 · 어절 단위 한글 줄바꿈)
class AppColors {
  static const Color canvas = Color(0xFFF3F5F8);
  static const Color surface = Colors.white;
  static const Color surfaceSubtle = Color(0xFFF7F8FA);

  static const Color primary = Color(0xFF3182F6);
  static const Color primaryDark = Color(0xFF1B64DA);
  static const Color primarySoft = Color(0xFFE8F3FF);

  static const Color ink = Color(0xFF191F28);
  static const Color subInk = Color(0xFF4E5968);
  static const Color muted = Color(0xFF8B95A1);
  static const Color line = Color(0xFFE5E8EB);
  static const Color lineLight = Color(0xFFF2F4F6);

  static const Color green = Color(0xFF00A889);
  static const Color greenSoft = Color(0xFFE6F8F4);

  static const Color red = Color(0xFFF04452);
  static const Color redSoft = Color(0xFFFFEEF0);

  static const Color amber = Color(0xFFD97706);
  static const Color amberSoft = Color(0xFFFFF8EB);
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
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.canvas,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        surface: AppColors.surface,
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: AppColors.ink),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.lineLight,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF191F28),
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
  final Color color;
  final Border? border;
  final VoidCallback? onTap;

  const CleanCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color = AppColors.surface,
    this.border,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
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
  final Color backgroundColor;
  final Color textColor;

  const SoftBadge({
    super.key,
    required this.text,
    this.backgroundColor = AppColors.primarySoft,
    this.textColor = AppColors.primaryDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: textColor,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}
