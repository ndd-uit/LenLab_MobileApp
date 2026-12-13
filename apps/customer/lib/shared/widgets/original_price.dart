import 'package:flutter/material.dart';

/// Draw the strike independently of the font's strikethrough metrics.
class OriginalPrice extends StatelessWidget {
  const OriginalPrice(this.label, {super.key, this.fontSize = 14});

  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Text(
          label,
          semanticsLabel: 'Giá gốc $label',
          maxLines: 1,
          style: TextStyle(
            fontSize: fontSize,
            color: const Color(0xFF71665F),
            height: 1.3,
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          height: 1.5,
          child: ColoredBox(color: Color(0xFF604F49)),
        ),
      ],
    );
  }
}
