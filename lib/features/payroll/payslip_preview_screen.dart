import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

class PayslipPreviewScreen extends StatefulWidget {
  final String helperName;
  final String payMonth;
  final double baseSalary;
  final double foodAllowance;
  final double overtimePay;
  final double unpaidLeaveDeduction;
  final double bonus;
  final double deduction;

  const PayslipPreviewScreen({
    super.key,
    required this.helperName,
    required this.payMonth,
    required this.baseSalary,
    required this.foodAllowance,
    this.overtimePay = 0,
    this.unpaidLeaveDeduction = 0,
    this.bonus = 0,
    this.deduction = 0,
  });

  @override
  State<PayslipPreviewScreen> createState() => _PayslipPreviewScreenState();
}

class _PayslipPreviewScreenState extends State<PayslipPreviewScreen> {
  final ScreenshotController _screenshotController = ScreenshotController();

  double get netPay =>
      widget.baseSalary +
      widget.foodAllowance +
      widget.overtimePay +
      widget.bonus -
      widget.unpaidLeaveDeduction -
      widget.deduction;

  Future<void> _sharePayslip() async {
    final Uint8List? imageBytes = await _screenshotController.capture(
      pixelRatio: 3.0, // 高清輸出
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('糧單預覽 Payslip Preview')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 被截圖嘅糧單區域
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
                    const Center(
                      child: Text(
                        '電子糧單 OFFICIAL PAYSLIP',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const Divider(height: 24),
                    _buildInfoRow('僱員姓名 Employee', widget.helperName),
                    _buildInfoRow('支薪月份 Month', widget.payMonth),
                    const Divider(height: 24),
                    _buildAmountRow('基本月薪 Basic Salary', widget.baseSalary),
                    _buildAmountRow('膳食津貼 Food Allowance', widget.foodAllowance),
                    if (widget.overtimePay > 0)
                      _buildAmountRow('加班費 Overtime Pay', widget.overtimePay),
                    if (widget.bonus > 0)
                      _buildAmountRow('額外津貼/補水 Bonus', widget.bonus),
                    if (widget.unpaidLeaveDeduction > 0)
                      _buildAmountRow('無薪假扣款 Unpaid Leave', -widget.unpaidLeaveDeduction),
                    if (widget.deduction > 0)
                      _buildAmountRow('扣減項目 Deduction', -widget.deduction),
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '實發金額 Net Pay',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
                    const Text(
                      '僱員確認簽署 Employee Signature: ___________________',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: _sharePayslip,
                icon: const Icon(Icons.share),
                label: const Text('WhatsApp / 分享糧單圖片'),
              ),
            ),
          ],
        ),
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
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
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
          Text(label),
          Text('HK\$ ${amount.toStringAsFixed(1)}'),
        ],
      ),
    );
  }
}
