import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../theme/app_theme.dart';
import '../widgets/schedule_time_edit_sheet.dart';

class SettingsTab extends StatelessWidget {
  final TripController controller;
  final VoidCallback onEditTrip;
  final VoidCallback onShowPrivacyPolicy;
  final Future<void> Function() onResetTrip;

  const SettingsTab({
    super.key,
    required this.controller,
    required this.onEditTrip,
    required this.onShowPrivacyPolicy,
    required this.onResetTrip,
  });

  String _themeModeBadgeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return '라이트 모드';
      case ThemeMode.dark:
        return '다크 모드';
      case ThemeMode.system:
        return '시스템 설정';
    }
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final plan = controller.activePlan;
    final schedule = controller.schedule;
    final alerts = schedule?.alerts ?? const <ScheduledAlertItem>[];
    final enabledAlertCount = alerts.where((a) => a.enabled).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      children: [
        // 1. 화면 테마 (다크 모드 설정) 카드
        CleanCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '화면 테마',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  SoftBadge(
                    text: _themeModeBadgeLabel(controller.themeMode),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                '새벽 공항버스 이동이나 야간 일정 확인 시 다크 모드를 켜면 눈의 피로를 줄일 수 있어요.'
                    .keepAll,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.subInk,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              _themeOptionTile(
                icon: Icons.brightness_auto_rounded,
                title: '시스템 설정 따르기',
                subtitle: '스마트폰의 기본 라이트 · 다크 설정에 맞춰 자동 전환',
                selected: controller.themeMode == ThemeMode.system,
                onTap: () => controller.setThemeMode(ThemeMode.system),
              ),
              const SizedBox(height: 8),
              _themeOptionTile(
                icon: Icons.light_mode_rounded,
                title: '라이트 모드',
                subtitle: '밝고 선명한 기본 화면으로 고정',
                selected: controller.themeMode == ThemeMode.light,
                onTap: () => controller.setThemeMode(ThemeMode.light),
              ),
              const SizedBox(height: 8),
              _themeOptionTile(
                icon: Icons.dark_mode_rounded,
                title: '다크 모드',
                subtitle: '어두운 환경에서도 눈이 편안한 화면으로 고정',
                selected: controller.themeMode == ThemeMode.dark,
                onTap: () => controller.setThemeMode(ThemeMode.dark),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. 알림 설정 카드
        if (plan != null && schedule != null) ...[
          CleanCard(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '알림 설정',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '잠금화면 · 상태바 실시간 진행 브리핑',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '출발 24시간 전부터 다음 일정을 안내하며, 출국 당일(6시간 전~이륙)에는 4단계 진행 바와 [탑승권·QR 열기] 바로가기를 표시합니다.'
                                  .keepAll,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.subInk,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: plan.ongoingBannerEnabled,
                        activeTrackColor: AppColors.primary,
                        onChanged: (v) => controller.toggleOngoingBanner(v),
                      ),
                    ],
                  ),
                ),
                Divider(height: 14, color: AppColors.lineLight),
                _actionRow(
                  icon: Icons.notifications_active_outlined,
                  title: '시점별 푸시 알림 관리',
                  subtitle: '온라인 체크인 · 집 출발 등 $enabledAlertCount / ${alerts.length}개 알림 켜짐',
                  onTap: () => _showAlertsSheet(context, schedule),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 3. 출국 여정 관리 카드
          CleanCard(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '출국 여정 관리',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                _actionRow(
                  icon: Icons.schedule_rounded,
                  title: '항공편 · 버스 시각 빠른 수정',
                  subtitle: '이륙 시각, 터미널, 버스 탑승 시각 및 도보 시간 조정',
                  onTap: () => ScheduleTimeEditSheet.show(
                    context,
                    controller: controller,
                  ),
                ),
                Divider(height: 12, color: AppColors.lineLight),
                _actionRow(
                  icon: Icons.edit_calendar_rounded,
                  title: '출국 여정 다시 설정',
                  subtitle: '항공편 조회, 공항버스 노선, 여행 지역 처음부터 변경',
                  onTap: onEditTrip,
                ),
                Divider(height: 12, color: AppColors.lineLight),
                _actionRow(
                  icon: Icons.delete_outline_rounded,
                  title: '여정 및 예약 알림 초기화',
                  subtitle: '저장된 일정과 체크리스트, 보관 서류 및 알림 삭제',
                  destructive: true,
                  onTap: onResetTrip,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 4. 앱 정보 · 개인정보 보호 카드
        CleanCard(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '앱 정보 · 개인정보 보호',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),
              _actionRow(
                icon: Icons.privacy_tip_outlined,
                title: '개인정보처리방침',
                subtitle: '외부 서버 수집 없는 기기 내부 로컬 저장 원칙 안내',
                onTap: onShowPrivacyPolicy,
              ),
              Divider(height: 14, color: AppColors.lineLight),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '앱 버전',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.subInk,
                      ),
                    ),
                    Text(
                      '1.0.0',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _themeOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primary.withValues(alpha: 0.16)
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                icon,
                size: 20,
                color: selected ? AppColors.primary : AppColors.subInk,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      color: selected ? AppColors.primaryDark : AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle.keepAll,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.subInk,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 21,
              color: selected ? AppColors.primary : AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final titleColor = destructive ? AppColors.red : AppColors.ink;
    final iconColor = destructive ? AppColors.red : AppColors.subInk;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 21, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle.keepAll,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.subInk,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }

  void _showAlertsSheet(BuildContext context, ReverseSchedule schedule) {
    final dtFmt = DateFormat('M월 d일 HH:mm');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return ListenableBuilder(
          listenable: controller,
          builder: (sheetCtx, _) {
            AppColors.sync(sheetCtx);
            final currentSchedule = controller.schedule ?? schedule;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppColors.line,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    Text(
                      '시점별 푸시 알림 설정',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '출국 일정에 맞춰 필요한 순간에만 푸시 알림을 보내 드립니다.'
                          .keepAll,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.subInk,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: currentSchedule.alerts.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: AppColors.lineLight),
                        itemBuilder: (_, idx) {
                          final a = currentSchedule.alerts[idx];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        a.title.keepAll,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        dtFmt.format(a.scheduledAt),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.muted,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: a.enabled,
                                  activeTrackColor: AppColors.primary,
                                  onChanged: (_) =>
                                      controller.toggleAlert(a.key),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
