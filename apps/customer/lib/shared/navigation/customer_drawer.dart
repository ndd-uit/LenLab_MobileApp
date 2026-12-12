import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../app/customer_scope.dart';
import '../../app/navigation.dart';
import 'widgets/drawer_identity.dart';
import 'widgets/drawer_footer.dart';
import 'widgets/drawer_entry.dart';
import '../../features/community/data/support_notifications.dart';
import '../../features/profile/data/api_profile_source.dart';

class CustomerDrawer extends StatefulWidget {
  const CustomerDrawer({super.key});
  @override
  State<CustomerDrawer> createState() => _CustomerDrawerState();
}

class _CustomerDrawerState extends State<CustomerDrawer> {
  CustomerSessionStamp? loadedSession;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    if (store.signedIn &&
        store.repository is! MockLenlabRepository &&
        (loadedSession == null || !store.isCurrentSession(loadedSession!))) {
      loadedSession = store.captureSession();
      ApiProfileSource(store)
          .summary()
          .catchError(
            (Object _) =>
                throw const RepositoryException('Không thể tải hồ sơ.'),
          )
          .ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = CustomerScope.of(context);
    final live = store.repository is! MockLenlabRepository;
    final node = store.signedIn ? '2026:338' : '2026:413';
    void open(String route) {
      Navigator.pop(context);
      if (route == '/') {
        home(context);
      } else {
        go(context, route);
      }
    }

    final entries = [
      if (live)
        for (final (label, route, icon) in const [
          ('Trang chủ', '/', Icons.home_outlined),
          ('Sản phẩm', '/products', Icons.checkroom_outlined),
          ('Đơn hàng của tôi', '/orders', Icons.receipt_long_outlined),
          ('Ví voucher', '/vouchers', Icons.confirmation_number_outlined),
          ('Trợ lý LENLAB', '/chat', Icons.chat_bubble_outline),
          ('Trung tâm hỗ trợ', '/live-support', Icons.headset_mic_outlined),
          ('Câu hỏi thường gặp', '/faq', Icons.help_outline),
          ('Về chúng tôi', '/about', Icons.eco_outlined),
        ])
          DrawerEntry(
            label: label,
            icon: route == '/live-support'
                ? SupportUnreadBadge(
                    child: Icon(icon, size: 22, color: P2.brown),
                  )
                : Icon(icon, size: 22, color: P2.brown),
            onTap: () => open(route),
          )
      else
        for (final item in drawerEntries)
          DrawerEntry(
            label: item.label,
            icon: P2Asset.node(
              node,
              item.asset,
              width: item.width,
              height: item.height,
            ),
            onTap: () => open(item.route),
          ),
    ];

    return Drawer(
      width: (MediaQuery.sizeOf(context).width * .85).clamp(0, 390).toDouble(),
      backgroundColor: P2.cream,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -128,
            top: -128,
            child: IgnorePointer(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: Container(
                  width: 256,
                  height: 256,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFEE8C2B).withValues(alpha: .1),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                SizedBox(
                  height: 56,
                  child: Stack(
                    children: [
                      Center(
                        child: Text(
                          'Menu',
                          style: P2
                              .serif(18, weight: FontWeight.w700)
                              .copyWith(height: 1.25, letterSpacing: -.27),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 4,
                        child: IconButton(
                          tooltip: 'Đóng menu',
                          onPressed: () => Navigator.pop(context),
                          constraints: const BoxConstraints.tightFor(
                            width: 48,
                            height: 48,
                          ),
                          icon: P2Asset.node(
                            node,
                            store.signedIn ? 'imgContainer8' : 'imgContainer7',
                            width: 16.333,
                            height: 16.333,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: const ValueKey('drawer-scroll'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DrawerIdentity(store: store, open: open),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          child: Column(
                            children: [
                              for (final (index, entry) in entries.indexed) ...[
                                if (index > 0) const SizedBox(height: 8),
                                entry,
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                DrawerFooter(
                  signedIn: store.signedIn,
                  open: open,
                  logout: () {
                    store.logout();
                    Navigator.pop(context);
                    home(context);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
