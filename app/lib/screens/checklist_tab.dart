import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../controllers/trip_controller.dart';
import '../models/trip_models.dart';
import '../utils/link_launcher.dart';

class ChecklistTab extends StatefulWidget {
  final TripController controller;

  const ChecklistTab({super.key, required this.controller});

  @override
  State<ChecklistTab> createState() => _ChecklistTabState();
}

class _ChecklistTabState extends State<ChecklistTab> {
  ChecklistStage? _selectedFilter;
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
      stage: _selectedFilter ?? ChecklistStage.departureDay,
    );
    _addCtrl.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.controller.activePlan!;
    final all = plan.checklist;
    final doneCount = all.where((e) => e.isDone).length;
    final totalCount = all.length;
    final progress = totalCount == 0 ? 0.0 : doneCount / totalCount;
    final pct = (progress * 100).round();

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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            children: [
              // 상단 달성률 카드
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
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
                              '출국 준비 달성률 $pct%',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '맞춤 추천: #${plan.countryTag}  #${plan.companionTag}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF2563EB),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '$doneCount / $totalCount',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF2563EB),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 9,
                        backgroundColor: const Color(0xFFE5E7EB),
                        color: const Color(0xFF2563EB),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // eSIM / 유심 미완료 시 빠른 유심사 제휴 배너
              if (roamingUndone) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => LinkLauncher.open(
                    context,
                    AppConfig.usimsaAffiliateUrl,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEFF6FF), Color(0xFFE0F2FE)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF93C5FD)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.sim_card_download_outlined,
                          color: Color(0xFF1D4ED8),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '해외 eSIM · 유심 아직 준비 전이신가요?',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1E3A8A),
                                ),
                              ),
                              Text(
                                '유심사에서 여행 국가 eSIM을 공항 도착 전 간편하게 준비하세요.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF1D4ED8),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.open_in_new,
                          size: 17,
                          color: Color(0xFF1D4ED8),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // 시점 필터 칩
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip(null, '전체 ($totalCount)'),
                    const SizedBox(width: 6),
                    ...ChecklistStage.values.map((st) {
                      final cnt = all.where((e) => e.stage == st).length;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _filterChip(st, '${st.label} ($cnt)'),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 체크리스트 목록 (외부 공식 링크 및 유심사 제휴 버튼 연동)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: filtered.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            '해당 단계에 등록된 할 일이 없습니다.',
                            style: TextStyle(color: Color(0xFF9CA3AF)),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: Color(0xFFF3F4F6)),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Checkbox(
                                  value: item.isDone,
                                  activeColor: const Color(0xFF2563EB),
                                  onChanged: (_) => widget.controller
                                      .toggleChecklistItem(item.id),
                                ),
                                Expanded(
                                  child: InkWell(
                                    onTap: () => widget.controller
                                        .toggleChecklistItem(item.id),
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        top: 8,
                                        bottom: 4,
                                        right: 6,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              decoration: item.isDone
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                              color: item.isDone
                                                  ? const Color(0xFF9CA3AF)
                                                  : const Color(0xFF111827),
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              _tagBadge(item),
                                              Text(
                                                item.stage.label,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Color(0xFF9CA3AF),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (item.hasLink) ...[
                                            const SizedBox(height: 8),
                                            _buildActionLinkButton(
                                              context,
                                              item,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (item.id.startsWith('user_'))
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: Color(0xFF9CA3AF),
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

        // 하단 커스텀 준비물 추가 입력 바
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _addCtrl,
                  decoration: InputDecoration(
                    hintText: '+ 나만의 준비물 추가 (예: 고데기, 상비약)',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onSubmitted: (_) => _submitNewTodo(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _submitNewTodo,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('추가'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionLinkButton(BuildContext context, ChecklistItem item) {
    final label = item.linkLabel ?? '관련 사이트 바로가기';
    if (item.isHighlightLink) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => LinkLauncher.open(context, item.linkUrl!),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF2563EB),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.open_in_new, size: 13, color: Colors.white),
            ],
          ),
        ),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => LinkLauncher.open(context, item.linkUrl!),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.link, size: 14, color: Color(0xFF2563EB)),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF1E40AF),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.open_in_new, size: 12, color: Color(0xFF64748B)),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(ChecklistStage? stage, String label) {
    final selected = _selectedFilter == stage;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: const Color(0xFF111827),
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : const Color(0xFF4B5563),
      ),
      onSelected: (_) => setState(() => _selectedFilter = stage),
    );
  }

  Widget _tagBadge(ChecklistItem item) {
    Color bg = const Color(0xFFF3F4F6);
    Color fg = const Color(0xFF4B5563);
    if (item.isUrgent) {
      bg = const Color(0xFFFEF2F2);
      fg = const Color(0xFFDC2626);
    } else if (item.isCustom || item.isHighlightLink) {
      bg = const Color(0xFFEFF6FF);
      fg = const Color(0xFF2563EB);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        item.tag,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
