import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../providers/app_provider.dart';
import '../widgets/shared_widgets.dart';
import 'curriculum_screen.dart';
import 'feedback_screen.dart';
import 'terms_screen.dart';
import '../services/local_notification_service.dart';
import '../services/background_sync_service.dart';
import 'debug_sync_screen.dart';

// ════════════════════════════════════════════════════════════
// PROFILE SCREEN
// ════════════════════════════════════════════════════════════

class ProfileScreen extends StatelessWidget {
  final void Function(int)? onNavigate;
  const ProfileScreen({super.key, this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppProvider>();
    final s = p.student;

    return Scaffold(
        backgroundColor: AppTheme.surface,
        body: Column(children: [
          const AcademicAppBar(subtitle: 'PROFILE'),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate(
                          [
                            // Hero
                            Text(s?.hoTen ?? 'Sinh viên',
                                style: (MediaQuery.of(context).size.width < 360
                                        ? Theme.of(context)
                                            .textTheme
                                            .headlineMedium
                                        : Theme.of(context)
                                            .textTheme
                                            .displaySmall)
                                    ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.5)),
                            const SizedBox(height: 4),
                            Text(p.currentMssv ?? '',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(color: AppTheme.primary)),
                            if (s?.chuyenNganh.isNotEmpty == true) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: StatusChip(
                                  label: s!.chuyenNganh.toUpperCase(),
                                  color: AppTheme.secondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),

                            // Settings list
                            SurfaceCard(
                              padding: EdgeInsets.zero,
                              child: Column(children: [
                                _NotificationToggle(mssv: p.currentMssv ?? ''),
                                const Divider(
                                    height: 1,
                                    color: AppTheme.surfaceContainerHigh),
                                _BackgroundSyncToggle(
                                    mssv: p.currentMssv ?? ''),
                                const Divider(
                                    height: 1,
                                    color: AppTheme.surfaceContainerHigh),
                                _Item(
                                    Icons.badge_outlined, 'Thông tin sinh viên',
                                    () {
                                  Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const StudentInfoScreen()));
                                }),
                                _Item(Icons.account_tree_outlined,
                                    'Chương trình đào tạo chính', () {
                                  Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const CurriculumScreen()));
                                }),
                                _Item(Icons.rate_review_outlined,
                                    'Góp ý ứng dụng', () {
                                  Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const FeedbackScreen()));
                                }),
                                _Item(
                                    Icons.policy_outlined, 'Điều khoản dịch vụ',
                                    () {
                                  Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) => const TermsScreen()));
                                }),
                                _Item(
                                  Icons.logout,
                                  'Đăng xuất',
                                  () => _confirmLogout(context, p),
                                  iconColor: AppTheme.error,
                                  textColor: AppTheme.error,
                                ),
                                // [TEST-APPGROUP] Chẩn đoán widget iOS sau khi ký Sideloadly — gỡ sau khi test xong
                                if (!kIsWeb && Platform.isIOS)
                                  _Item(
                                    Icons.bug_report_outlined,
                                    '[TEST] Kiểm tra App Group widget',
                                    () => _showAppGroupDebug(context),
                                    iconColor: Colors.orange,
                                    textColor: Colors.orange,
                                  ),
                                // ── DEBUG ONLY (hidden in release) ──────
                                if (kDebugMode) ...[
                                  const Divider(
                                      height: 1,
                                      color: AppTheme.surfaceContainerHigh),
                                  _Item(
                                    Icons.data_object,
                                    '[DEBUG] DB Verification & SQL Export',
                                    () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                const DebugSyncScreen())),
                                    iconColor: Colors.orange,
                                    textColor: Colors.orange,
                                  ),
                                ],
                              ]),
                            ),

                            const SizedBox(height: 20),
                            Center(
                                child: Column(
                              children: [
                                Text('VERSION ${p.appVersion}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                            color: AppTheme.outline,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 2)),
                                // const SizedBox(height: 4),
                                // Text('Cập nhật: 30/04/2026',
                                //     style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                //         color: AppTheme.outlineVariant, fontSize: 10)),
                              ],
                            )),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ]));
  }

  // [TEST-APPGROUP] gỡ sau khi test xong
  Future<void> _showAppGroupDebug(BuildContext ctx) async {
    String info;
    try {
      info = await const MethodChannel('com.tramkien.hau/widget')
              .invokeMethod<String>('getAppGroupDebugInfo') ??
          '(null)';
    } catch (e) {
      info = 'Lỗi: $e';
    }
    if (!ctx.mounted) return;
    showDialog(
        context: ctx,
        builder: (_) => AlertDialog(
              title: const Text('App Group widget'),
              content: SingleChildScrollView(
                  child: SelectableText(info,
                      style: const TextStyle(fontSize: 12))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Đóng')),
              ],
            ));
  }

  void _confirmLogout(BuildContext ctx, AppProvider p) {
    showDialog(
        context: ctx,
        builder: (_) => AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Text('Đăng xuất?',
                  style: TextStyle(
                      fontFamily: 'Manrope', fontWeight: FontWeight.w700)),
              content: const Text('Dữ liệu đã tải về sẽ bị xóa.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Hủy')),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    p.logout();
                  },
                  child: const Text('Đăng xuất',
                      style: TextStyle(color: AppTheme.error)),
                ),
              ],
            ));
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor, textColor;
  const _Item(this.icon, this.label, this.onTap,
      {this.iconColor, this.textColor});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (iconColor ?? AppTheme.primary).withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: iconColor ?? AppTheme.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
                child: Text(label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600, color: textColor))),
            Icon(Icons.chevron_right,
                color: textColor ?? AppTheme.outlineVariant, size: 20),
          ]),
        ),
      );
}

