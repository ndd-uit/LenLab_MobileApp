import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

const profileEditorNode = '2026:3961';
InputDecoration profileEditorDecoration({
  String? hint,
  String? icon,
  double width = 15,
  double height = 15,
  bool filled = false,
  Widget? suffix,
}) => InputDecoration(
  isDense: true,
  constraints: const BoxConstraints(minHeight: 48),
  hintText: hint,
  hintStyle: const TextStyle(fontSize: 16, color: Color(0xFF523A30)),
  filled: true,
  fillColor: filled
      ? P2.rose.withValues(alpha: .65)
      : Colors.white.withValues(alpha: .05),
  contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(24),
    borderSide: BorderSide(color: filled ? Colors.transparent : P2.brown),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(24),
    borderSide: BorderSide(color: filled ? Colors.transparent : P2.brown),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(24),
    borderSide: const BorderSide(color: P2.ink),
  ),
  suffixIcon:
      suffix ??
      (icon == null
          ? null
          : SizedBox(
              width: 44,
              child: Center(
                child: P2Asset.node(
                  profileEditorNode,
                  icon,
                  width: width,
                  height: height,
                ),
              ),
            )),
  suffixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
);

class ProfileEditorField extends StatelessWidget {
  const ProfileEditorField({
    super.key,
    required this.label,
    required this.child,
  });
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w500,
            color: P2.brown,
          ),
        ),
      ),
      child,
    ],
  );
}
