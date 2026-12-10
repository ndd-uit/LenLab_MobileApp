import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/app/navigation.dart';
import 'package:lenlab_customer/shared/widgets/header_widgets.dart';

import '../catalog_styles.dart';

class CatalogHeader extends StatelessWidget implements PreferredSizeWidget {
  const CatalogHeader({super.key, required this.onSearch});
  final VoidCallback onSearch;
  @override
  Size get preferredSize => const Size.fromHeight(67);
  @override
  Widget build(BuildContext context) => Material(
    color: Color.alphaBlend(P2.rose.withValues(alpha: .9), P2.cream),
    child: SafeArea(
      bottom: false,
      child: SizedBox(
        height: 67,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Builder(
                builder: (c) => IconButton(
                  tooltip: 'Mở menu',
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 44,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => Scaffold.of(c).openDrawer(),
                  icon: P2Asset.node(
                    catalogNode,
                    'imgContainer',
                    width: 18,
                    height: 12,
                  ),
                ),
              ),
              Expanded(
                child: HeaderHomeLink(
                  child: Text(
                    'LENLAB',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: P2
                        .serif(20, color: P2.ink, weight: FontWeight.w800)
                        .copyWith(letterSpacing: 0),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tìm kiếm sản phẩm',
                onPressed: onSearch,
                icon: P2Asset.node(
                  catalogNode,
                  'imgContainer1',
                  width: 18,
                  height: 18,
                ),
              ),
              IconButton(
                tooltip: 'Giỏ hàng',
                onPressed: () => go(context, '/cart'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
                icon: HeaderCartIcon(
                  showBadge: CustomerScope.of(context).cartCount > 0,
                ),
              ),
              IconButton(
                tooltip: 'Tài khoản',
                onPressed: () => go(
                  context,
                  CustomerScope.of(context).signedIn ? '/profile' : '/login',
                ),
                icon: P2Asset.node(
                  catalogNode,
                  'imgContainer3',
                  width: 20,
                  height: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
