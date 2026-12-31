import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../providers/app_provider.dart';
import '../services/global_api_queue.dart';
import '../widgets/shared_widgets.dart';

class CurriculumScreen extends StatefulWidget {
  const CurriculumScreen({super.key});
  @override
  State<CurriculumScreen> createState() => _CurriculumScreenState();
}

class _CurriculumScreenState extends State<CurriculumScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.read<AppProvider>();
      final cp = app.curriculumProvider;
      if (cp.courses.isEmpty && !cp.loading) {
        _refresh(forceRefresh: false);
      }
    });
  }

  Future<void> _refresh({bool forceRefresh = true}) async {
    final app = context.read<AppProvider>();
    final cp = app.curriculumProvider;
    await cp.syncCurriculum(
      forceRefresh: forceRefresh,
      priority: RequestPriority.high,
    );
    if (!mounted) return;

    if (cp.mandatoryCredits > 0) {
      await app.setCurriculumMandatoryCredits(cp.mandatoryCredits);
    }

    if (mounted && cp.error != null && cp.courses.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không làm mới được: ${cp.error}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  List<Widget> _buildLazyItems(
      Map<String, Map<String, List<Map<String, String>>>> grouped) {
    final items = <Widget>[];
    for (final khoiEntry in grouped.entries) {
      items.add(_KhoiHeader(
          title: khoiEntry.key.isEmpty ? 'Chung' : khoiEntry.key));
      items.add(const SizedBox(height: 8));
      for (final kyEntry in khoiEntry.value.entries) {
        items.add(_KyBadge(ky: kyEntry.key));
        items.add(const SizedBox(height: 8));
        for (final course in kyEntry.value) {
          items.add(_CourseCard(course: course));
        }
        items.add(const SizedBox(height: 4));
      }
      items.add(const SizedBox(height: 12));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final cp = context.watch<AppProvider>().curriculumProvider;
    final data = cp.courses;
    final loading = cp.loading;
    final error = cp.error;
    final grouped = cp.groupedCourses;
    final totalTinChi = cp.totalCredits;
    final lazyItems = data.isEmpty ? const <Widget>[] : _buildLazyItems(grouped);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: Column(
        children: [
          Container(
            color: AppTheme.surface.withOpacity(0.7),
            child: SafeArea(
                top: true,
                bottom: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(children: [
                    IconButton(
                      icon:
                          const Icon(Icons.arrow_back, color: AppTheme.primary),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('Chương trình đào tạo',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                      color: AppTheme.primary,
                                      fontWeight: FontWeight.w800)),
                          Text('CHUYÊN NGÀNH CHÍNH',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                      color: AppTheme.outline,
                                      letterSpacing: 1.5)),
                        ])),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded,
                          color: AppTheme.primary),
                      onPressed: loading ? null : () => _refresh(forceRefresh: true),
                    ),
                  ]),
                )),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _refresh(forceRefresh: true),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                if (loading && data.isEmpty)
                  const SliverFillRemaining(
                      child: Center(child: CircularProgressIndicator()))
                else if (error != null && data.isEmpty)
                  SliverFillRemaining(
                      child: Center(
                          child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline,
                            color: AppTheme.error, size: 48),
                        const SizedBox(height: 12),
                        const Text('Không tải được dữ liệu'),
                        const SizedBox(height: 6),
                        Text(
                          error,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.outline),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                            onPressed: () => _refresh(forceRefresh: true),
                            child: const Text('Thử lại')),
                      ],
                    ),
                  )))
                else if (data.isEmpty)
                  SliverFillRemaining(
                      child: Center(
                          child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.menu_book_outlined,
                          color: AppTheme.outline, size: 48),
                      const SizedBox(height: 12),
                      const Text('Chưa có dữ liệu chương trình đào tạo'),
                      const SizedBox(height: 8),
                      OutlinedButton(
                          onPressed: () => _refresh(forceRefresh: true),
                          child: const Text('Tải lại')),
                    ],
                  )))
                else ...[
                  // Summary card
                  SliverToBoxAdapter(
                      child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: GradientCard(
                        child: Row(children: [
                      Expanded(
                          child: _StatBox(
                              label: 'Tổng môn học', value: '${data.length}')),
                      Container(width: 1, height: 48, color: Colors.white24),
                      Expanded(
                          child: _StatBox(
                              label: 'Tổng tín chỉ', value: '$totalTinChi')),
                      Container(width: 1, height: 48, color: Colors.white24),
                      Expanded(
                          child: _StatBox(
                              label: 'Khối kiến thức',
                              value: '${grouped.length}')),
                    ])),
                  )),

                  // Legend
                  const SliverToBoxAdapter(
                      child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 14, 20, 14),
                    child: Row(children: [
                      _LegendChip(color: AppTheme.primary, label: 'Bắt buộc'),
                      SizedBox(width: 8),
                      _LegendChip(color: AppTheme.tertiary, label: 'Tự chọn'),
                      SizedBox(width: 8),
                      _LegendChip(
                          color: Color(0xFF2E7D32), label: 'E-learning'),
                    ]),
                  )),

                  // Grouped list (lazy-built cho máy yếu)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => lazyItems[index],
                        childCount: lazyItems.length,
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label, value;
  const _StatBox({required this.label, required this.value});
  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text(value,
            style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.white)),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(fontSize: 10, color: Colors.white70),
            textAlign: TextAlign.center),
      ]);
}

class _LegendChip extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendChip({required this.color, required this.label});
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 4),
        Text(label,
            style: const TextStyle(
                fontSize: 11, color: AppTheme.onSurfaceVariant)),
      ]);
}

class _KhoiHeader extends StatelessWidget {
  final String title;
  const _KhoiHeader({required this.title});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          const Icon(Icons.layers_outlined, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Expanded(
              child: Text(title.isEmpty ? 'Khối chung' : title,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13))),
        ]),
      );
}

class _KyBadge extends StatelessWidget {
  final String ky;
  const _KyBadge({required this.ky});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.event_outlined,
              size: 16,
              color: AppTheme.onSurface.withOpacity(0.7),
            ),
            const SizedBox(width: 6),
            Text(
              'Kỳ thứ $ky',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.onSurface.withOpacity(0.8),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                height: 1,
                color: AppTheme.outline.withOpacity(0.2),
              ),
            ),
          ],
        ),
      );
}

class _CourseCard extends StatelessWidget {
  final Map<String, String> course;
  const _CourseCard({required this.course});
  @override
  Widget build(BuildContext context) {
    final isTuChon = course['tu_chon'] == '1';
    final isElearning = course['elearning'] == '1';
    final color = isTuChon ? AppTheme.tertiary : AppTheme.primary;
    final tc = course['tin_chi'] ?? '';
    final tiet = course['tong_tiet'] ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        padding: const EdgeInsets.all(14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
                child: Text(tc.isNotEmpty ? tc : '?',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: color))),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(course['ten'] ?? '',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Row(children: [
                  Text(course['ma'] ?? '',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppTheme.outline, letterSpacing: 0.5)),
                  if (tiet.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text('• $tiet tiết',
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: AppTheme.outline)),
                  ],
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  if (isTuChon) const _Tag('Tự chọn', AppTheme.tertiary),
                  if (isElearning) ...[
                    if (isTuChon) const SizedBox(width: 4),
                    const _Tag('E-Learning', Color(0xFF2E7D32)),
                  ],
                  if (!isTuChon && !isElearning)
                    const _Tag('Bắt buộc', AppTheme.primary),
                ]),
              ])),
          const SizedBox(width: 8),
          Text('$tc TC',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800, color: color)),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  const _Tag(this.label, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700, color: color)),
      );
}
