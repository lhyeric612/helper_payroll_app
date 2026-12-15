import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/database/db_helper.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/providers/subscription_provider.dart';
import '../../core/widgets/pro_badge.dart';
import '../subscription/paywall_sheet.dart';

class PayslipPreviewScreen extends ConsumerStatefulWidget {
  final int helperId;
  final String helperName;
  final String payMonth;
  final double baseSalary;
  final double foodAllowance;
  final double overtimePay;
  final double unpaidLeaveDays;
  final double unpaidLeaveDeduction;
  final double bonus;
  final double deduction;
  final bool isSavedRecord;
  final String? signatureData;
  final String? paymentMethod;
  final VoidCallback? onSaved;

  const PayslipPreviewScreen({
    super.key,
    this.helperId = 1,
    required this.helperName,
    required this.payMonth,
    required this.baseSalary,
    required this.foodAllowance,
    this.overtimePay = 0,
    this.unpaidLeaveDays = 0,
    this.unpaidLeaveDeduction = 0,
    this.bonus = 0,
    this.deduction = 0,
    this.isSavedRecord = false,
    this.signatureData,
    this.paymentMethod,
    this.onSaved,
  });

  @override
  ConsumerState<PayslipPreviewScreen> createState() => _PayslipPreviewScreenState();
}

class _PayslipPreviewScreenState extends ConsumerState<PayslipPreviewScreen> {
  final ScreenshotController _screenshotController = ScreenshotController();
  List<List<Offset>> _signatureStrokes = [];
  late bool _isSaved;
  bool _isIphoneDuo = false;

  @override
  void initState() {
    super.initState();
    _isSaved = widget.isSavedRecord;
    _checkDevice();

    if (widget.signatureData != null && widget.signatureData!.isNotEmpty) {
      try {
        final decoded = jsonDecode(widget.signatureData!) as List;
        _signatureStrokes = decoded
            .map((stroke) => (stroke as List)
                .map((pt) => Offset(
                      (pt['dx'] as num).toDouble(),
                      (pt['dy'] as num).toDouble(),
                    ))
                .toList())
            .toList();
      } catch (_) {}
    }
  }

  Future<void> _checkDevice() async {
    if (!kIsWeb && Platform.isIOS) {
      try {
        final deviceInfo = DeviceInfoPlugin();
        final iosInfo = await deviceInfo.iosInfo;
        final name = iosInfo.name.toLowerCase();
        final modelName = iosInfo.modelName.toLowerCase();
        if (name.contains('duo') || modelName.contains('duo')) {
          if (mounted) {
            setState(() => _isIphoneDuo = true);
          }
        }
      } catch (_) {}
    }
  }

  double get netPay =>
      widget.baseSalary +
      widget.foodAllowance +
      widget.overtimePay +
      widget.bonus -
      widget.unpaidLeaveDeduction -
      widget.deduction;

  bool get _hasSigned => _signatureStrokes.isNotEmpty;

  String _encodeSignature() {
    final data = _signatureStrokes
        .map((stroke) => stroke
            .map((pt) => {'dx': pt.dx, 'dy': pt.dy})
            .toList())
        .toList();
    return jsonEncode(data);
  }

