import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../theme/app_theme.dart';
import '../utils/link_launcher.dart';

class ChecklistTab extends StatefulWidget {
  final TripController controller;

  const ChecklistTab({super.key, required this.controller});

  @override
  State<ChecklistTab> createState() => _ChecklistTabState();
}

class _ChecklistTabState extends State<ChecklistTab> {
  static const List<String> _customCategories = [
    '준비물',
    '서류·여권',
    '수하물',
    '환전·결제',
    '의약품',
    '전자기기',
    '기타',
  ];

  ChecklistStage? _selectedFilter;
  ChecklistStage _newItemStage = ChecklistStage.departureDay;
  String _newItemCategory = '준비물';
  final TextEditingController _addCtrl = TextEditingController();

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  void _submitNewTodo() {
    final text = _addCtrl.text.trim();
    if (text.isEmpty) return;
    widget.controller.addCustomChecklistItem(
      title: text,
      stage: _newItemStage,
      categoryTag: _newItemCategory,
    );
    _addCtrl.clear();
    FocusScope.of(context).unfocus();
  }

  void _openEditCustomCategorySheet(ChecklistItem item) {
    ChecklistStage tempStage = item.stage;
    String tempCategory = _customCategories.contains(item.tag)
        ? item.tag
        : _customCategories.first;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            AppColors.sync(ctx);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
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
                      item.title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '확인할 시점 (단계)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.subInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: ChecklistStage.values.map((st) {
                        final active = tempStage == st;
                        return GestureDetector(
                          onTap: () => setModalState(() => tempStage = st),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.primarySoft
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active
                                    ? AppColors.primary
                                    : Colors.transparent,
                                width: 1.3,
                              ),
                            ),
                            child: Text(
                              st.label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: active
                                    ? AppColors.primaryDark
                                    : AppColors.subInk,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '카테고리 분류',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.subInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _customCategories.map((cat) {
                        final active = tempCategory == cat;
                        return GestureDetector(
                          onTap: () => setModalState(() => tempCategory = cat),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.ink
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: active
                                    ? AppColors.onInk
                                    : AppColors.subInk,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: () {
                          widget.controller.updateCustomChecklistCategory(
                            itemId: item.id,
                            stage: tempStage,
                            categoryTag: tempCategory,
                          );
                          Navigator.pop(ctx);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          '카테고리 변경 저장',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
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
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    AppColors.sync(context);
    final plan = widget.controller.activePlan!;
    final all = plan.checklist;
    final doneCount = all.where((e) => e.isDone).length;
    final totalCount = all.length;
    final progress = totalCount == 0 ? 0.0 : doneCount / totalCount;

    final roamingUndone = all.any(
      (e) => e.id == 'core_roaming' && !e.isDone,
    );

    final filtered = _selectedFilter == null
        ? all
        : all.where((e) => e.stage == _selectedFilter).toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              // 상단 달성 현황 카드
              CleanCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '출국 준비 현황',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${plan.countryTag} · ${plan.companionTag} 맞춤 리스트',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.subInk,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '$doneCount / $totalCount',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor: AppColors.surfaceSubtle,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // eSIM 미완료 시 유심사 제휴 카드
              if (roamingUndone) ...[
                CleanCard(
                  color: AppColors.primarySoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 15,
                  ),
                  onTap: () => LinkLauncher.open(
                    context,
                    AppConfig.usimsaAffiliateUrl,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '해외 데이터 로밍 · eSIM 준비하셨나요?',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '유심사에서 여행지 eSIM을 공항 가기 전 간편하게 구매할 수 있어요'
                                  .keepAll,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.subInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.primaryDark,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // 시기별 커스텀 필 필터
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _stagePill(null, '전체 $totalCount'),
                    const SizedBox(width: 8),
                    ...ChecklistStage.values.map((st) {
                      final cnt = all.where((e) => e.stage == st).length;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _stagePill(st, '${st.label} $cnt'),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 체크리스트 카드
              CleanCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(
                          child: Text(
                            '등록된 항목이 없어요.',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          indent: 52,
                          color: AppColors.lineLight,
                        ),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final isUserCustom = item.id.startsWith('user_');
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GestureDetector(
                                  onTap: () => widget.controller
                                      .toggleChecklistItem(item.id),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    width: 24,
                                    height: 24,
                                    margin: const EdgeInsets.only(top: 1),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: item.isDone
                                          ? AppColors.primary
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: item.isDone
                                            ? AppColors.primary
                                            : AppColors.line,
                                        width: 2,
                                      ),
                                    ),
                                    child: item.isDone
                                        ? const Icon(
                                            Icons.check_rounded,
                                            size: 15,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      GestureDetector(
                                        onTap: () => widget.controller
                                            .toggleChecklistItem(item.id),
                                        child: Text(
                                          item.title.keepAll,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.4,
                                            decoration: item.isDone
                                                ? TextDecoration.lineThrough
                                                : null,
                                            color: item.isDone
                                                ? AppColors.muted
                                                : AppColors.ink,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      GestureDetector(
                                        onTap: isUserCustom
                                            ? () => _openEditCustomCategorySheet(
                                                  item,
                                                )
                                            : null,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _tagLabel(item),
                                            const SizedBox(width: 8),
                                            Text(
                                              item.stage.label,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                            if (isUserCustom) ...[
                                              const SizedBox(width: 4),
                                              Icon(
                                                Icons.edit_outlined,
                                                size: 12,
                                                color: AppColors.muted,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (item.hasLink) ...[
                                        const SizedBox(height: 10),
                                        _buildActionLinkButton(context, item),
                                      ],
                                    ],
                                  ),
                                ),
                                if (isUserCustom)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: AppColors.muted,
                                    ),
                                    onPressed: () => widget.controller
                                        .removeChecklistItem(item.id),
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

        // 하단 개인 준비물 추가 바 (확인 단계 + 카테고리 선택 지원)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.lineLight)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. 시점(단계) + 카테고리 선택 가로 스크롤 바
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ...ChecklistStage.values.map((st) {
                      final active = _newItemStage == st;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: GestureDetector(
                          onTap: () => setState(() => _newItemStage = st),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.primarySoft
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: active
                                    ? AppColors.primary
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              st.label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: active
                                    ? AppColors.primaryDark
                                    : AppColors.subInk,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    Container(
                      width: 1,
                      height: 16,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      color: AppColors.line,
                    ),
                    ..._customCategories.map((cat) {
                      final active = _newItemCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: GestureDetector(
                          onTap: () => setState(() => _newItemCategory = cat),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.ink
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: active
                                    ? AppColors.onInk
                                    : AppColors.subInk,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _addCtrl,
                      style: TextStyle(fontSize: 14, color: AppColors.ink),
                      decoration: InputDecoration(
                        hintText:
                            '[${_newItemStage.label} · $_newItemCategory] 항목 추가',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                        filled: true,
                        fillColor: AppColors.surfaceSubtle,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _submitNewTodo(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 44,
                    child: FilledButton(
                      onPressed: _submitNewTodo,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ink,
                        foregroundColor: AppColors.onInk,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        '추가',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionLinkButton(BuildContext context, ChecklistItem item) {
    final label = item.linkLabel ?? '바로가기';
    final highlight = item.isHighlightLink || item.id == 'core_checkin';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => LinkLauncher.open(context, item.linkUrl!),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: highlight ? AppColors.primarySoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: highlight ? AppColors.primaryDark : AppColors.subInk,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              Icons.open_in_new_rounded,
              size: 13,
              color: highlight ? AppColors.primaryDark : AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _stagePill(ChecklistStage? stage, String label) {
    final selected = _selectedFilter == stage;
    return GestureDetector(
      onTap: () => setState(() {
        _selectedFilter = stage;
        if (stage != null) {
          _newItemStage = stage;
        }
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.surface,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.onInk : AppColors.subInk,
          ),
        ),
      ),
    );
  }

  Widget _tagLabel(ChecklistItem item) {
    final cleanTag = item.tag
        .replaceAll(
          RegExp(
            r'[\u{1F1E6}-\u{1F1FF}\u{1F300}-\u{1FAFF}✨]|\s+',
            unicode: true,
          ),
          ' ',
        )
        .trim();

    Color bg = AppColors.surfaceSubtle;
    Color fg = AppColors.subInk;
    if (item.isUrgent) {
      bg = AppColors.redSoft;
      fg = AppColors.red;
    } else if (item.isHighlightLink || item.id == 'core_checkin') {
      bg = AppColors.primarySoft;
      fg = AppColors.primaryDark;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        cleanTag.isEmpty ? item.tag : cleanTag,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
