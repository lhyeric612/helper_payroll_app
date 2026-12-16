import 'dart:io' show Platform;
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/helper_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/widgets/pro_badge.dart';
import '../subscription/paywall_sheet.dart';
import 'manage_helper_screen.dart';

class HelperListScreen extends ConsumerStatefulWidget {
  const HelperListScreen({super.key});

  @override
  ConsumerState<HelperListScreen> createState() => _HelperListScreenState();
}

class _HelperListScreenState extends ConsumerState<HelperListScreen> {
  List<Map<String, dynamic>> _helpers = [];
  bool _isLoading = true;
  bool _isDuoHardware = false;

  @override
  void initState() {
    super.initState();
    _checkDevice();
    _loadHelpers();
  }

  Future<void> _checkDevice() async {
    if (!kIsWeb && Platform.isIOS) {
      try {
        final deviceInfo = DeviceInfoPlugin();
        final iosInfo = await deviceInfo.iosInfo;
        final name = iosInfo.name.toLowerCase();
        final modelName = iosInfo.modelName.toLowerCase();
        final machine = iosInfo.utsname.machine.toLowerCase();
        if (name.contains('duo') ||
            modelName.contains('duo') ||
            machine.contains('duo')) {
          if (mounted) {
            setState(() => _isDuoHardware = true);
          }
        }
      } catch (_) {}
    }
  }

  bool _resolveIsIphoneDuo(BuildContext context) {
    if (_isDuoHardware) return true;
    if (kIsWeb || !Platform.isIOS) return false;
    final size = MediaQuery.sizeOf(context);
    if (size.width <= 0 || size.height <= 0) return false;
    return (size.longestSide / size.shortestSide) < 1.65;
  }

  Future<void> _loadHelpers() async {
    final list = await DbHelper.instance.getHelpers();
    if (mounted) {
      setState(() {
        _helpers = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _onAddHelper(bool lockAddHelper) async {
    if (lockAddHelper) {
      showPaywallSheet(context);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ManageHelperScreen(isCreatingNew: true),
      ),
    );
    await _loadHelpers();
  }

  Future<void> _deleteHelper(int id, String name, AppStrings strings) async {
    if (_helpers.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.keepOneHelperMsg)),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.deleteHelperTitle),
        content: Text(strings.deleteHelperConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.cancelBtn),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.deleteBtn),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await ref.read(helperProfileProvider.notifier).deleteHelper(id);
    await _loadHelpers();

    final currentId = ref.read(helperProfileProvider).id;
    if (currentId == id && _helpers.isNotEmpty) {
      await ref
          .read(helperProfileProvider.notifier)
          .switchHelper(_helpers.first['id'] as int);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIphoneDuo = _resolveIsIphoneDuo(context);
    final activeHelperId = ref.watch(helperProfileProvider).id;
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isPro = ref.watch(subscriptionProvider);
    final lockAddHelper = _helpers.isNotEmpty && !isPro;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !isIphoneDuo,
        title: Text(strings.manageHelpersTitle),
      ),
      floatingActionButton: isIphoneDuo
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _onAddHelper(lockAddHelper),
              icon: const Icon(Icons.person_add),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(strings.addHelperBtn),
                  if (lockAddHelper) ...[
                    const SizedBox(width: 6),
                    const ProBadge(),
                  ],
                ],
              ),
            ),
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(right: isIphoneDuo ? 50 : 0),
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _helpers.isEmpty
                    ? Center(
                        child: Text(
                          isIphoneDuo
                              ? (strings.lang == AppLanguage.en
                                  ? 'No helpers yet. Tap the button on the right to add.'
                                  : '暫無僱員資料，請點擊右側按鈕新增')
                              : strings.noHelpersHint,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                        itemCount: _helpers.length,
                        itemBuilder: (context, index) {
                          final item = _helpers[index];
                          final id = item['id'] as int;
                          final name = item['name'] as String;
                          final fullName = (item['full_name'] as String?) ?? '';
                          final visaExpiry = (item['visa_expiry'] as String?) ?? '-';
                          final isActive = id == activeHelperId;

                          return Card(
                            child: ListTile(
                              leading: IconButton(
                                icon: Icon(
                                  isActive
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  color: isActive
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.grey,
                                ),
                                onPressed: () async {
                                  await ref
                                      .read(helperProfileProvider.notifier)
                                      .switchHelper(id);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(strings.switchedHelperMsg(name)),
                                      ),
                                    );
                                  }
                                },
                              ),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (isActive) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        strings.activeBadge,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Theme.of(context).colorScheme.primary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                '${fullName.isNotEmpty ? '$fullName · ' : ''}${strings.visaExpiryLabel(visaExpiry)}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_helpers.length > 1)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Colors.red,
                                      ),
                                      onPressed: () => _deleteHelper(id, name, strings),
                                    ),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ManageHelperScreen(helperId: id),
                                  ),
                                );
                                await _loadHelpers();
                              },
                            ),
                          );
                        },
                      ),
          ),
          if (isIphoneDuo)
            Positioned(
              right: 8,
              bottom: 256,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: LiquidGlassContainer(
                      config: const LiquidGlassConfig(
                        effect: CNGlassEffect.regular,
                        shape: CNGlassEffectShape.circle,
                        interactive: true,
                      ),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: isDark ? Colors.white : Colors.black87,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      GestureDetector(
                        onTap: () => _onAddHelper(lockAddHelper),
                        child: LiquidGlassContainer(
                          config: const LiquidGlassConfig(
                            effect: CNGlassEffect.regular,
                            shape: CNGlassEffectShape.circle,
                            interactive: true,
                          ),
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: Icon(
                              lockAddHelper
                                  ? Icons.lock_outline_rounded
                                  : Icons.person_add_alt_1_rounded,
                              color: isDark ? Colors.white : Colors.black87,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                      if (lockAddHelper)
                        const Positioned(
                          top: -4,
                          right: -2,
                          child: ProBadge(fontSize: 8),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
