import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class DropdownAppearance {
  static const radius = BorderRadius.all(Radius.circular(14));
  static const border = Color(0xFFE4DDD6);
  static const selected = Color(0xFFF6E8DB);
  static const hover = Color(0xFFFAF4EE);
  static const foreground = Color(0xFF6B3510);
  static const shadow = Color(0x24000000);
  static const maxHeight = 320.0;
  static const customerSurface = Color(0xFFF7F1E8);

  static PopupMenuThemeData popupTheme({required bool admin}) =>
      PopupMenuThemeData(
        color: admin ? Colors.white : customerSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shadowColor: shadow,
        position: PopupMenuPosition.under,
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
        shape: const RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: border),
        ),
      );
}

/// Open-menu content only; closed controls retain their original labels/icons.
class DropdownOption extends StatelessWidget {
  const DropdownOption({
    super.key,
    required this.child,
    this.selected = false,
    this.enabled = true,
  });
  final Widget child;
  final bool selected, enabled;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          Expanded(
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: enabled ? null : Colors.grey,
                fontWeight: FontWeight.w400,
              ),
              child: child,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 18,
            child: selected
                ? const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: DropdownAppearance.foreground,
                  )
                : null,
          ),
        ],
      ),
    ),
  );
}

List<DropdownMenuItem<T>>? _options<T>(
  List<DropdownMenuItem<T>>? items,
  T? value,
) => items
    ?.map(
      (item) => DropdownMenuItem<T>(
        value: item.value,
        enabled: item.enabled,
        onTap: item.onTap,
        alignment: item.alignment,
        child: DropdownOption(
          selected: item.value == value,
          enabled: item.enabled,
          child: item.child,
        ),
      ),
    )
    .toList();

List<Widget> _closed<T>(List<DropdownMenuItem<T>> items) => items
    .map(
      (item) =>
          Align(alignment: AlignmentDirectional.centerStart, child: item.child),
    )
    .toList();

/// Anchors filter menus below the control instead of over the selected row.
Widget styledDropdown<T>({
  Key? key,
  T? value,
  required List<DropdownMenuItem<T>>? items,
  required ValueChanged<T?>? onChanged,
  bool admin = false,
  bool isExpanded = false,
  bool isDense = false,
  Widget? icon,
  TextStyle? style,
  Widget? hint,
  Widget? disabledHint,
  VoidCallback? onTap,
  Widget? underline,
  FocusNode? focusNode,
  DropdownButtonBuilder? selectedItemBuilder,
  InputDecoration? decoration,
  bool matchControlWidth = false,
}) => _DropdownFocusHost(
  key: key,
  builder: (context, menuFocus, controlFocus, measuredWidth, measureWidth) {
    final triggerFocus = focusNode ?? controlFocus;
    final choices = items ?? <DropdownMenuItem<T>>[];
    final enabled = onChanged != null && choices.isNotEmpty;
    final index = choices.indexWhere((item) => item.value == value);
    final selected = !enabled && disabledHint != null
        ? disabledHint
        : index < 0
        ? hint
        : selectedItemBuilder?.call(context)[index] ?? choices[index].child;
    final width =
        ((matchControlWidth ? measuredWidth : null) ?? (admin ? 220.0 : 240.0))
            .clamp(0.0, MediaQuery.sizeOf(context).width - 16);
    return MenuAnchor(
      childFocusNode: triggerFocus,
      consumeOutsideTap: true,
      onOpen: () => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (menuFocus.context != null) menuFocus.requestFocus();
      }),
      alignmentOffset: const Offset(0, 8),
      style: MenuStyle(
        alignment: AlignmentDirectional.bottomStart,
        minimumSize: WidgetStatePropertyAll(Size(width, 0)),
        maximumSize: WidgetStatePropertyAll(
          Size(width, DropdownAppearance.maxHeight),
        ),
        backgroundColor: WidgetStatePropertyAll(
          admin ? Colors.white : DropdownAppearance.customerSurface,
        ),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(2),
        shadowColor: const WidgetStatePropertyAll(DropdownAppearance.shadow),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: DropdownAppearance.radius,
            side: BorderSide(
              color: admin
                  ? const Color(0xFFE5E7EB)
                  : DropdownAppearance.border,
            ),
          ),
        ),
      ),
      menuChildren: [
        for (final item in choices)
          MenuItemButton(
            focusNode:
                choices.indexOf(item) ==
                    choices.indexWhere((entry) => entry.enabled)
                ? menuFocus
                : null,
            onPressed: !enabled || !item.enabled
                ? null
                : () {
                    item.onTap?.call();
                    onChanged!(item.value);
                  },
            style: const ButtonStyle(
              backgroundColor: WidgetStatePropertyAll(Colors.transparent),
              overlayColor: WidgetStatePropertyAll(Color(0x0D000000)),
              padding: WidgetStatePropertyAll(EdgeInsets.zero),
              minimumSize: WidgetStatePropertyAll(Size(0, 44)),
            ),
            child: SizedBox(
              width: width - 12,
              child: DefaultTextStyle.merge(
                style: style,
                child: DropdownOption(
                  selected: item.value == value,
                  enabled: item.enabled,
                  child: item.child,
                ),
              ),
            ),
          ),
      ],
      builder: (context, controller, child) {
        void toggle() {
          if (controller.isOpen) {
            controller.close();
          } else {
            if (matchControlWidth) measureWidth();
            onTap?.call();
            controller.open();
          }
        }

        final row = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isExpanded)
              Expanded(child: selected ?? const SizedBox.shrink())
            else
              selected ?? const SizedBox.shrink(),
            IconTheme.merge(
              data: IconThemeData(
                color: enabled ? DropdownAppearance.foreground : Colors.grey,
                size: 22,
              ),
              child: AnimatedRotation(
                turns: controller.isOpen ? .5 : 0,
                duration: const Duration(milliseconds: 140),
                child:
                    icon ??
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
              ),
            ),
          ],
        );
        return Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.arrowDown): ActivateIntent(),
          },
          child: Semantics(
            button: true,
            enabled: enabled,
            child: InkWell(
              focusNode: triggerFocus,
              onTap: enabled ? toggle : null,
              borderRadius: DropdownAppearance.radius,
              child: DefaultTextStyle.merge(
                style: style,
                child: decoration != null
                    ? InputDecorator(
                        decoration: decoration.copyWith(enabled: enabled),
                        isEmpty: index < 0 && hint == null,
                        isFocused: triggerFocus.hasFocus,
                        child: row,
                      )
                    : ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: isDense ? 24 : 48,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            row,
                            if (!DropdownButtonHideUnderline.at(context) &&
                                underline != null)
                              underline,
                          ],
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  },
);

