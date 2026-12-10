import 'package:flutter/material.dart';

const adminListInk = Color(0xFF111827);
const adminListMuted = Color(0xFF6B7280);
const adminListBorder = Color(0xFFE5E7EB);
const adminControlSize = 44.0;
const adminAccent = Color(0xFFD1A373);
const adminDanger = Color(0xFFDC2626);
const adminBadgePadding = EdgeInsets.symmetric(horizontal: 10, vertical: 3);
const adminBadgeRadius = 99.0;
const adminDialogTitlePadding = EdgeInsets.fromLTRB(24, 24, 24, 16);
const adminDialogContentPadding = EdgeInsets.fromLTRB(24, 0, 24, 20);
const adminDialogActionsPadding = EdgeInsets.fromLTRB(24, 12, 24, 20);

Widget adminStatusBadge(
  String label, {
  required Color background,
  required Color foreground,
}) => Container(
  padding: adminBadgePadding,
  decoration: BoxDecoration(
    color: background,
    borderRadius: BorderRadius.circular(adminBadgeRadius),
  ),
  child: Text(
    label,
    maxLines: 1,
    style: TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      color: foreground,
    ),
  ),
);
const adminHeaderPadding = EdgeInsets.symmetric(horizontal: 24, vertical: 16);
const adminPagePadding = EdgeInsets.all(24);
const adminTableCellPadding = EdgeInsets.symmetric(
  horizontal: 16,
  vertical: 12,
);
const adminPageTitleStyle = TextStyle(
  fontSize: 24,
  height: 32 / 24,
  fontWeight: FontWeight.w700,
  color: adminListInk,
);

Widget adminTableHeading(String label, {bool centered = false}) => Padding(
  padding: adminTableCellPadding,
  child: Text(
    label,
    textAlign: centered ? TextAlign.center : TextAlign.start,
    style: const TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w700,
      color: adminListMuted,
    ),
  ),
);

Widget adminTableAction({
  Key? key,
  required String tooltip,
  required IconData icon,
  VoidCallback? onPressed,
}) => IconButton(
  key: key,
  tooltip: tooltip,
  onPressed: onPressed,
  constraints: const BoxConstraints.tightFor(
    width: adminControlSize,
    height: adminControlSize,
  ),
  icon: Icon(icon, size: 20),
);

String adminListMoney(int value) =>
    '${value.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')}₫';

BoxDecoration adminListSurface() => BoxDecoration(
  color: Colors.white,
  border: Border.all(color: adminListBorder),
  borderRadius: BorderRadius.circular(16),
  boxShadow: const [
    BoxShadow(color: Color(0x0D000000), offset: Offset(0, 1), blurRadius: 2),
  ],
);
