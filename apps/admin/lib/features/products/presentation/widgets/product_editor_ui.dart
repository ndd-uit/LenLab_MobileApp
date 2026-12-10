import 'package:flutter/material.dart';

/// Visual treatment shared by the product form and its inline inventory editor.
abstract final class ProductEditorUi {
  static const ink = Color(0xFF6B3510);
  static const text = Color(0xFF292C33);
  static const muted = Color(0xFF737883);
  static const border = Color(0xFFE5E7EB);
  static const surface = Color(0xFFF7F8FA);
  static const warm = Color(0xFFFAEFE4);

  static const heading = TextStyle(
    fontFamily: 'packages/lenlab_shared/Inter',
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: text,
  );
  static const caption = TextStyle(
    fontFamily: 'packages/lenlab_shared/Inter',
    fontSize: 12,
    height: 1.5,
    color: muted,
  );

  static InputDecoration input(String label, {String? suffix}) =>
      InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        filled: true,
        fillColor: Colors.white,
        suffixText: suffix,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: ink, width: 1.5),
        ),
        errorMaxLines: 3,
      );

  static ButtonStyle get primary => FilledButton.styleFrom(
    backgroundColor: ink,
    foregroundColor: Colors.white,
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );

  static Widget card({required Widget child, Color color = surface}) =>
      Material(
        color: color,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      );

  static Widget pair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 460 ||
          MediaQuery.textScalerOf(context).scale(14) > 19) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 16),
          Expanded(child: second),
        ],
      );
    },
  );
}
