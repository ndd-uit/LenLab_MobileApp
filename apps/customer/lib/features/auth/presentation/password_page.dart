import 'package:flutter/material.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key, this.change = false});
  final bool change;
  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  final email = TextEditingController(),
      token = TextEditingController(),
      current = TextEditingController(),
      password = TextEditingController(),
      repeat = TextEditingController();
  bool busy = false;
  String? error, message;
  @override
  void dispose() {
    for (final c in [email, token, current, password, repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(bool send) async {
    if (busy) return;
    if (send &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.text.trim())) {
      setState(() => error = 'Nhập email hợp lệ.');
      return;
    }
    if (!send &&
        (password.text.length < 6 ||
            password.text.length > 128 ||
            password.text != repeat.text)) {
      setState(
        () => error =
            'Mật khẩu mới cần từ 6 đến 128 ký tự và xác nhận trùng khớp.',
      );
      return;
    }
    if (!send &&
        !widget.change &&
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(token.text.trim())) {
      setState(() => error = 'Nhập mã khôi phục trong email.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      message = null;
    });
    try {
      final data = await CustomerApi(CustomerScope.of(context)).request(
        send
            ? '/auth/forgot-password'
            : widget.change
            ? '/auth/change-password'
            : '/auth/reset-password',
        method: 'POST',
        authenticated: widget.change,
        body: send
            ? {'email': email.text.trim()}
            : widget.change
            ? {'currentPassword': current.text, 'password': password.text}
            : {'token': token.text.trim(), 'password': password.text},
      );
      if (mounted)
        setState(() => message = data['message'] as String? ?? 'Đã thực hiện.');
      if (!send) {
        password.clear();
        repeat.clear();
        current.clear();
        token.clear();
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.change ? 'Đổi mật khẩu' : 'Khôi phục mật khẩu'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (!widget.change) ...[
          const Text(
            'Nhập email để nhận mã dùng một lần. Nếu tài khoản đăng nhập bằng Google, hãy tiếp tục dùng nút Google.',
          ),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          TextButton(
            onPressed: busy ? null : () => run(true),
            child: const Text('Gửi mã khôi phục'),
          ),
          TextField(
            controller: token,
            maxLength: 64,
            decoration: const InputDecoration(
              labelText: 'Mã khôi phục trong email',
            ),
          ),
        ] else
          TextField(
            controller: current,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Mật khẩu hiện tại'),
          ),
        TextField(
          controller: password,
          obscureText: true,
          maxLength: 128,
          decoration: const InputDecoration(labelText: 'Mật khẩu mới'),
        ),
        TextField(
          controller: repeat,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Nhập lại mật khẩu mới'),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(error!, style: const TextStyle(color: Colors.red)),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(message!),
          ),
        FilledButton(
          onPressed: busy ? null : () => run(false),
          child: Text(
            busy
                ? 'Đang xử lý…'
                : widget.change
                ? 'Đổi mật khẩu'
                : 'Đặt lại mật khẩu',
          ),
        ),
      ],
    ),
  );
}
