import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/backup_service.dart';
import '../../core/services/family_share_service.dart';
import '../../core/widgets/pro_badge.dart';
import '../../main.dart';
import '../subscription/paywall_sheet.dart';
import 'helper_list_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _autoBackupEnabled = true;
  String _appVersion = '';
  Timer? _syncRefreshDebounce;

  @override
  void initState() {
    super.initState();
    _loadAutoBackupSetting();
    _loadAppVersion();
    _syncFamilyShareStatus();
  }

  @override
  void dispose() {
    _syncRefreshDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadAutoBackupSetting() async {
    final enabled = await BackupService.isAutoBackupEnabled();
    if (mounted) {
      setState(() => _autoBackupEnabled = enabled);
    }
  }

  Future<void> _loadAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _appVersion = 'v${info.version} (${info.buildNumber})';
      });
    }
  }

  void _scheduleDebouncedUiRefresh() {
    _syncRefreshDebounce?.cancel();
    _syncRefreshDebounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) {
        _refreshAllDataAfterSync();
      }
    });
  }

  /// 雲端還原或家庭共享同步後，統一刷新所有僱員列表與三個主分頁 UI
  Future<void> _refreshAllDataAfterSync() async {
    await ref.read(helperListProvider.notifier).refresh();
    final helpers = ref.read(helperListProvider);
    final currentId = ref.read(helperProfileProvider).id;

    if (helpers.isNotEmpty) {
      final exists = helpers.any((h) => h.id == currentId);
      final targetId = exists ? currentId : helpers.first.id;
      await ref.read(helperProfileProvider.notifier).switchHelper(targetId);
    } else {
      final first = await DbHelper.instance.getFirstHelper();
      if (first != null) {
        await ref
            .read(helperProfileProvider.notifier)
            .switchHelper(first['id'] as int);
      }
    }

    ref.read(leaveDataVersionProvider.notifier).notifyChanged();
    ref.read(refreshTriggerProvider.notifier).state++;
  }

  Future<void> _syncFamilyShareStatus() async {
    final info = await FamilyShareService.getStatus();
    if (!mounted) return;
    ref.read(familyShareInfoProvider.notifier).state = info;
    if (info.hasHousehold) {
      await FamilyShareService.startRealtimeSync(
        onRemoteDataUpdated: _scheduleDebouncedUiRefresh,
        onHouseholdUpdated: (updatedInfo) {
          if (!mounted) return;
          ref.read(familyShareInfoProvider.notifier).state = updatedInfo;
        },
      );
    }
  }

  Future<void> _showFamilyShareDialog(
    BuildContext context,
    String Function(String, String, String) t,
  ) async {
    final inviteCodeController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        bool isBusy = false;

        return Consumer(
          builder: (context, dialogRef, _) {
            final familyInfo = dialogRef.watch(familyShareInfoProvider);

            return StatefulBuilder(
              builder: (context, setDialogState) {
                Future<void> runAction(
                  Future<void> Function() task,
                  String successMsg,
                ) async {
                  FocusScope.of(dialogContext).unfocus();
                  setDialogState(() => isBusy = true);
                  try {
                    await task();
                    await _syncFamilyShareStatus();
                    if (!dialogContext.mounted) return;
                    setDialogState(() => isBusy = false);
                    messenger.showSnackBar(
                      SnackBar(
                        backgroundColor: Colors.green,
                        content: Text(successMsg),
                      ),
                    );
                  } catch (e) {
                    if (!dialogContext.mounted) return;
                    setDialogState(() => isBusy = false);
                    messenger.showSnackBar(
                      SnackBar(
                        backgroundColor: Colors.red,
                        content: Text('$e'),
                      ),
                    );
                  }
                }

                return AlertDialog(
                  title: Text(t('家庭共享管理', '家庭共享管理', 'Family Sharing')),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!familyInfo.isSignedIn) ...[
                          Text(
                            t(
                              '登入後即可建立家庭邀請碼，或輸入家人分享的 6 位數邀請碼，共同管理外傭假期與出糧紀錄。',
                              '登录后即可建立家庭邀请码，或输入家人分享的 6 位数邀请码，共同管理外佣假期与发薪记录。',
                              'Sign in to create a family invite code or join an existing household with a 6-digit code.',
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (FamilyShareService.supportsAppleSignIn) ...[
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.black,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: isBusy
                                    ? null
                                    : () => runAction(
                                          () async => await FamilyShareService
                                              .signInWithApple(),
                                          t(
                                            '已使用 Apple 帳號登入',
                                            '已使用 Apple 账号登录',
                                            'Signed in with Apple',
                                          ),
                                        ),
                                icon: const Icon(Icons.apple),
                                label: Text(
                                  t('透過 Apple 登入', '通过 Apple 登录', 'Sign in with Apple'),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () => runAction(
                                        () async => await FamilyShareService
                                            .signInWithGoogle(),
                                        t(
                                          '已使用 Google 帳號登入',
                                          '已使用 Google 账号登录',
                                          'Signed in with Google',
                                        ),
                                      ),
                              icon: const Icon(Icons.g_mobiledata, size: 26),
                              label: Text(
                                t('透過 Google 登入', '通过 Google 登录', 'Sign in with Google'),
                              ),
                            ),
                          ),
                        ] else if (!familyInfo.hasHousehold) ...[
                          Text(
                            t(
                              '已登入：${familyInfo.email ?? familyInfo.displayName ?? familyInfo.uid}',
                              '已登录：${familyInfo.email ?? familyInfo.displayName ?? familyInfo.uid}',
                              'Signed in: ${familyInfo.email ?? familyInfo.displayName ?? familyInfo.uid}',
                            ),
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () => runAction(
                                        () async => await FamilyShareService
                                            .createHouseholdAndUploadLocalData(),
                                        t(
                                          '已建立家庭共享並上傳現有資料！',
                                          '已建立家庭共享并上传现有资料！',
                                          'Household created & data uploaded!',
                                        ),
                                      ),
                              icon: const Icon(Icons.group_add),
                              label: Text(
                                t(
                                  '建立新家庭空間（上傳現有資料）',
                                  '建立新家庭空间（上传现有资料）',
                                  'Create Household (Upload Local Data)',
                                ),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Divider(),
                          ),
                          Text(
                            t(
                              '或輸入家人邀請碼加入：',
                              '或输入家人邀请码加入：',
                              'Or join with an invite code:',
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: inviteCodeController,
                                  keyboardType: TextInputType.number,
                                  maxLength: 6,
                                  decoration: InputDecoration(
                                    counterText: '',
                                    hintText: '123456',
                                    labelText: t('6 位數邀請碼', '6 位数邀请码', '6-Digit Code'),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: isBusy
                                    ? null
                                    : () => runAction(
                                          () async {
                                            await FamilyShareService
                                                .joinHouseholdByCode(
                                              inviteCodeController.text,
                                            );
                                            if (mounted) {
                                              await _refreshAllDataAfterSync();
                                            }
                                          },
                                          t(
                                            '已成功加入家庭共享！',
                                            '已成功加入家庭共享！',
                                            'Joined family household!',
                                          ),
                                        ),
                                child: Text(t('加入', '加入', 'Join')),
                              ),
                            ],
                          ),
                        ] else ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  t('家庭邀請碼', '家庭邀请码', 'Family Invite Code'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      familyInfo.inviteCode ?? '------',
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 4,
                                        color:
                                            Theme.of(context).colorScheme.primary,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.copy),
                                      tooltip: t('複製邀請碼', '复制邀请码', 'Copy code'),
                                      onPressed: () {
                                        if (familyInfo.inviteCode != null) {
                                          Clipboard.setData(
                                            ClipboardData(
                                              text: familyInfo.inviteCode!,
                                            ),
                                          );
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                t(
                                                  '已複製邀請碼',
                                                  '已复制邀请码',
                                                  'Invite code copied',
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ),
                                Text(
                                  t(
                                    '目前家庭成員：${familyInfo.memberCount} 人',
                                    '目前家庭成员：${familyInfo.memberCount} 人',
                                    'Active members: ${familyInfo.memberCount}',
                                  ),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () => runAction(
                                        () async => await FamilyShareService
                                            .pushAllLocalToCloud(),
                                        t(
                                          '已將本地資料同步至家庭雲端',
                                          '已将本地资料同步至家庭云端',
                                          'Synced local data to family cloud',
                                        ),
                                      ),
                              icon: const Icon(Icons.sync),
                              label: Text(
                                t(
                                  '立即同步本地資料至家庭',
                                  '立即同步本地资料至家庭',
                                  'Sync Local Data Now',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                              ),
                              onPressed: isBusy
                                  ? null
                                  : () => runAction(
                                        () async => await FamilyShareService
                                            .leaveHousehold(),
                                        t(
                                          '已退出家庭共享',
                                          '已退出家庭共享',
                                          'Left family household',
                                        ),
                                      ),
                              icon: const Icon(Icons.exit_to_app),
                              label: Text(
                                t('退出此家庭共享', '退出此家庭共享', 'Leave Household'),
                              ),
                            ),
                          ),
                        ],
                        if (isBusy) ...[
                          const SizedBox(height: 14),
                          const Center(child: CircularProgressIndicator()),
                        ],
                      ],
                    ),
                  ),
                  actions: [
                    if (familyInfo.isSignedIn)
                      TextButton(
                        onPressed: isBusy
                            ? null
                            : () => runAction(
                                  () async => await FamilyShareService.signOut(),
                                  t('已登出帳號', '已登出账号', 'Signed out'),
                                ),
                        child: Text(
                          t('登出帳號', '登出账号', 'Sign Out'),
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    TextButton(
                      onPressed: isBusy
                          ? null
                          : () {
                              FocusScope.of(dialogContext).unfocus();
                              Navigator.of(dialogContext).pop();
                            },
                      child: Text(t('關閉', '关闭', 'Close')),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );

    inviteCodeController.dispose();
  }

  void _showAboutDialog(
    BuildContext context,
    String Function(String, String, String) t,
  ) {
    showAboutDialog(
      context: context,
      applicationName: t('外傭計糧助手', '外佣计薪助手', 'Helper Payroll'),
      applicationVersion: _appVersion.isEmpty ? 'v1.0.0' : _appVersion,
      applicationIcon: const Icon(Icons.calculate_outlined, size: 40),
      children: [
        Text(
          t(
            '專為香港僱主設計的外傭薪酬、假期及電子簽名管理工具。',
            '专为香港雇主设计的外佣薪酬、假期及电子签名管理工具。',
            'A payroll, leave, and e-signature management tool designed for Hong Kong employers.',
          ),
        ),
      ],
    );
  }

  String _backupPlatformLabel(AppStrings strings) {
    if (kIsWeb) return strings.backupPlatformSub('iCloud / Google Drive');
    if (Platform.isIOS || Platform.isMacOS) return strings.backupPlatformSub('iCloud');
    if (Platform.isAndroid) return strings.backupPlatformSub('Google Drive');
    return strings.backupLabel;
  }

  String _formatBackupTime(
    DateTime? time,
    String Function(String, String, String) t,
  ) {
    if (time == null) return t('尚未備份', '尚未备份', 'Never');
    final y = time.year;
    final m = time.month.toString().padLeft(2, '0');
    final d = time.day.toString().padLeft(2, '0');
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Future<void> _showBackupDialog(BuildContext context) {
    final isApple = !kIsWeb && (Platform.isIOS || Platform.isMacOS);
    final cloudName = isApple ? 'iCloud' : 'Google Drive';
    final messenger = ScaffoldMessenger.of(context);

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        bool isLoading = false;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> handleAction({required bool isBackup}) async {
              setDialogState(() => isLoading = true);
              try {
                final ok = isBackup
                    ? await BackupService.exportBackup()
                    : await BackupService.restoreBackup();

                if (ok && !isBackup && mounted) {
                  await _refreshAllDataAfterSync();
                }

                if (!dialogContext.mounted) return;
                Navigator.of(dialogContext).pop();

                messenger.showSnackBar(
                  SnackBar(
                    backgroundColor: ok ? Colors.green : Colors.orange,
                    content: Text(
                      ok
                          ? (isBackup
                              ? '已成功備份至 $cloudName！'
                              : '已從 $cloudName 還原資料！')
                          : (isBackup
                              ? '未找到可備份的資料庫。'
                              : '$cloudName 內未找到備份紀錄。'),
                    ),
                  ),
                );
              } catch (e) {
                if (!dialogContext.mounted) return;
                setDialogState(() => isLoading = false);
                messenger.showSnackBar(
                  SnackBar(
                    backgroundColor: Colors.red,
                    content: Text('${isBackup ? '備份' : '還原'}失敗：$e'),
                  ),
                );
              }
            }

            return AlertDialog(
              title: Text('$cloudName 雲端備份與還原'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '系統會將您的僱員檔案、假期日曆、出糧紀錄及電子簽名自動加密同步至您的專屬 $cloudName 空間。',
                  ),
                  if (isLoading) ...[
                    const SizedBox(height: 20),
                    const Row(
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                        SizedBox(width: 12),
                        Text('正在同步雲端資料，請稍候...'),
                      ],
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isLoading
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('關閉'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      isLoading ? null : () => handleAction(isBackup: false),
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('從雲端還原'),
                ),
                FilledButton.icon(
                  onPressed:
                      isLoading ? null : () => handleAction(isBackup: true),
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('立即備份'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final notifier = ref.read(settingsProvider.notifier);
    final isPro = ref.watch(subscriptionProvider);
    final familyInfo = ref.watch(familyShareInfoProvider);

    String t(String zhHant, String zhHans, String en) => switch (settings.language) {
          AppLanguage.zhHant => zhHant,
          AppLanguage.zhHans => zhHans,
          AppLanguage.en => en,
        };

    final themeColors = <Color>[
      Colors.teal,
      Colors.blue,
      Colors.indigo,
      Colors.purple,
      Colors.orange,
      Colors.pink,
    ];

    final familySubtitle = familyInfo.hasHousehold
        ? t(
            '已開啟共享（邀請碼：${familyInfo.inviteCode} · ${familyInfo.memberCount} 人）',
            '已开启共享（邀请码：${familyInfo.inviteCode} · ${familyInfo.memberCount} 人）',
            'Active (Code: ${familyInfo.inviteCode} · ${familyInfo.memberCount} members)',
          )
        : t(
            '登入後可與家人即時共享及共同管理外傭資料',
            '登录后可与家人实时共享及共同管理外佣资料',
            'Sign in to share and co-manage helper records with family',
          );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 0. 訂閱專業版入口
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isPro
                      ? Colors.amber.withValues(alpha: 0.2)
                      : settings.themeColor.withValues(alpha: 0.15),
                  child: Icon(
                    Icons.workspace_premium,
                    color: isPro ? Colors.amber.shade700 : settings.themeColor,
                  ),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        isPro
                            ? t('專業版已啟用', '专业版已启用', 'Pro Plan Active')
                            : t('升級至專業版', '升级至专业版', 'Upgrade to Pro'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const ProBadge(),
                  ],
                ),
                subtitle: Text(
                  isPro
                      ? t(
                          '已解鎖全部進階功能（點擊可切換回免費版測試）',
                          '已解锁全部进阶功能（点击可切换回免费版测试）',
                          'All Pro features unlocked (tap to test Free mode)',
                        )
                      : t(
                          '解鎖電子簽名、多名僱員、家庭共享、拆帳及結算計算機',
                          '解锁电子签名、多名雇员、家庭共享、分账及结算计算器',
                          'Unlock e-sign, multi-helper, family share & split pay',
                        ),
                ),
                trailing: isPro
                    ? const Icon(Icons.check_circle, color: Colors.amber)
                    : const Icon(Icons.chevron_right),
                onTap: () {
                  if (isPro) {
                    ref.read(subscriptionProvider.notifier).setPro(false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          t('已切換回免費版（測試模式）', '已切换回免费版（测试模式）', 'Switched to Free mode (Test Mode)'),
                        ),
                      ),
                    );
                  } else {
                    showPaywallSheet(context);
                  }
                },
              ),
            ),
            const SizedBox(height: 16),

            // 1. 管理僱員 & 家庭共享 (PRO)
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: settings.themeColor.withValues(alpha: 0.15),
                      child: Icon(Icons.people_alt_outlined, color: settings.themeColor),
                    ),
                    title: Text(
                      strings.manageHelper,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(strings.manageHelperSub),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const HelperListScreen()),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: settings.themeColor.withValues(alpha: 0.15),
                      child: Icon(Icons.family_restroom, color: settings.themeColor),
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            t('家庭共享', '家庭共享', 'Family Sharing'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isPro) ...[
                          const SizedBox(width: 8),
                          const ProBadge(),
                        ],
                      ],
                    ),
                    subtitle: Text(familySubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      if (!isPro) {
                        showPaywallSheet(context);
                        return;
                      }
                      _showFamilyShareDialog(context, t);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. 語言、放假提醒 (PRO)、字體大小、主題顏色 (PRO)、夜間模式
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.language),
                    title: Text(strings.languageLabel),
                    trailing: DropdownButton<AppLanguage>(
                      value: settings.language,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: AppLanguage.zhHant, child: Text('繁體中文')),
                        DropdownMenuItem(value: AppLanguage.zhHans, child: Text('简体中文')),
                        DropdownMenuItem(value: AppLanguage.en, child: Text('English')),
                      ],
                      onChanged: (val) {
                        if (val != null) notifier.setLanguage(val);
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            strings.leaveReminderLabel,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isPro) ...[
                          const SizedBox(width: 6),
                          const ProBadge(),
                        ],
                      ],
                    ),
                    trailing: DropdownButton<int>(
                      value: settings.leaveReminderDays,
                      underline: const SizedBox.shrink(),
                      items: [
                        DropdownMenuItem(value: 0, child: Text(strings.reminderNone)),
                        DropdownMenuItem(value: 1, child: Text(strings.reminderTomorrow)),
                        DropdownMenuItem(value: 3, child: Text(strings.reminderDays(3))),
                        DropdownMenuItem(value: 5, child: Text(strings.reminderDays(5))),
                      ],
                      onChanged: (val) {
                        if (!isPro) {
                          showPaywallSheet(context);
                          return;
                        }
                        if (val != null) notifier.setLeaveReminderDays(val);
                      },
                    ),
                    onTap: isPro ? null : () => showPaywallSheet(context),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.format_size),
                    title: Text(strings.textSizeLabel),
                    trailing: DropdownButton<double>(
                      value: settings.textScale,
                      underline: const SizedBox.shrink(),
                      items: [
                        DropdownMenuItem(value: 0.85, child: Text(strings.sizeSmall)),
                        DropdownMenuItem(value: 1.0, child: Text(strings.sizeNormal)),
                        DropdownMenuItem(value: 1.15, child: Text(strings.sizeLarge)),
                        DropdownMenuItem(value: 1.3, child: Text(strings.sizeExtraLarge)),
                      ],
                      onChanged: (val) {
                        if (val != null) notifier.setTextScale(val);
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.palette_outlined, color: Colors.grey),
                            const SizedBox(width: 16),
                            Flexible(
                              child: Text(
                                strings.themeColorLabel,
                                style: const TextStyle(fontSize: 16),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!isPro) ...[
                              const SizedBox(width: 8),
                              const ProBadge(),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.only(left: 40),
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: themeColors.map((color) {
                              final isSelected = settings.themeColor.value == color.value;
                              return GestureDetector(
                                onTap: () {
                                  if (!isPro) {
                                    showPaywallSheet(context);
                                    return;
                                  }
                                  notifier.setThemeColor(color);
                                },
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                    border: isSelected
                                        ? Border.all(
                                            color: Theme.of(context).colorScheme.onSurface,
                                            width: 2.5,
                                          )
                                        : null,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.dark_mode_outlined),
                    title: Text(strings.darkModeLabel),
                    value: settings.isDarkMode,
                    onChanged: notifier.toggleDarkMode,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. 雲端備份 (PRO)
            Card(
              child: Column(
                children: [
                  FutureBuilder<DateTime?>(
                    future: BackupService.getLastBackupTime(),
                    builder: (context, snapshot) {
                      final lastTimeText = _formatBackupTime(snapshot.data, t);
                      return ListTile(
                        leading: const Icon(Icons.cloud_done_outlined),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                strings.backupLabel,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!isPro) ...[
                              const SizedBox(width: 8),
                              const ProBadge(),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '${_backupPlatformLabel(strings)}\n${t('上次備份：$lastTimeText', '上次备份：$lastTimeText', 'Last backup: $lastTimeText')}',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          if (!isPro) {
                            showPaywallSheet(context);
                            return;
                          }
                          await _showBackupDialog(context);
                          if (mounted) setState(() {});
                        },
                      );
                    },
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.sync_outlined),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            t('自動雲端備份', '自动云端备份', 'Auto Cloud Backup'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isPro) ...[
                          const SizedBox(width: 8),
                          const ProBadge(),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      t(
                        '每次出糧後或每日自動靜默同步',
                        '每次发薪后或每日自动静默同步',
                        'Auto-sync silently after payroll or daily',
                      ),
                    ),
                    value: isPro ? _autoBackupEnabled : false,
                    onChanged: (val) async {
                      if (!isPro) {
                        showPaywallSheet(context);
                        return;
                      }
                      setState(() => _autoBackupEnabled = val);
                      await BackupService.setAutoBackupEnabled(val);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 4. 關於與版本
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: Text(t('關於', '关于', 'About')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showAboutDialog(context, t),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.tag),
                    title: Text(t('版本', '版本', 'Version')),
                    trailing: Text(
                      _appVersion.isEmpty ? '...' : _appVersion,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
