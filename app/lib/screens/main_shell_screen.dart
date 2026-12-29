import 'package:flutter/material.dart';
import '../controllers/trip_controller.dart';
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
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          '✈️ 공항가는길',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18.5),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => setState(() => _editingTrip = true),
            icon: const Icon(Icons.edit_calendar, size: 17),
            label: const Text(
              '여정 수정',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
          ),
          IconButton(
            tooltip: '여정 초기화',
            icon: const Icon(Icons.more_vert),
            onPressed: () => _openMenuSheet(context),
          ),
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFDBEAFE),
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule, color: Color(0xFF1D4ED8)),
            label: '타임라인',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: undoneCount > 0,
              label: Text('$undoneCount'),
              child: const Icon(Icons.checklist_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: undoneCount > 0,
              label: Text('$undoneCount'),
              child: const Icon(Icons.checklist, color: Color(0xFF1D4ED8)),
            ),
            label: '체크리스트',
          ),
          const NavigationDestination(
            icon: Icon(Icons.directions_bus_outlined),
            selectedIcon: Icon(Icons.directions_bus, color: Color(0xFF1D4ED8)),
            label: '교통·혼잡도',
          ),
        ],
      ),
    );
  }

  void _openMenuSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.edit_calendar,
                  color: Color(0xFF2563EB),
                ),
                title: const Text(
                  '출국 여정 다시 설정하기',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('항공편 시각·공항버스 노선·여행 국가 변경'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _editingTrip = true);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_forever, color: Colors.red),
                title: const Text(
                  '현재 여정 및 예약 알림 초기화',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.red,
                  ),
                ),
                subtitle: const Text('저장된 여정과 로컬 알림을 모두 지웁니다.'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await widget.controller.resetTrip();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
