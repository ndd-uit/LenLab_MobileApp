import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/navigation.dart';
import '../../../shared/widgets/header_widgets.dart';

class SizeGuidePage extends StatelessWidget {
  const SizeGuidePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const HeaderBackButton(),
      leadingWidth: 60,
      toolbarHeight: 72,
      title: const Text(
        'Hướng dẫn chọn kích thước',
        maxLines: 2,
        textAlign: TextAlign.center,
      ),
      actions: const [SizedBox(width: 60)],
    ),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Chọn kích thước phù hợp',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: P2.brown,
              ),
            ),
            const SizedBox(height: 20),
            for (final step in const [
              (
                '1',
                'Đo kích thước',
                'Dùng thước dây mềm, đo vòng ngực, vai, chiều dài áo và tay theo kiểu sản phẩm bạn định mua.',
              ),
              (
                '2',
                'Đối chiếu sản phẩm',
                'Đối chiếu số đo với mô tả và phân loại của từng sản phẩm. Kích thước đồ len thay đổi theo mẫu, chất liệu và độ co giãn.',
              ),
              (
                '3',
                'Nhờ LENLAB tư vấn',
                'Nếu chưa chắc, gửi số đo cho nhân viên tại Trung tâm hỗ trợ trước khi chọn mua.',
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: P2.rose,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: P2.cream,
                        child: Text(
                          step.$1,
                          style: const TextStyle(
                            color: P2.brown,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              step.$2,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: P2.brown,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              step.$3,
                              style: const TextStyle(
                                height: 1.5,
                                color: P2.brown,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      top: false,
      minimum: const EdgeInsets.all(16),
      child: ElevatedButton.icon(
        onPressed: () => go(context, '/live-support'),
        icon: const Icon(Icons.headset_mic_outlined, size: 20),
        label: const Text('Liên hệ hỗ trợ'),
        style: ElevatedButton.styleFrom(
          backgroundColor: P2.authButton,
          foregroundColor: P2.brown,
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
        ),
      ),
    ),
  );
}
