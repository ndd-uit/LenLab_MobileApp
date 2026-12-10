import 'package:flutter/material.dart';

import 'widgets.dart';

/// Stable keys stored on categories and shared by the two applications.
const categoryIcons = {
  'default': (
    label: 'Mặc định',
    asset: 'imgContainer4',
    width: 25.0,
    height: 25.0,
  ),
  'materials': (
    label: 'Nguyên vật liệu',
    asset: 'imgContainer4',
    width: 25.0,
    height: 25.0,
  ),
  'decor': (
    label: 'Trang trí',
    asset: 'imgContainer5',
    width: 22.5,
    height: 25.0,
  ),
  'fashion': (
    label: 'Thời trang',
    asset: 'imgContainer6',
    width: 25.0,
    height: 20.0,
  ),
  'combo': (label: 'Combo', asset: 'imgContainer7', width: 25.0, height: 23.75),
  'toys': (
    label: 'Thú bông',
    asset: 'imgContainer8',
    width: 25.0,
    height: 23.75,
  ),
};

const handmadeCategoryIcons = {
  'yarn': (label: 'Cuộn len', icon: Icons.blur_circular),
  'thread': (label: 'Sợi và chỉ', icon: Icons.all_inclusive),
  'needles': (label: 'Kim đan', icon: Icons.close),
  'crochet': (label: 'Móc len', icon: Icons.gesture),
  'scissors': (label: 'Kéo thủ công', icon: Icons.content_cut),
  'ruler': (label: 'Thước đo', icon: Icons.straighten),
  'buttons': (label: 'Cúc áo', icon: Icons.radio_button_checked),
  'sewing': (label: 'May vá', icon: Icons.design_services_outlined),
  'handmade': (label: 'Đồ thủ công', icon: Icons.handyman_outlined),
  'bags': (label: 'Túi handmade', icon: Icons.shopping_bag_outlined),
  'gifts': (label: 'Quà tặng', icon: Icons.card_giftcard),
  'flowers': (label: 'Hoa len', icon: Icons.local_florist_outlined),
  'hearts': (label: 'Móc khóa trái tim', icon: Icons.favorite_border),
  'keychains': (label: 'Móc khóa', icon: Icons.key_outlined),
  'clothes': (label: 'Áo len', icon: Icons.checkroom_outlined),
  'baby': (label: 'Đồ cho bé', icon: Icons.child_friendly_outlined),
  'blankets': (label: 'Chăn len', icon: Icons.bed_outlined),
  'accessories': (label: 'Phụ kiện', icon: Icons.diamond_outlined),
};

final categoryIconLabels = Map<String, String>.unmodifiable({
  for (final entry in categoryIcons.entries) entry.key: entry.value.label,
  for (final entry in handmadeCategoryIcons.entries)
    entry.key: entry.value.label,
});

class CategoryIcon extends StatelessWidget {
  const CategoryIcon({super.key, required this.value});
  final String value;

  @override
  Widget build(BuildContext context) {
    final handmade = handmadeCategoryIcons[value];
    if (handmade != null) {
      return Icon(handmade.icon, color: const Color(0xFFF59B3D), size: 25);
    }
    final original = categoryIcons[value] ?? categoryIcons['default']!;
    return P2Asset.node(
      '2026:664',
      original.asset,
      width: original.width,
      height: original.height,
    );
  }
}
