import 'dart:async';

import 'package:flutter/material.dart';
import '../controllers/trip_controller.dart';
import '../services/native_surface_service.dart';
import '../theme/app_theme.dart';
import 'checklist_tab.dart';
import 'home_timeline_tab.dart';
import 'onboarding_wizard_screen.dart';
import 'settings_tab.dart';
import 'transport_congestion_tab.dart';

class MainShellScreen extends StatefulWidget {
  final TripController controller;

  const MainShellScreen({super.key, required this.controller});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  bool _editingTrip = false;
  bool _hadActivePlan = false;
  int _vaultFocusToken = 0;
  StreamSubscription<NativeSurfaceDestination>? _routeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hadActivePlan = widget.controller.activePlan != null;
    widget.controller.addListener(_handleControllerChanged);
    _routeSub = NativeSurfaceService.instance.routeStream.listen(
      _applyNativeRoute,
    );
    unawaited(_checkInitialNativeRoute());
  }

  Future<void> _checkInitialNativeRoute() async {
    final initial = await NativeSurfaceService.instance.consumeInitialRoute();
    if (initial != null && mounted) {
      _applyNativeRoute(initial);
    }
  }

  void _applyNativeRoute(NativeSurfaceDestination destination) {
    if (!mounted) return;
    if (widget.controller.activePlan == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _editingTrip = false;
      switch (destination) {
        case NativeSurfaceDestination.timeline:
          _tabIndex = 0;
          break;
        case NativeSurfaceDestination.checklist:
          _tabIndex = 1;
          break;
        case NativeSurfaceDestination.vault:
          _tabIndex = 0;
          _vaultFocusToken++;
          break;
      }
    });
  }

  @override
  void didUpdateWidget(covariant MainShellScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      _hadActivePlan = widget.controller.activePlan != null;
      widget.controller.addListener(_handleControllerChanged);
    }
  }

  @override
  void dispose() {
    _routeSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.checkAndExpireIfEnded();
    }
  }

  void _handleControllerChanged() {
    final hasActive = widget.controller.activePlan != null;
    if (_hadActivePlan && !hasActive) {
      // 기존 여정이 종료·초기화되면 열린 모달을 닫고 새 여정 설정 초기 상태로 전환
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        setState(() {
          _editingTrip = false;
          _tabIndex = 0;
        });
      }
    }
    _hadActivePlan = hasActive;
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);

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
            child: Text(
              '여정 변경',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppColors.subInk,
              ),
            ),
          ),
          IconButton(
            tooltip: '설정',
            icon: Icon(
              _tabIndex == 3
                  ? Icons.settings_rounded
                  : Icons.settings_outlined,
              color: _tabIndex == 3 ? AppColors.primary : AppColors.subInk,
            ),
            onPressed: () => setState(() => _tabIndex = 3),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          HomeTimelineTab(
            controller: widget.controller,
            vaultFocusToken: _vaultFocusToken,
            onNavigateToChecklist: () => setState(() => _tabIndex = 1),
            onNavigateToTransport: () => setState(() => _tabIndex = 2),
          ),
          ChecklistTab(controller: widget.controller),
          TransportCongestionTab(controller: widget.controller),
          SettingsTab(
            controller: widget.controller,
            onEditTrip: () => setState(() => _editingTrip = true),
            onShowPrivacyPolicy: () => _showPrivacyPolicySheet(context),
            onResetTrip: () => _confirmAndResetTrip(context),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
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
            NavigationDestination(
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
                child: Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.muted,
                ),
              ),
              selectedIcon: Badge(
                isLabelVisible: undoneCount > 0,
                backgroundColor: AppColors.primary,
                label: Text('$undoneCount'),
                child: Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.primary,
                ),
              ),
              label: '체크리스트',
            ),
            NavigationDestination(
              icon: Icon(Icons.directions_bus_outlined, color: AppColors.muted),
              selectedIcon: Icon(
                Icons.directions_bus_rounded,
                color: AppColors.primary,
              ),
              label: '교통 · 혼잡도',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined, color: AppColors.muted),
              selectedIcon: Icon(
                Icons.settings_rounded,
                color: AppColors.primary,
              ),
              label: '설정',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndResetTrip(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) {
        AppColors.sync(dCtx);
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            '출국 여정을 초기화할까요?',
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          content: Text(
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
        );
      },
    );
    if (confirmed == true) {
      await widget.controller.resetTrip();
      if (mounted) {
        setState(() => _tabIndex = 0);
      }
    }
  }

  void _showPrivacyPolicySheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        AppColors.sync(ctx);
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.76,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 14, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '공항가는길 개인정보처리방침',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: Icon(Icons.close, color: AppColors.subInk),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
                    child: Text(
                      '시행일자: 2026년 12월 30일\n\n'
                      '\'공항가는길\'(패키지명: com.waytoairport)은 별도의 회원가입이나 로그인 없이 모든 기능을 제공하며 이용자의 개인정보를 외부 서버로 수집·전송·저장하지 않습니다.\n\n'
                      '1. 데이터 보관 방식\n'
                      '• 입력하신 출국 항공편 일정, 선택한 공항버스 정류장, 체크리스트 내역, 보관함에 직접 추가한 모바일 탑승권 이미지 및 사전입국신고서 파일(PDF·이미지·링크)은 오직 사용자의 스마트폰 기기 내부 로컬 저장소에만 보관됩니다.\n\n'
                      '2. 제3자 제공 및 외부 링크\n'
                      '• 사용자의 개인 데이터를 제3자와 공유하거나 판매하지 않습니다.\n'
                      '• 인천국제공항 출발 운항편, 공항버스 노선·시간표, 출국장 대기 현황 표시를 위해 읽기 전용 공개 공공데이터만을 조회합니다.\n'
                      '• 항공사 체크인, 공식 입국신고서 사이트, eSIM 안내 등 외부 웹페이지 링크 이동 시 해당 외부 서비스의 정책이 적용됩니다.\n\n'
                      '3. 기기 권한 및 데이터 삭제\n'
                      '• 알림 권한(선택): 출국 역산 일정에 맞춘 로컬 푸시 알림 표시용으로만 사용됩니다.\n'
                      '• 파일 선택: 시스템 기본 선택기를 통해 사용자가 직접 고른 탑승권·서류 파일만 기기 내부 보관함에 복사합니다.\n'
                      '• [여정 및 예약 알림 초기화] 실행 또는 앱 삭제 시 기기 내 모든 데이터가 즉시 영구 삭제됩니다.\n\n'
                      '4. 문의처\n'
                      '• 이메일: epiphanyan@gmail.com',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.subInk,
                        height: 1.55,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
