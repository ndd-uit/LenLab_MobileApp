import 'package:flutter/material.dart';

class SizeGuidePage extends StatelessWidget {
  const SizeGuidePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Hướng dẫn chọn kích thước')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: const [
        Text(
          '1. Dùng thước dây mềm, đo vòng ngực, vai, chiều dài áo và tay theo kiểu sản phẩm bạn muốn đặt.',
        ),
        SizedBox(height: 16),
        Text(
          '2. Đối chiếu số đo với mô tả và biến thể của từng sản phẩm. Kích thước đồ len thay đổi theo mẫu, chất liệu và độ co giãn.',
        ),
        SizedBox(height: 16),
        Text(
          '3. Nếu chưa chắc, gửi số đo và ảnh mẫu qua mục Đặt theo mẫu hoặc Nhắn nhân viên trước khi chọn mua.',
        ),
      ],
    ),
  );
}
