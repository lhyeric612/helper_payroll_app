import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/services/backup_service.dart';
import '../../core/widgets/pro_badge.dart';
import '../subscription/paywall_sheet.dart';
import 'helper_list_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  String _backupPlatformLabel(AppStrings strings) {
    if (kIsWeb) return strings.backupPlatformSub('iCloud / Google Drive');
    if (Platform.isIOS || Platform.isMacOS) return strings.backupPlatformSub('iCloud');
    if (Platform.isAndroid) return strings.backupPlatformSub('Google Drive');
    return strings.backupLabel;
  }

  void _showBackupDialog(BuildContext context) {
    final isApple = !kIsWeb && (Platform.isIOS || Platform.isMacOS);
    final cloudName = isApple ? 'iCloud' : 'Google Drive';

    showDialog(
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

                if (!dialogContext.mounted) return;
                Navigator.of(dialogContext).pop();

                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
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
                setDialogState(() => isLoading = false);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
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
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final notifier = ref.read(settingsProvider.notifier);
    final isPro = ref.watch(subscriptionProvider);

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

    return Scaffold(
      appBar: AppBar(title: Text(strings.settingsTitle)),
      body: ListView(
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
                  Text(
                    isPro
                        ? t('專業版已啟用', '专业版已启用', 'Pro Plan Active')
                        : t('升級至專業版', '升级至专业版', 'Upgrade to Pro'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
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
                        '解鎖電子簽名、多名僱員、拆帳及結算計算機',
                        '解锁电子签名、多名雇员、分账及结算计算器',
                        'Unlock e-sign, multi-helper, split pay & settlement',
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

          // 1. 管理僱員入口
          Card(
            child: ListTile(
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
          ),
          const SizedBox(height: 16),

          // 2. 語言、放假提醒、字體大小、主題顏色、夜間模式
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
                  title: Text(strings.leaveReminderLabel),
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
                      if (val != null) notifier.setLeaveReminderDays(val);
                    },
                  ),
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
                  child: Row(
                    children: [
                      const Icon(Icons.palette_outlined, color: Colors.grey),
                      const SizedBox(width: 16),
                      Text(strings.themeColorLabel, style: const TextStyle(fontSize: 16)),
                      const Spacer(),
                      Row(
                        children: themeColors.map((color) {
                          final isSelected = settings.themeColor.value == color.value;
                          return GestureDetector(
                            onTap: () => notifier.setThemeColor(color),
                            child: Container(
                              margin: const EdgeInsets.only(left: 8),
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: isSelected
                                    ? Border.all(color: Colors.black87, width: 2.5)
                                    : null,
                              ),
                            ),
                          );
                        }).toList(),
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

          // 3. 雲端備份
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_done_outlined),
              title: Text(strings.backupLabel),
              subtitle: Text(_backupPlatformLabel(strings)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showBackupDialog(context),
            ),
          ),
        ],
      ),
    );
  }
}
