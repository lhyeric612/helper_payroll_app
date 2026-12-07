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

  @override
  void initState() {
    super.initState();
    _loadHelpers();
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

    await DbHelper.instance.deleteHelper(id);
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
    final activeHelperId = ref.watch(helperProfileProvider).id;
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isPro = ref.watch(subscriptionProvider);
    final lockAddHelper = _helpers.isNotEmpty && !isPro;

    return Scaffold(
      appBar: AppBar(title: Text(strings.manageHelpersTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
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
        },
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _helpers.isEmpty
              ? Center(child: Text(strings.noHelpersHint))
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
                                SnackBar(content: Text(strings.switchedHelperMsg(name))),
                              );
                            }
                          },
                        ),
                        title: Row(
                          children: [
                            Text(
                              name,
                              style: const TextStyle(fontWeight: FontWeight.bold),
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
    );
  }
}
