import 'package:flutter/material.dart';
import '../controllers/trip_controller.dart';
import '../theme/app_theme.dart';
import 'checklist_tab.dart';
import 'home_timeline_tab.dart';
import 'onboarding_wizard_screen.dart';
import 'transport_congestion_tab.dart';

class MainShellScreen extends StatefulWidget {
  final TripController controller;

  const MainShellScreen({super.key, required this.controller});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _tabIndex = 0;
  bool _editingTrip = false;

  @override
  Widget build(BuildContext context) {
    if (_editingTrip || widget.controller.activePlan == null) {
      return OnboardingWizardScreen(
        controller: widget.controller,
        onCancelEdit: widget.controller.activePlan != null
            ? () => setState(() => _editingTrip = false)
            : null,
      );
    }

    final plan = widget.controller.activePlan!;
    final undoneCount = plan.checklist.where((e) => !e.isDone).length;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: const Text('공항가는길'),
        actions: [
          TextButton(
            onPressed: () => setState(() => _editingTrip = true),
            child: const Text(
              '여정 변경',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppColors.subInk,
              ),
            ),
          ),
          IconButton(
            tooltip: '더보기',
            icon: const Icon(Icons.more_horiz_rounded, color: AppColors.subInk),
            onPressed: () => _openMenuSheet(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          HomeTimelineTab(
            controller: widget.controller,
            onNavigateToChecklist: () => setState(() => _tabIndex = 1),
            onNavigateToTransport: () => setState(() => _tabIndex = 2),
          ),
          ChecklistTab(controller: widget.controller),
          TransportCongestionTab(controller: widget.controller),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.lineLight)),
        ),
        child: NavigationBar(
          height: 64,
          selectedIndex: _tabIndex,
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppColors.primarySoft,
          onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.schedule_rounded, color: AppColors.muted),
              selectedIcon: Icon(
                Icons.schedule_rounded,
                color: AppColors.primary,
              ),
              label: '일정',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: undoneCount > 0,
                backgroundColor: AppColors.primary,
                label: Text('$undoneCount'),
                child: const Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.muted,
                ),
              ),
              selectedIcon: Badge(
                isLabelVisible: undoneCount > 0,
                backgroundColor: AppColors.primary,
                label: Text('$undoneCount'),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.primary,
                ),
              ),
              label: '체크리스트',
            ),
            const NavigationDestination(
              icon: Icon(Icons.directions_bus_outlined, color: AppColors.muted),
              selectedIcon: Icon(
                Icons.directions_bus_rounded,
                color: AppColors.primary,
              ),
              label: '교통 · 혼잡도',
            ),
          ],
        ),
      ),
    );
  }

  void _openMenuSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.edit_calendar_rounded,
                    color: AppColors.ink,
                  ),
                  title: const Text(
                    '출국 여정 다시 설정',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  subtitle: const Text('항공편 시각, 공항버스 노선, 여행 지역 변경'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _editingTrip = true);
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.red,
                  ),
                  title: const Text(
                    '여정 및 예약 알림 초기화',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.red,
                    ),
                  ),
                  subtitle: const Text('저장된 일정과 예약된 알림을 모두 지웁니다'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        backgroundColor: AppColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        title: const Text(
                          '출국 여정을 초기화할까요?',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        content: const Text(
                          '저장된 출국 일정, 체크리스트 진행 내역, 보관 서류와 예약된 알림이 모두 삭제됩니다.',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.subInk,
                            height: 1.45,
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: const Text('취소'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dCtx, true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.red,
                            ),
                            child: const Text('초기화'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await widget.controller.resetTrip();
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