class _NotificationToggle extends StatefulWidget {
  final String mssv;
  const _NotificationToggle({required this.mssv});

  @override
  State<_NotificationToggle> createState() => _NotificationToggleState();
}

class _NotificationToggleState extends State<_NotificationToggle> {
  bool _processing = false;

  Future<void> _toggle(bool val) async {
    if (!mounted) return;

    final p = context.read<AppProvider>();
    setState(() => _processing = true);

    try {
      if (val) {
        await LocalNotificationService.requestPermissions();
      }
      await LocalNotificationService.setNotificationEnabled(widget.mssv, val);

      // Cập nhật state toàn cục
      p.setNotifEnabled(val);

      if (!mounted) return;
      setState(() => _processing = false);

      if (val) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Đã bật thông báo! Đang gửi thông báo thử nghiệm...'),
          duration: Duration(seconds: 2),
        ));
        await LocalNotificationService.showTestNotification();
        if (!mounted) return;

        final lichHoc = p.scheduleProvider.lichHoc;
        final lichThi = p.scheduleProvider.lichThi;
        final scheduleFuture = (lichHoc.isNotEmpty || lichThi.isNotEmpty)
            ? LocalNotificationService.scheduleClasses(
                widget.mssv, lichHoc, lichThi)
            : p.syncSchedule(forceRefresh: false);

        scheduleFuture.then((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Đã lên lịch xong các thông báo.'),
              duration: Duration(seconds: 2),
            ));
          }
        });
      } else {
        await LocalNotificationService.cancelAll();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Đã tắt thông báo lịch học.'),
            duration: Duration(seconds: 2),
          ));
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Đọc trạng thái từ Provider thay vì local state
    final enabled = context.select<AppProvider, bool>((p) => p.notifEnabled);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppTheme.primary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.notifications_active_outlined,
              size: 20, color: AppTheme.primary),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Thông báo lịch',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600, color: AppTheme.onSurface)),
              Text('Nhắc nhở lịch học và thi vào 20:00 ngày hôm trước',
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: AppTheme.outlineVariant)),
            ],
          ),
        ),
        Switch(
          value: enabled,
          onChanged: (widget.mssv.isNotEmpty && !_processing) ? _toggle : null,
          activeThumbColor: AppTheme.primary,
        ),
      ]),
    );
  }
}

class _BackgroundSyncToggle extends StatefulWidget {
  final String mssv;
  const _BackgroundSyncToggle({required this.mssv});

  @override
  State<_BackgroundSyncToggle> createState() => _BackgroundSyncToggleState();
}

class _BackgroundSyncToggleState extends State<_BackgroundSyncToggle> {
  bool _enabled = false;
  bool _loading = true;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'bg_alarm_sync_enabled_${widget.mssv}';
    final val = prefs.getBool(key) ?? false;
    if (mounted) {
      setState(() {
        _enabled = val;
        _loading = false;
      });
    }
  }

  Future<void> _toggle(bool val) async {
    if (!mounted || _processing) return;
    setState(() => _processing = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'bg_alarm_sync_enabled_${widget.mssv}';

      if (val) {
        await prefs.setBool(key, true);
        await BackgroundSyncService.schedulePeriodicSync(force: true);
        if (!mounted) return;
        setState(() {
          _enabled = true;
          _processing = false;
        });

        final msg = Platform.isAndroid
            ? 'Đã bật đồng bộ nền tự động lúc 09:00, 15:00 và 21:00!'
            : 'Đã bật đồng bộ nền tự động. Vui lòng không vuốt tắt app để ML hoạt động tốt nhất!';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 3),
        ));
      } else {
        await prefs.setBool(key, false);
        await BackgroundSyncService.cancelAll();
        if (!mounted) return;
        setState(() {
          _enabled = false;
          _processing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Đã tắt đồng bộ nền tự động.'),
          duration: Duration(seconds: 2),
        ));
      }
    } catch (e) {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox.shrink();

    final subtext = Platform.isAndroid
        ? 'Tự động đồng bộ lúc 09:00, 15:00 và 21:00'
        : 'Tự động cập nhật ngầm theo thói quen sử dụng (không vuốt tắt app)';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppTheme.secondary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.alarm_on_outlined,
              size: 20, color: AppTheme.secondary),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Đồng bộ nền tự động',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600, color: AppTheme.onSurface)),
              Text(subtext,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: AppTheme.outlineVariant)),
            ],
          ),
        ),
        Switch(
          value: _enabled,
          onChanged: (widget.mssv.isNotEmpty && !_processing) ? _toggle : null,
          activeThumbColor: AppTheme.secondary,
        ),
      ]),
    );
  }
}

