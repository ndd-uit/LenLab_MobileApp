import 'package:flutter/material.dart';

/// Free text supports delivery locations without relying on a partial demo list.
class RegionTextField extends StatefulWidget {
  const RegionTextField({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.decoration,
  });
  final String? value;
  final String label;
  final ValueChanged<String?>? onChanged;
  final InputDecoration decoration;
  @override
  State<RegionTextField> createState() => _RegionTextFieldState();
}

class _RegionTextFieldState extends State<RegionTextField> {
  late final controller = TextEditingController(text: widget.value ?? '');
  @override
  void didUpdateWidget(covariant RegionTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.value ?? '';
    if (value != controller.text)
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    decoration: widget.decoration,
    onChanged: widget.onChanged,
    textInputAction: TextInputAction.next,
    validator: (v) => v == null || v.trim().isEmpty
        ? 'Vui lòng nhập ${widget.label.toLowerCase()}.'
        : null,
  );
}
