import 'package:flutter/material.dart';

import '../data/admin_coupon_fields.dart';
import 'widgets/coupon_styles.dart';
import 'widgets/coupon_header_footer.dart';

class CouponExamplePage<T extends AdminCouponFields> extends StatefulWidget {
  const CouponExamplePage({
    super.key,
    required this.source,
    required this.sections,
    this.onMenu,
    this.onSave,
    this.live = false,
    this.management,
    this.busy = false,
    this.scrollController,
    this.canLeave,
  });
  final AdminCouponSource<T> source;
  final Widget Function(T) sections;
  final VoidCallback? onMenu;
  final VoidCallback? onSave;
  final bool live;
  final Widget? management;
  final bool busy;
  final ScrollController? scrollController;
  final Future<bool> Function()? canLeave;
  @override
  State<CouponExamplePage<T>> createState() => _CouponExamplePageState<T>();
}

class _CouponExamplePageState<T extends AdminCouponFields>
    extends State<CouponExamplePage<T>> {
  late AdminCouponSource<T> _source;
  late Future<T?> _request;
  bool _allowLeave = false, _checkingLeave = false;

  Future<void> _leave() async {
    if (_checkingLeave || widget.busy) return;
    _checkingLeave = true;
    try {
      if (widget.canLeave != null && !await widget.canLeave!()) return;
      if (!mounted) return;
      setState(() => _allowLeave = true);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) backToCouponParent(context);
    } finally {
      _checkingLeave = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CouponExamplePage<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _load();
  }

  void _load() {
    _source = widget.source;
    _request = _source.fetch();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowLeave || widget.canLeave == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: ColoredBox(
      color: couponCanvas,
      child: Column(
        children: [
          CouponHeader(onMenu: widget.onMenu),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                controller: widget.scrollController,
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 896),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Chi tiết mã',
                            style: TextStyle(
                              fontSize: 18,
                              height: 28 / 18,
                              fontWeight: FontWeight.bold,
                              color: couponInk,
                            ),
                          ),
                          const SizedBox(height: 24),
                          FutureBuilder<T?>(
                            future: _request,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState !=
                                  ConnectionState.done) {
                                return const SizedBox(
                                  height: 400,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      semanticsLabel:
                                          'Đang tải mẫu mã giảm giá',
                                    ),
                                  ),
                                );
                              }
                              if (snapshot.hasError) {
                                return couponCard(
                                  Column(
                                    children: [
                                      const Text(
                                        'Không thể tải mẫu mã giảm giá',
                                      ),
                                      const SizedBox(height: 16),
                                      OutlinedButton(
                                        onPressed: () => setState(() {
                                          _request = _source.fetch();
                                        }),
                                        child: const Text('Thử lại'),
                                      ),
                                    ],
                                  ),
                                );
                              }
                              final example = snapshot.data;
                              if (example == null) {
                                return couponCard(
                                  const Text('Chưa có dữ liệu mẫu mã giảm giá'),
                                );
                              }
                              return widget.sections(example);
                            },
                          ),
                          const SizedBox(height: 24),
                          Text(
                            widget.live
                                ? 'Lưu nháp trước, sau đó công bố để khách sử dụng. Ngày áp dụng tính theo giờ Việt Nam.'
                                : widget.onSave == null
                                ? 'Dữ liệu minh họa P2 • Chỉ đọc • Chưa tạo mã. Các ô ví dụ/chưa điền chưa phải dữ liệu mã đã lưu.'
                                : 'Lưu nháp để giữ voucher trong phiên Admin mock; chưa dùng để đặt hàng trên ứng dụng khách.',
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.5,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 16),
                          CouponFooter(
                            onSave: widget.onSave,
                            onCancel: _leave,
                            live: widget.live,
                            busy: widget.busy,
                          ),
                          if (widget.management != null) ...[
                            const SizedBox(height: 24),
                            widget.management!,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