  Future<void> _savePayrollRecord(AppStrings strings) async {
    final row = {
      'helper_id': widget.helperId,
      'pay_month': widget.payMonth,
      'base_salary': widget.baseSalary,
      'food_allowance': widget.foodAllowance,
      'overtime_pay': widget.overtimePay,
      'unpaid_leave_days': widget.unpaidLeaveDays,
      'unpaid_leave_deduction': widget.unpaidLeaveDeduction,
      'bonus': widget.bonus,
      'deduction': widget.deduction,
      'net_pay': netPay,
      'is_paid': 1,
      'paid_date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
      'signature_data': _encodeSignature(),
      'payment_method': widget.paymentMethod ?? 'FPS',
    };

    final existing = await DbHelper.instance.getPayrollByMonth(widget.helperId, widget.payMonth);

    if (existing != null) {
      if (!mounted) return;
      final isEn = strings.lang == AppLanguage.en;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(isEn ? 'Record Already Exists' : '本月已有出糧紀錄'),
          content: Text(
            isEn
                ? 'Payroll for ${widget.payMonth} already exists. Overwrite with HK\$ ${netPay.toStringAsFixed(1)}?'
                : '${widget.payMonth} 已經有出糧紀錄，是否覆蓋更新為 HK\$ ${netPay.toStringAsFixed(1)}？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(strings.cancelBtn),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(isEn ? 'Overwrite' : '覆蓋更新'),
            ),
          ],
        ),
      );

      if (confirm != true) return;
      await DbHelper.instance.updatePayroll(existing['id'] as int, row);
    } else {
      await DbHelper.instance.insertPayroll(row);
    }

    widget.onSaved?.call();

    if (mounted) {
      setState(() {
        _isSaved = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.lang == AppLanguage.en
                ? 'Saved ${widget.payMonth} payroll (HK\$ ${netPay.toStringAsFixed(1)})'
                : '已儲存 ${widget.payMonth} 出糧紀錄 (HK\$ ${netPay.toStringAsFixed(1)})',
          ),
        ),
      );
    }
  }

  Future<void> _sharePayslip() async {
    final Uint8List? imageBytes = await _screenshotController.capture(
      pixelRatio: 3.0,
    );
    if (imageBytes == null) return;

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              imageBytes,
              mimeType: 'image/png',
              name: 'payslip_${widget.payMonth}.png',
            ),
          ],
          text: 'Payslip for ${widget.payMonth} (${widget.helperName})',
        ),
      );
      return;
    }

    final directory = await getTemporaryDirectory();
    final imagePath = await File(
      '${directory.path}/payslip_${widget.payMonth}.png',
    ).create(recursive: true);
    await imagePath.writeAsBytes(imageBytes);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(imagePath.path)],
        text: 'Payslip for ${widget.payMonth} (${widget.helperName})',
      ),
    );
  }

  Future<void> _openSignaturePad(AppStrings strings) async {
    if (_isSaved) return;
    final result = await showDialog<List<List<Offset>>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _SignaturePadDialog(
        initialStrokes: _signatureStrokes,
        strings: strings,
      ),
    );

    if (result != null) {
      setState(() {
        _signatureStrokes = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final strings = AppStrings(settings.language);
    final isPro = ref.watch(subscriptionProvider);
    final canSave = !isPro || _hasSigned;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_isIphoneDuo,
        title: Text(strings.payslipPreviewTitle),
      ),
      body: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Screenshot(
                    controller: _screenshotController,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Text(
                              strings.officialPayslip,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                          const Divider(height: 24),
                          _buildInfoRow(strings.employeeNameLabel, widget.helperName),
                          _buildInfoRow(strings.payMonthLabel, widget.payMonth),
                          if (widget.paymentMethod != null && widget.paymentMethod!.isNotEmpty)
                            _buildInfoRow(strings.paymentMethodLabel, widget.paymentMethod!),
                          const Divider(height: 24),
                          _buildAmountRow(strings.basicSalary, widget.baseSalary),
                          if (widget.foodAllowance > 0)
                            _buildAmountRow(strings.foodAllowance, widget.foodAllowance),
                          if (widget.overtimePay > 0)
                            _buildAmountRow(strings.overtimePayLabel, widget.overtimePay),
                          if (widget.bonus > 0)
                            _buildAmountRow(strings.bonusItemLabel, widget.bonus),
                          if (widget.unpaidLeaveDeduction > 0)
                            _buildAmountRow(strings.unpaidLeaveItemLabel, -widget.unpaidLeaveDeduction),
                          if (widget.deduction > 0)
                            _buildAmountRow(strings.deductionItemLabel, -widget.deduction),
                          const Divider(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                strings.netPayLabel,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              Text(
                                'HK\$ ${netPay.toStringAsFixed(1)}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.teal,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          InkWell(
                            onTap: _isSaved
                                ? null
                                : () {
                                    if (!isPro) {
                                      showPaywallSheet(context);
                                      return;
                                    }
                                    _openSignaturePad(strings);
                                  },
                            borderRadius: BorderRadius.circular(8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  strings.employeeSignatureLabel,
                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                                Expanded(
                                  child: Container(
                                    height: 44,
                                    decoration: const BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(color: Colors.grey, width: 1),
                                      ),
                                    ),
                                    child: _signatureStrokes.isEmpty
                                        ? Align(
                                            alignment: Alignment.bottomCenter,
                                            child: Padding(
                                              padding: const EdgeInsets.only(bottom: 4),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    _isSaved ? strings.notSigned : strings.tapToSign,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.black26,
                                                    ),
                                                  ),
                                                  if (!_isSaved && !isPro) ...[
                                                    const SizedBox(width: 6),
                                                    const ProBadge(fontSize: 9),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          )
                                        : FittedBox(
                                            fit: BoxFit.contain,
                                            child: SizedBox(
                                              width: 300,
                                              height: 150,
                                              child: CustomPaint(
                                                painter: _SignaturePainter(
                                                  strokes: _signatureStrokes,
                                                ),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!_isSaved) ...[
                    if (isPro && !_hasSigned)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          strings.signRequiredHint,
                          style: const TextStyle(fontSize: 12, color: Colors.orange),
                        ),
                      ),
                    if (!_isIphoneDuo)
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton.icon(
                          onPressed: canSave ? () => _savePayrollRecord(strings) : null,
                          icon: const Icon(Icons.save_alt),
                          label: Text(strings.savePayrollBtn),
                        ),
                      ),
                  ] else if (!_isIphoneDuo) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: () {
                          if (!isPro) {
                            showPaywallSheet(context);
                            return;
                          }
                          _sharePayslip();
                        },
                        icon: const Icon(Icons.share),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(strings.sharePayslipBtn),
                            if (!isPro) ...[
                              const SizedBox(width: 8),
                              const ProBadge(),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_isIphoneDuo)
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
                  if (!_isSaved)
                    GestureDetector(
                      onTap: canSave ? () => _savePayrollRecord(strings) : null,
                      child: Opacity(
                        opacity: canSave ? 1.0 : 0.4,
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
                              Icons.save_alt_rounded,
                              color: isDark ? Colors.white : Colors.black87,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: () {
                        if (!isPro) {
                          showPaywallSheet(context);
                          return;
                        }
                        _sharePayslip();
                      },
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
                            Icons.share_rounded,
                            color: isDark ? Colors.white : Colors.black87,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black54)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmountRow(String label, double amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.black87)),
          Text(
            'HK\$ ${amount.toStringAsFixed(1)}',
            style: const TextStyle(color: Colors.black87),
          ),
        ],
      ),
    );
  }
}

class _SignaturePadDialog extends StatefulWidget {
  final List<List<Offset>> initialStrokes;
  final AppStrings strings;

  const _SignaturePadDialog({
    required this.initialStrokes,
    required this.strings,
  });

  @override
  State<_SignaturePadDialog> createState() => _SignaturePadDialogState();
}

class _SignaturePadDialogState extends State<_SignaturePadDialog> {
  late List<List<Offset>> _strokes;

  @override
  void initState() {
    super.initState();
    _strokes = widget.initialStrokes.map((s) => List<Offset>.from(s)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.strings.eSignTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.strings.eSignHint,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          Container(
            width: 300,
            height: 150,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.grey.shade400),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: GestureDetector(
                onPanStart: (details) {
                  setState(() {
                    _strokes.add([details.localPosition]);
                  });
                },
                onPanUpdate: (details) {
                  setState(() {
                    if (_strokes.isNotEmpty) {
                      _strokes.last.add(details.localPosition);
                    }
                  });
                },
                child: CustomPaint(
                  size: const Size(300, 150),
                  painter: _SignaturePainter(strokes: _strokes),
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() {
              _strokes.clear();
            });
          },
          child: Text(widget.strings.clearBtn),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.strings.cancelBtn),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _strokes),
          child: Text(widget.strings.confirmBtn),
        ),
      ],
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;

  _SignaturePainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black87
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.5, paint);
      } else {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
