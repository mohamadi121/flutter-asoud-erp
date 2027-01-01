import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/frappe_client.dart';
import '../../../../core/auth/capabilities.dart';
import '../../../../core/offline/local_database_store.dart';
import '../../../../core/offline/offline_sync_service.dart';
import '../../../../core/theme/asoud_colors.dart';
import '../../../../core/utils/jalali_date.dart';
import '../../../../core/utils/persian_server_values.dart';
import '../../../../core/widgets/asoud_ui.dart';
import '../../../auth/data/unsent_offline_count.dart';
import '../../../auth/presentation/pages/account_security_page.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../auth/presentation/pages/sign_out.dart';
import '../../../base_setup/presentation/pages/base_accounting_setup_page.dart';
import '../../../roles/presentation/access_profiles_page.dart';
import '../../../roles/presentation/office_users_page.dart';
import '../../../roles/data/access_management_repository.dart';
import '../../../hr/presentation/pages/organization_page.dart';
import '../../../office_setup/presentation/pages/offices_page.dart';
import '../../../request_types/presentation/pages/request_types_page.dart';
import '../../../form_builder/forms_page.dart';
import '../../../secretariats/data/secretariat_repository.dart';
import '../../../secretariats/presentation/secretariat_home_page.dart';
import '../../../workflows/presentation/pages/generic_request_page.dart';
import '../../../workflows/presentation/pages/workflow_list_page.dart';
import '../../../workflows/presentation/pages/workflow_notifications_page.dart';
import '../../../workflows/presentation/widgets/notification_preferences.dart';
import '../../../workflows/presentation/pages/cartable_page.dart';
import 'sync_queue_page.dart';
import 'sync_status_indicator.dart';
import '../widgets/dashboard_summary_sections.dart';

/// Administrative entry points. Unavailable telemetry is never presented as live.
class SettingsDashboardContent extends StatefulWidget {
  const SettingsDashboardContent({
    this.company,
    this.offlinePreview = false,
    this.offlineStore,
    super.key,
  });
  final String? company;
  final bool offlinePreview;

  /// Injected for tests; defaults to the on-device offline store.
  final LocalRecordStore? offlineStore;

  @override
  State<SettingsDashboardContent> createState() =>
      _SettingsDashboardContentState();
}

