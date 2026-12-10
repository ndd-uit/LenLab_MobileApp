import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

abstract final class CustomerFilterColors {
  static Color background(bool selected) =>
      selected ? P2.categoryButton : P2.rose;

  static Color foreground(bool selected) =>
      selected ? Colors.white : const Color(0xFF523A30);
}
