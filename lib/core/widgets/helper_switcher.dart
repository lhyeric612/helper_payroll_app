import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/helper_provider.dart';

class HelperSwitcher extends ConsumerWidget {
  final EdgeInsetsGeometry padding;

  const HelperSwitcher({
    super.key,
    this.padding = const EdgeInsets.only(bottom: 12),
  });

  bool _isIphoneDuo(BuildContext context) {
    if (kIsWeb || !Platform.isIOS) return false;
    final size = MediaQuery.sizeOf(context);
    if (size.width <= 0 || size.height <= 0) return false;
    return (size.longestSide / size.shortestSide) < 1.65;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final helpers = ref.watch(helperListProvider);
    final activeProfile = ref.watch(helperProfileProvider);

    if (helpers.length <= 1) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeColor = Theme.of(context).colorScheme.primary;
    final isDuo = _isIphoneDuo(context);

    final currentHelper = helpers.firstWhere(
      (h) => h.id == activeProfile.id,
      orElse: () => helpers.first,
    );

    return Padding(
      padding: padding,
      child: Padding(
        padding: EdgeInsets.only(right: isDuo ? 72 : 0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final boxWidth = constraints.maxWidth;

            return MenuAnchor(
              alignmentOffset: const Offset(0, 6),
              style: MenuStyle(
                backgroundColor: WidgetStatePropertyAll(
                  isDark ? const Color(0xFF252528) : Colors.white,
                ),
                surfaceTintColor:
                    const WidgetStatePropertyAll(Colors.transparent),
                elevation: const WidgetStatePropertyAll(8),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: isDark ? Colors.white12 : Colors.black12,
                    ),
                  ),
                ),
                minimumSize: WidgetStatePropertyAll(Size(boxWidth, 0)),
                maximumSize: WidgetStatePropertyAll(Size(boxWidth, 280)),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(vertical: 6),
                ),
              ),
              menuChildren: helpers.map((helper) {
                final isSelected = helper.id == currentHelper.id;
                return MenuItemButton(
                  onPressed: () {
                    if (!isSelected) {
                      HapticFeedback.selectionClick();
                      ref
                          .read(helperProfileProvider.notifier)
                          .switchHelper(helper.id);
                    }
                  },
                  style: ButtonStyle(
                    backgroundColor: WidgetStatePropertyAll(
                      isSelected
                          ? themeColor.withValues(alpha: isDark ? 0.22 : 0.1)
                          : Colors.transparent,
                    ),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  child: SizedBox(
                    width: boxWidth - 28,
                    child: Row(
                      children: [
                        Icon(
                          Icons.person_rounded,
                          size: 18,
                          color: isSelected
                              ? themeColor
                              : (isDark ? Colors.white60 : Colors.black54),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            helper.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isSelected
                                  ? (isDark ? Colors.white : themeColor)
                                  : (isDark ? Colors.white : Colors.black87),
                            ),
                          ),
                        ),
                        if (isSelected)
                          Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: isDark ? Colors.white : themeColor,
                          ),
                      ],
                    ),
                  ),
                );
              }).toList(),
              builder: (context, controller, child) {
                return GestureDetector(
                  onTap: () {
                    if (controller.isOpen) {
                      controller.close();
                    } else {
                      controller.open();
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : themeColor.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? Colors.white24
                            : themeColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: themeColor.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.person_rounded,
                            size: 16,
                            color: isDark ? Colors.white : themeColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            currentHelper.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: controller.isOpen ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: isDark ? Colors.white70 : themeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}