class _SettingsDashboardContentState extends State<SettingsDashboardContent> with WidgetsBindingObserver {
  Future<FrappeUserContext?>? user;
  StreamSubscription<bool>? _accessChanges;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final client = context.read<FrappeApiClient?>();
    _accessChanges = (client is FrappeClient ? client.accessChanges : client?.authenticationChanges)
        ?.listen((_) { if (mounted) _refreshUser(); });
    user = _loadUser();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accessChanges?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _refreshUser();
  }

  void _refreshUser() {
    final nextUser = _loadUser();
    setState(() {
      user = nextUser;
    });
  }

  Future<FrappeUserContext?> _loadUser() async {
    try {
      final client = context.read<FrappeApiClient>();
      if (!client.isAuthenticated) return null;
      final result = await (client is FrappeClient
          ? client.getCurrentUser(allowOffline: false) : client.getCurrentUser())
          .timeout(const Duration(seconds: 8));
      if (result.permissions.contains('business.scope_checked') && widget.company != null &&
          result.permissionCompany != widget.company) return null;
      return result;
    } catch (_) {
      // Profile failure must not block the navigation hub or imply admin access.
      return null;
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _refreshUser();
  }

  @override
  void didUpdateWidget(covariant SettingsDashboardContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company || oldWidget.offlinePreview != widget.offlinePreview) {
      user = _loadUser();
    }
  }

  void _openLogin() {
    final client = context.read<FrappeApiClient>();
    final serverUrl = client is FrappeClient ? client.serverIdentity : null;
    _open(LoginPage(initialServerUrl: serverUrl));
  }

  /// Signs out without deleting queued rows: they are owner-scoped and
  /// replay when the same user signs in again.
  Future<void> _confirmLogout() async {
    final unsent = await countUnsentOfflineRows(store: widget.offlineStore);
    if (!mounted) return;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('خروج از حساب'),
        content: Text(
          unsent > 0
              ? '${toPersianDigits(unsent)} مورد هنوز به سرور ارسال نشده؛ با خروج، این موارد تا ورود دوباره همین کاربر ارسال نمی‌شوند'
              : 'از حساب سازمانی خارج می‌شوید؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    await signOutToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    final company = widget.company;
    final hasOffice = company?.trim().isNotEmpty == true;
    final demo = widget.offlinePreview;
    final now = DateTime.now();
    final sync = syncServiceOf(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Flexible(
                  child: OutlinedButton.icon(
                    onPressed: () => _open(const OfficesPage()),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.business_rounded, size: 20),
                    label: Text(
                      company ?? 'انتخاب دفتر',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'ASOUD ERP',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AsoudColors.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'اعلان‌ها',
                  onPressed: hasOffice
                      ? () => _open(const WorkflowNotificationsPage())
                      : null,
                  icon: const Icon(Icons.notifications_outlined),
                ),
              ],
            ),
            if (sync != null) ...[
              const SizedBox(height: 12),
              SyncStatusIndicator(
                service: sync,
                onOpen: () => openSyncQueue(context, sync),
              ),
            ],
            const SizedBox(height: 16),
            if (!widget.offlinePreview) ListTile(
              leading: const Icon(Icons.notifications_outlined), title: const Text('تنظیمات اعلان'),
              onTap: () => showNotificationPreferences(context, context.read<FrappeApiClient>())),
            FutureBuilder<FrappeUserContext?>(
              key: ValueKey(('profile', user)),
              future: user,
              builder: (context, snapshot) {
                final profile = snapshot.data;
                return Row(
                  children: [
                    const CircleAvatar(
                      radius: 34,
                      child: Icon(Icons.person_outline_rounded, size: 38),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile == null
                                ? 'سلام، خوش آمدید!'
                                : 'سلام ${profile.fullName}!',
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text('مدیریت و تنظیمات دفتر'),
                          Text(
                            profile == null
                                ? 'اطلاعات دسترسی دریافت نشده است'
                                : formatUserGreetingRoles(profile.roles),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AsoudColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AsoudColors.primary.withValues(alpha: .07),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatJalaliLong(now),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'دسترسی سریع به بخش‌های موجود آسود',
                          style: TextStyle(
                            color: AsoudColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const AsoudIconBox(
                    icon: Icons.calendar_month_outlined,
                    color: AsoudColors.primary,
                    size: 44,
                  ),
                ],
              ),
            ),
            // Live telemetry reads the server for a signed-in user; the offline
            // preview keeps the demo figures. A figure the server returns as
            // null is hidden, never shown as «—» (bug #10).
            const SizedBox(height: 18),
            SystemSummarySection(
              offlinePreview: demo,
              onOpenTasks: hasOffice
                  ? () => _open(CartablePage(company: widget.company ?? ''))
                  : null,
              onOpenSync:
                  sync == null ? null : () => openSyncQueue(context, sync),
            ),
            const SizedBox(height: 18),
            const Text(
              'عملیات سریع',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            if (!hasOffice)
              const Text(
                'برای بخش‌های وابسته به دفتر، ابتدا دفتر را انتخاب یا ایجاد کنید.',
              ),
            const SizedBox(height: 10),
            FutureBuilder<FrappeUserContext?>(
              key: ValueKey(('permissions', user)),
              future: user,
              builder: (context, snapshot) {
                final capabilities = Capabilities.fromRoles(
                  snapshot.data?.roles ?? const [],
                  permissions: snapshot.data?.permissions ?? const [],
                  offlinePreview: widget.offlinePreview &&
                      context.read<FrappeApiClient?>()?.isAuthenticated != true,
                );
                return LayoutBuilder(
                  builder: (context, constraints) => GridView.count(
                    crossAxisCount: constraints.maxWidth < 300 ? 3 : 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    mainAxisExtent: 96,
                    children: [
                      if (capabilities.canManageUserAccess)
                        _ActionCard(
                          'مدیریت کاربران',
                          Icons.person_outline,
                          AsoudColors.primary,
                          onTap: !hasOffice
                              ? null
                              : () => _open(
                                    OfficeUsersPage(company: company!, repository:
                                      AccessManagementRepository(context.read<FrappeApiClient>())),
                                  ),
                        ),
                      if (capabilities.canReadOrganization)
                        _ActionCard(
                          'ساختار سازمانی',
                          Icons.account_tree_outlined,
                          AsoudColors.purple,
                          onTap: hasOffice
                              ? () => _open(OrganizationPage(company: company!))
                              : null,
                        ),
                      if (!widget.offlinePreview && capabilities.canConfigureSecretariat)
                        _ActionCard(
                          'دبیرخانه',
                          Icons.domain_outlined,
                          AsoudColors.cyan,
                          onTap: !hasOffice ? null : () => _open(SecretariatHomePage(
                            company: company!,
                            repository: ServerSecretariatRepository(context.read<FrappeApiClient>()),
                            syncService: context.read<OfflineSyncService?>(),
                          )),
                        ),
                      if (capabilities.canSeeSettingsAdmin)
                        _ActionCard(
                          'ماژول‌ها',
                          Icons.view_module_outlined,
                          AsoudColors.primary,
                          onTap: hasOffice
                              ? () => _open(
                                    BaseAccountingSetupPage(
                                      officeName: company,
                                      offlinePreview: widget.offlinePreview,
                                    ),
                                  )
                              : null,
                        ),
                      if (capabilities.canManageForms)
                        _ActionCard(
                          'مدیریت فرم‌ها',
                          Icons.dynamic_form_outlined,
                          AsoudColors.primary,
                          onTap: hasOffice
                              ? () =>
                                  _open(VersionedFormsPage(company: company!))
                              : null,
                        ),
                      if (capabilities.canManageRequestTypes)
                        _ActionCard(
                          'انواع درخواست',
                          Icons.description_outlined,
                          AsoudColors.warning,
                          onTap: hasOffice
                              ? () => _open(RequestTypesPage(company: company!))
                              : null,
                        ),
                      if (hasOffice)
                        _ActionCard('ثبت سند با فرم', Icons.article_outlined,
                            AsoudColors.primary,
                            onTap: hasOffice
                                ? () => _open(VersionedFormsPage(
                                    company: company!,
                                    manage: false,
                                    initialKind: 'Document',
                                    fixedKind: true))
                                : null),
                      _ActionCard(
                        'دفترها',
                        Icons.business_outlined,
                        AsoudColors.purple,
                        onTap: () => _open(const OfficesPage()),
                      ),
                      const _ActionCard(
                        'گزارش‌های سیستم',
                        Icons.bar_chart,
                        AsoudColors.primary,
                      ),
                      if (capabilities.canManageRoles)
                        _ActionCard(
                          'کارتابل دسترسی',
                          Icons.shield_outlined,
                          AsoudColors.primary,
                          note: 'الگوهای مجوز دفتر',
                          onTap: !hasOffice && snapshot.data?.isSystemAdmin != true ? null : () => _open(
                            AccessProfilesPage(company: company ?? '', repository:
                              AccessManagementRepository(context.read<FrappeApiClient>())),
                          ),
                        ),
                      if (capabilities.canManageWorkflows)
                        _ActionCard(
                          'گردش کار',
                          Icons.alt_route_rounded,
                          AsoudColors.success,
                          onTap: hasOffice
                              ? () => _open(WorkflowListPage(company: company, offlinePreview: widget.offlinePreview))
                              : null,
                        ),
                      _ActionCard(
                        'ثبت درخواست‌ها',
                        Icons.note_add_outlined,
                        AsoudColors.primary,
                        onTap: hasOffice
                            ? () => _open(GenericRequestsPage(
                                company: company!, personalWorkspace: true))
                            : null,
                      ),
                      _ActionCard(
                        'کارتابل',
                        Icons.assignment_ind_outlined,
                        AsoudColors.purple,
                        onTap: hasOffice
                            ? () => _open(
                                CartablePage(company: widget.company ?? ''))
                            : null,
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            const Text(
              'حساب کاربری',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            if (widget.offlinePreview)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _openLogin,
                  icon: const Icon(Icons.business_rounded),
                  label: const Text('ورود به حساب سازمانی'),
                ),
              )
            else ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('open_account_security'),
                  onPressed: () => _open(const AccountSecurityPage()),
                  icon: const Icon(Icons.shield_outlined),
                  label: const Text('امنیت حساب'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _confirmLogout,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('خروج از حساب'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard(this.title, this.icon, this.color, {this.onTap, this.note});
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final String? note;
  @override
  Widget build(BuildContext context) => Card(
        color: color.withValues(alpha: onTap == null ? .03 : .06),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Opacity(
            opacity: onTap == null ? .55 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 24,
                    color: onTap == null ? AsoudColors.muted : color,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (onTap == null || note != null)
                    Text(
                      note ?? 'به‌زودی',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        height: 1.3,
                        color: AsoudColors.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}
