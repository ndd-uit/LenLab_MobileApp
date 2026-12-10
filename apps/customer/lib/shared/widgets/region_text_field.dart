import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class RegionTextField extends StatefulWidget {
  const RegionTextField({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    required this.decoration,
    required this.options,
  });
  final String? value;
  final String label;
  final ValueChanged<String?>? onChanged;
  final InputDecoration decoration;
  final List<String> options;
  @override
  State<RegionTextField> createState() => _RegionTextFieldState();
}

class _RegionTextFieldState extends State<RegionTextField> {
  late final controller = TextEditingController(text: widget.value ?? '');
  late final focus = FocusNode()..addListener(_handleFocus);
  bool open = false;
  bool showAll = false;

  void _handleFocus() {
    if (!focus.hasFocus && open) setState(() => open = false);
  }

  static String _fold(String value) => value
      .toLowerCase()
      .trim()
      .replaceAll(RegExp('[àáạảãâầấậẩẫăằắặẳẵ]'), 'a')
      .replaceAll(RegExp('[èéẹẻẽêềếệểễ]'), 'e')
      .replaceAll(RegExp('[ìíịỉĩ]'), 'i')
      .replaceAll(RegExp('[òóọỏõôồốộổỗơờớợởỡ]'), 'o')
      .replaceAll(RegExp('[ùúụủũưừứựửữ]'), 'u')
      .replaceAll(RegExp('[ỳýỵỷỹ]'), 'y')
      .replaceAll('đ', 'd')
      .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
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
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    final query = showAll ? '' : _fold(controller.text);
    final matches = open && enabled
        ? widget.options.where((value) => _fold(value).contains(query)).toList()
        : const <String>[];
    return TextFieldTapRegion(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: controller,
            focusNode: focus,
            enabled: enabled,
            decoration: widget.decoration.copyWith(
              suffixIcon: IconButton(
                tooltip: 'Mở danh sách ${widget.label.toLowerCase()}',
                icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                onPressed: enabled && widget.options.isNotEmpty
                    ? () {
                        if (!open) focus.requestFocus();
                        setState(() {
                          open = !open;
                          showAll = open;
                        });
                      }
                    : null,
              ),
            ),
            onTap: () => setState(() {
              open = true;
              showAll = false;
            }),
            onChanged: (value) {
              setState(() {
                open = true;
                showAll = false;
              });
              widget.onChanged?.call(value);
            },
            textInputAction: TextInputAction.next,
            validator: (v) => v == null || v.trim().isEmpty
                ? 'Vui lòng nhập ${widget.label.toLowerCase()}.'
                : null,
          ),
          if (matches.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Material(
                color: DropdownAppearance.customerSurface,
                surfaceTintColor: Colors.transparent,
                elevation: 4,
                shadowColor: DropdownAppearance.shadow,
                shape: const RoundedRectangleBorder(
                  borderRadius: DropdownAppearance.radius,
                  side: BorderSide(color: DropdownAppearance.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(6),
                    shrinkWrap: true,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.manual,
                    itemCount: matches.length,
                    itemBuilder: (context, index) => ListTile(
                      dense: true,
                      minTileHeight: 44,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      selected: matches[index] == controller.text,
                      selectedTileColor: DropdownAppearance.selected,
                      selectedColor: DropdownAppearance.foreground,
                      hoverColor: DropdownAppearance.hover,
                      title: Text(
                        matches[index],
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                      trailing: matches[index] == controller.text
                          ? const Icon(
                              Icons.check_rounded,
                              color: DropdownAppearance.foreground,
                              size: 18,
                            )
                          : null,
                      onTap: () {
                        final value = matches[index];
                        controller.text = value;
                        setState(() => open = false);
                        widget.onChanged?.call(value);
                        focus.unfocus();
                      },
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