class _DropdownFocusHost extends StatefulWidget {
  const _DropdownFocusHost({super.key, required this.builder});
  final Widget Function(
    BuildContext,
    FocusNode,
    FocusNode,
    double?,
    VoidCallback,
  )
  builder;
  @override
  State<_DropdownFocusHost> createState() => _DropdownFocusHostState();
}

class _DropdownFocusHostState extends State<_DropdownFocusHost> {
  final menuFocus = FocusNode();
  final controlFocus = FocusNode();
  double? measuredWidth;
  void measureWidth() {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize && measuredWidth != box.size.width) {
      setState(() => measuredWidth = box.size.width);
    }
  }

  @override
  void initState() {
    super.initState();
    controlFocus.addListener(refreshFocus);
  }

  void refreshFocus() => setState(() {});
  @override
  void dispose() {
    menuFocus.dispose();
    controlFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    menuFocus,
    controlFocus,
    measuredWidth,
    measureWidth,
  );
}

FormField<T> styledDropdownFormField<T>({
  Key? key,
  T? initialValue,
  required List<DropdownMenuItem<T>>? items,
  required ValueChanged<T?>? onChanged,
  bool admin = false,
  bool isExpanded = false,
  bool isDense = true,
  Widget? icon,
  TextStyle? style,
  Widget? hint,
  InputDecoration? decoration,
  FormFieldValidator<T>? validator,
  FormFieldSetter<T>? onSaved,
  AutovalidateMode? autovalidateMode,
  VoidCallback? onTap,
  DropdownButtonBuilder? selectedItemBuilder,
}) => admin
    ? _AdminDropdownFormField<T>(
        key: key,
        initialValue: initialValue,
        items: items,
        onChanged: onChanged,
        icon: icon,
        style: style,
        hint: hint,
        decoration: decoration,
        validator: validator,
        onSaved: onSaved,
        autovalidateMode: autovalidateMode,
        onTap: onTap,
        selectedItemBuilder: selectedItemBuilder,
      )
    : DropdownButtonFormField<T>(
        key: key,
        initialValue: initialValue,
        items: _options(items, initialValue),
        selectedItemBuilder:
            selectedItemBuilder ??
            (items == null ? null : (_) => _closed(items)),
        onChanged: onChanged,
        onTap: onTap,
        isExpanded: isExpanded,
        isDense: isDense,
        icon: icon ?? const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
        iconEnabledColor: DropdownAppearance.foreground,
        style: style,
        hint: hint,
        decoration: decoration,
        validator: validator,
        onSaved: onSaved,
        autovalidateMode: autovalidateMode,
        focusColor: DropdownAppearance.hover,
        borderRadius: DropdownAppearance.radius,
        dropdownColor: admin
            ? Colors.white
            : DropdownAppearance.customerSurface,
        elevation: 2,
        menuMaxHeight: DropdownAppearance.maxHeight,
        itemHeight: null,
      );

/// Form fields use the same anchored menu as filters, while retaining Form
/// validation, saving, reset and changes to the caller's initial value.
class _AdminDropdownFormField<T> extends FormField<T> {
  _AdminDropdownFormField({
    super.key,
    super.initialValue,
    required List<DropdownMenuItem<T>>? items,
    required this.onChanged,
    Widget? icon,
    TextStyle? style,
    Widget? hint,
    InputDecoration? decoration,
    super.validator,
    super.onSaved,
    AutovalidateMode? autovalidateMode,
    VoidCallback? onTap,
    DropdownButtonBuilder? selectedItemBuilder,
  }) : super(
         enabled: onChanged != null && items != null && items.isNotEmpty,
         autovalidateMode: autovalidateMode ?? AutovalidateMode.disabled,
         builder: (state) => styledDropdown<T>(
           admin: true,
           value: state.value,
           items: items,
           isExpanded: true,
           matchControlWidth: true,
           style: style,
           icon: icon,
           hint: hint,
           onTap: onTap,
           selectedItemBuilder: selectedItemBuilder,
           decoration: (decoration ?? const InputDecoration()).copyWith(
             filled: true,
             fillColor: decoration?.fillColor ?? Colors.white,
             errorText: state.errorText,
           ),
           onChanged: onChanged == null
               ? null
               : (value) {
                   state.didChange(value);
                   onChanged(value);
                 },
         ),
       );
  final ValueChanged<T?>? onChanged;
  @override
  FormFieldState<T> createState() => _AdminDropdownFormFieldState<T>();
}

class _AdminDropdownFormFieldState<T> extends FormFieldState<T> {
  @override
  void didUpdateWidget(covariant _AdminDropdownFormField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue)
      setValue(widget.initialValue);
  }

  @override
  void reset() {
    super.reset();
    (widget as _AdminDropdownFormField<T>).onChanged?.call(value);
  }
}
