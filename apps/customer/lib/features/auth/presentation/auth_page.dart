import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../app/navigation.dart';
import '../../../app/auth_return_intent.dart';
import '../data/api_customer_auth_source.dart';
import 'login_layout.dart';
import 'register_layout.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key, this.register = false, this.returnIntent});
  final bool register;
  final AuthReturnIntent? returnIntent;
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final form = GlobalKey<FormState>();
  final identity = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      repeat = TextEditingController();
  bool hidden = true, busy = false;
  String? error;
  bool recoveryEnabled = false;
  ApiCustomerAuthSource? checkedSource;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final source = CustomerScope.of(context).authSource;
    if (widget.register ||
        source is! ApiCustomerAuthSource ||
        identical(source, checkedSource))
      return;
    checkedSource = source;
    recoveryEnabled = false;
    source.recoveryEnabled().then((enabled) {
      if (mounted && identical(source, checkedSource) && enabled) {
        setState(() => recoveryEnabled = true);
      }
    });
  }

  @override
  void dispose() {
    for (final c in [identity, password, name, repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    if (!(form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final store = CustomerScope.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    var applied = false;
    try {
      applied = widget.register
          ? await store.register(
              name: name.text,
              identity: identity.text,
              password: password.text,
              canApply: () => mounted,
            )
          : await store.signIn(
              identity: identity.text,
              password: password.text,
              canApply: () => mounted,
            );
    } catch (e, stack) {
      showAuthError(e, stack);
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted && applied) finishAuthentication(store);
  }

  Future<void> google() async {
    if (busy) return;
    final store = CustomerScope.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    var applied = false;
    try {
      applied = await store.signInWithGoogle(canApply: () => mounted);
    } catch (e, stack) {
      showAuthError(e, stack);
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted && applied) finishAuthentication(store);
  }

  void finishAuthentication(LenlabStore store) {
    if (widget.returnIntent case final intent?) {
      intent.complete(context, store);
    } else {
      home(context);
    }
  }

  void showAuthError(Object failure, StackTrace stack) {
    if (failure is! RepositoryException) {
      debugPrintStack(
        label: 'Customer authentication: ${failure.runtimeType}',
        stackTrace: stack,
      );
    }
    if (!mounted) return;
    setState(
      () => error = failure is RepositoryException
          ? failure.message
          : 'Chưa thể hoàn tất đăng nhập. Vui lòng thử lại.',
    );
  }

  @override
  Widget build(BuildContext context) => !widget.register
      ? LoginLayout(
          formKey: form,
          identity: identity,
          password: password,
          hidden: hidden,
          busy: busy,
          error: error,
          onTogglePassword: () => setState(() => hidden = !hidden),
          onSubmit: submit,
          onForgot: recoveryEnabled
              ? () => Navigator.pushNamed(context, '/forgot-password')
              : null,
          onGoogle: google,
          onRegister: () => Navigator.pushReplacementNamed(
            context,
            '/register',
            arguments: widget.returnIntent,
          ),
        )
      : RegisterLayout(
          formKey: form,
          emailOnly:
              CustomerScope.of(context).authSource is! MockCustomerAuthSource,
          name: name,
          identity: identity,
          password: password,
          repeat: repeat,
          hidden: hidden,
          busy: busy,
          error: error,
          onTogglePassword: () => setState(() => hidden = !hidden),
          onSubmit: submit,
          onGoogle: google,
          onLogin: () => Navigator.pushReplacementNamed(
            context,
            '/login',
            arguments: widget.returnIntent,
          ),
        );
}