// ════════════════════════════════════════════════════════════
// STUDENT INFO SUB-SCREEN
// ════════════════════════════════════════════════════════════

class StudentInfoScreen extends StatelessWidget {
  const StudentInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AppProvider>();
    final s = p.student;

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
                          Text('Thông tin sinh viên',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                      color: AppTheme.primary,
                                      fontWeight: FontWeight.w800)),
                          Text('STUDENT PROFILE',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                      color: AppTheme.outline,
                                      letterSpacing: 1.5)),
                        ])),
                    IconButton(
                      icon: const Icon(Icons.sync_outlined,
                          color: AppTheme.primary),
                      onPressed: () => p.syncAll(forceRefresh: true),
                    ),
                  ]),
                )),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => p.syncAll(forceRefresh: true),
              child: CustomScrollView(slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // Identity card
                      SurfaceCard(
                          child: Row(children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            gradient: AppTheme.primaryGradient,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(Icons.person,
                              color: Colors.white, size: 32),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(s?.hoTen ?? '—',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(p.currentMssv ?? '—',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                          color: AppTheme.primary,
                                          fontWeight: FontWeight.w600)),
                              if (s?.gioiTinh.isNotEmpty == true) ...[
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: StatusChip(
                                    label: s!.gioiTinh.toUpperCase(),
                                    color: AppTheme.secondary,
                                  ),
                                ),
                              ],
                            ])),
                      ])),
                      const SizedBox(height: 12),

                      // Academic grid
                      const _SectionTitle('Thông tin học tập'),
                      const SizedBox(height: 8),
                      GridView(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisExtent: 124,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets
                            .zero, // xóa ambient padding mặc định gây khoảng trắng thừa
                        children: [
                          _GridCard('Chuyên ngành', s?.chuyenNganh ?? '—',
                              Icons.school_outlined),
                          _GridCard('Hệ đào tạo', s?.heDaoTao ?? '—',
                              Icons.category_outlined),
                          _GridCard('Niên khóa', s?.nienKhoa ?? '—',
                              Icons.calendar_month_outlined),
                          _GridCard('Khóa học', s?.khoaHoc ?? '—',
                              Icons.bookmark_outlined),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Personal info
                      const _SectionTitle('Thông tin cá nhân'),
                      const SizedBox(height: 8),
                      SurfaceCard(
                          child: Column(children: [
                        _Row(Icons.cake_outlined, 'Ngày sinh',
                            s?.ngaySinh ?? '—'),
                        _Div(),
                        _Row(Icons.phone_outlined, 'Điện thoại',
                            s?.dienThoai ?? '—'),
                        _Div(),
                        _Row(Icons.email_outlined, 'Email', s?.email ?? '—'),
                        _Div(),
                        _Row(
                            Icons.home_outlined, 'Quê quán', s?.queQuan ?? '—'),
                        _Div(),
                        _Row(Icons.location_on_outlined, 'Địa chỉ báo tin',
                            s?.diaChiBaoTin ?? '—'),
                        _Div(),
                        _Row(Icons.badge_outlined, 'CMND/CCCD', s?.cmnd ?? '—'),
                      ])),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);
  @override
  Widget build(BuildContext ctx) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Text(title,
            style: Theme.of(ctx)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
      );
}

class _GridCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _GridCard(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext ctx) {
    final isSmall = MediaQuery.of(ctx).size.width < 360;
    final theme = Theme.of(ctx);

    return SurfaceCard(
      padding: EdgeInsets.symmetric(
        horizontal: isSmall ? 12 : 14,
        vertical: 12,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon Box
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: isSmall ? 18 : 20,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            // Tiêu đề nhãn
            Text(
              label.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppTheme.outline,
                fontWeight: FontWeight.w800,
                fontSize: isSmall ? 8 : 9,
                letterSpacing: 1.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                height: 1.25,
                color: AppTheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label, value;
  const _Row(this.icon, this.label, this.value);
  @override
  Widget build(BuildContext ctx) => Row(
        crossAxisAlignment: CrossAxisAlignment.start, // Căn trên đầu cho đều
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: AppTheme.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(label,
                    style: Theme.of(ctx)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: AppTheme.outline, letterSpacing: 1)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(ctx)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600, height: 1.3),
                  softWrap: true,
                ),
              ])),
        ],
      );
}

class _Div extends StatelessWidget {
  @override
  Widget build(BuildContext _) =>
      const Divider(height: 20, color: AppTheme.surfaceContainerHigh);
}
