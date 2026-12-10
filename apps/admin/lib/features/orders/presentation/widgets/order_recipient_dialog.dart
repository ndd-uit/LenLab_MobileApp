import '../../../../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';

class OrderRecipientDialog extends StatefulWidget {
  const OrderRecipientDialog({
    super.key,
    required this.name,
    required this.phone,
    required this.onSave,
  });

  final String name, phone;
  final Future<void> Function(String name, String phone) onSave;

  @override
  State<OrderRecipientDialog> createState() => _OrderRecipientDialogState();
}

class _OrderRecipientDialogState extends State<OrderRecipientDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late final _phone = TextEditingController(text: widget.phone);
  bool _saving = false;
  String? _error;

  String get _normalizedPhone => _phone.text.replaceAll(RegExp(r'\s+'), '');

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_name.text.trim(), _normalizedPhone);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      titlePadding: adminDialogTitlePadding,
      contentPadding: adminDialogContentPadding,
      actionsPadding: adminDialogActionsPadding,
      title: const Text('Sửa người nhận'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Tên người nhận'),
              validator: (value) {
                final name = value?.trim() ?? '';
                if (name.isEmpty) return 'Nhập tên người nhận.';
                if (name.length > 255) return 'Tên tối đa 255 ký tự.';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phone,
              enabled: !_saving,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại người nhận',
              ),
              onFieldSubmitted: (_) => _submit(),
              validator: (_) =>
                  RegExp(r'^\+?[0-9]{8,15}$').hasMatch(_normalizedPhone)
                  ? null
                  : 'Nhập số điện thoại hợp lệ.',
            ),
            if (_error case final message?) ...[
              const SizedBox(height: 12),
              Semantics(liveRegion: true, child: Text(message)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Đang lưu…' : 'Lưu người nhận'),
        ),
      ],
    ),
  );
}
