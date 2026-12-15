import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/widgets/header_widgets.dart';
import '../../profile/presentation/widgets/profile_editor_fields.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key, this.change = false, this.api});
  final bool change;
  final CustomerApi? api;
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
  final changeForm = GlobalKey<FormState>();
  final recoveryForm = GlobalKey<FormState>();
  bool codeRequested = false, resetDone = false;
  final hidden = [true, true, true];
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
    if (!widget.change &&
        !send &&
        (!codeRequested ||
            resetDone ||
            !(recoveryForm.currentState?.validate() ?? false)))
      return;
    if (widget.change &&
        !send &&
        !(changeForm.currentState?.validate() ?? false))
      return;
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
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    try {
      final data = await (widget.api ?? CustomerApi(CustomerScope.of(context)))
          .request(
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
      if (!mounted || !store.isCurrentSession(actor)) return;
      setState(() {
        message = data['message'] as String? ?? 'Đã thực hiện.';
        if (!widget.change) {
          if (send) {
            codeRequested = true;
            token.clear();
          } else
            resetDone = true;
        }
      });
      if (!send) {
        password.clear();
        repeat.clear();
        current.clear();
        token.clear();
      }
    } catch (e) {
      if (mounted && store.isCurrentSession(actor))
        setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.change &&
        CustomerScope.of(context).currentUser?.hasPassword == false) {
      return Scaffold(
        appBar: AppBar(title: const Text('Bảo mật tài khoản')),
        body: const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Bạn đăng nhập bằng Google. Hãy quản lý mật khẩu trong Tài khoản Google.',
          ),
        ),
      );
    }
    return widget.change ? changePage(context) : recoveryPage(context);
  }

  Widget recoveryPage(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const HeaderBackButton(),
      title: const Text('Khôi phục mật khẩu'),
    ),
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
            child: Form(
              key: recoveryForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: CircleAvatar(
                      radius: 26,
                      backgroundColor: Color(0xFFEDE6F5),
                      child: Icon(
                        Icons.lock_reset_rounded,
                        color: Color(0xFF7551B0),
                        size: 26,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    resetDone
                        ? 'Đã đặt lại mật khẩu'
                        : codeRequested
                        ? 'Tạo mật khẩu mới'
                        : 'Nhận mã khôi phục',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: P2.brown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    resetDone
                        ? 'Bạn có thể đăng nhập bằng mật khẩu mới.'
                        : codeRequested
                        ? 'Kiểm tra email ${email.text.trim()} và sao chép đầy đủ mã vào ô bên dưới.'
                        : 'Nhập email của tài khoản. Nếu bạn đăng nhập bằng Google, hãy tiếp tục sử dụng nút Google.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: P2.brown,
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (!codeRequested)
                    ProfileEditorField(
                      label: 'Email',
                      child: TextField(
                        key: const ValueKey('recovery-email'),
                        controller: email,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.send,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.email],
                        onSubmitted: (_) => run(true),
                        decoration: profileEditorDecoration(
                          hint: 'Nhập email của bạn',
                          suffix: const Icon(Icons.mail_outline, size: 21),
                        ),
                      ),
                    ),
                  if (codeRequested && !resetDone) ...[
                    ProfileEditorField(
                      label: 'Mã khôi phục trong email',
                      child: TextFormField(
                        key: const ValueKey('recovery-token'),
                        controller: token,
                        enabled: !busy,
                        autocorrect: false,
                        enableSuggestions: false,
                        maxLength: 64,
                        textInputAction: TextInputAction.next,
                        validator: (value) =>
                            RegExp(r'^[a-f0-9]{64}$')
                                .hasMatch((value ?? '').trim())
                            ? null
                            : 'Vui lòng dán đầy đủ mã khôi phục trong email.',
                        decoration: profileEditorDecoration(
                          hint: 'Dán mã khôi phục',
                        ).copyWith(counterText: ''),
                      ),
                    ),
                    const SizedBox(height: 20),
                    passwordField('Mật khẩu mới', password, 1),
                    const SizedBox(height: 20),
                    passwordField('Nhập lại mật khẩu mới', repeat, 2),
                  ],
                  if (error != null || message != null) ...[
                    const SizedBox(height: 20),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: error != null
                              ? const Color(0xFFFFECE8)
                              : const Color(0xFFEAF3E8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          error ?? message!,
                          style: TextStyle(
                            height: 1.5,
                            color: error != null
                                ? const Color(0xFFA33225)
                                : P2.green,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  ElevatedButton(
                    key: const ValueKey('recovery-submit'),
                    onPressed: busy
                        ? null
                        : resetDone
                        ? () =>
                              Navigator.pushReplacementNamed(context, '/login')
                        : () => run(!codeRequested),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: P2.authButton,
                      foregroundColor: P2.brown,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            resetDone
                                ? 'Về đăng nhập'
                                : codeRequested
                                ? 'Đặt lại mật khẩu'
                                : 'Gửi mã khôi phục',
                          ),
                  ),
                  if (codeRequested && !resetDone) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: busy ? null : () => run(true),
                          child: const Text('Gửi lại mã'),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  codeRequested = false;
                                  token.clear();
                                  password.clear();
                                  repeat.clear();
                                  error = null;
                                  message = null;
                                }),
                          child: const Text('Đổi email'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget passwordField(
    String label,
    TextEditingController controller,
    int index,
  ) => ProfileEditorField(
    label: label,
    child: TextFormField(
      key: ValueKey('${widget.change ? 'change' : 'reset'}-password-$index'),
      controller: controller,
      enabled: !busy,
      obscureText: hidden[index],
      autocorrect: false,
      enableSuggestions: false,
      maxLength: 128,
      autofillHints: [
        index == 0 ? AutofillHints.password : AutofillHints.newPassword,
      ],
      textInputAction: index == 2 ? TextInputAction.done : TextInputAction.next,
      onFieldSubmitted: index == 2 ? (_) => run(false) : null,
      validator: (value) {
        final text = value ?? '';
        if (text.isEmpty)
          return index == 2
              ? 'Vui lòng xác nhận mật khẩu mới.'
              : 'Vui lòng nhập ${label.toLowerCase()}.';
        if (index == 1 && (text.length < 6 || text.length > 128))
          return 'Mật khẩu cần từ 6 đến 128 ký tự.';
        if (index == 2 && text != password.text)
          return 'Mật khẩu xác nhận chưa trùng khớp.';
        return null;
      },
      decoration:
          profileEditorDecoration(
            hint: index == 0
                ? 'Nhập mật khẩu hiện tại'
                : index == 1
                ? 'Nhập mật khẩu mới'
                : 'Nhập lại mật khẩu mới',
            suffix: IconButton(
              tooltip:
                  '${hidden[index] ? 'Hiện' : 'Ẩn'} ${label.toLowerCase()}',
              onPressed: busy
                  ? null
                  : () => setState(() => hidden[index] = !hidden[index]),
              icon: Icon(
                hidden[index]
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 21,
                color: P2.brown,
              ),
            ),
          ).copyWith(
            counterText: '',
            helperText: index == 1 ? 'Từ 6 đến 128 ký tự.' : null,
          ),
    ),
  );

  Widget changePage(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const HeaderBackButton(),
      title: const Text('Đổi mật khẩu'),
    ),
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: changeForm,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.center,
                    child: CircleAvatar(
                      radius: 26,
                      backgroundColor: Color(0xFFEDE6F5),
                      child: Icon(
                        Icons.lock_outline,
                        color: Color(0xFF7551B0),
                        size: 26,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Bảo mật tài khoản',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: P2.brown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Nhập mật khẩu hiện tại và tạo mật khẩu mới cho tài khoản của bạn.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: P2.brown,
                    ),
                  ),
                  const SizedBox(height: 28),
                  passwordField('Mật khẩu hiện tại', current, 0),
                  const SizedBox(height: 20),
                  passwordField('Mật khẩu mới', password, 1),
                  const SizedBox(height: 20),
                  passwordField('Nhập lại mật khẩu mới', repeat, 2),
                  if (error != null || message != null) ...[
                    const SizedBox(height: 20),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: error != null
                              ? const Color(0xFFFFECE8)
                              : const Color(0xFFEAF3E8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          error ?? message!,
                          style: TextStyle(
                            height: 1.5,
                            color: error != null
                                ? const Color(0xFFA33225)
                                : P2.green,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  ElevatedButton(
                    onPressed: busy ? null : () => run(false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: P2.authButton,
                      foregroundColor: P2.brown,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Đổi mật khẩu',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
