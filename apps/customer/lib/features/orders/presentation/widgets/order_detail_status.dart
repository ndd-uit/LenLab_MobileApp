import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../order_detail_styles.dart';

class OrderDetailStatus extends StatelessWidget {
  const OrderDetailStatus({super.key, required this.order});
  final Order order;
  Color get statusColor => OrderStatusPalette.of(order.state).$2;

  List<Widget> get timeline {
    if (order.state == OrderState.cancelled) {
      return [
        _Step(
          key: const ValueKey('order-step-0'),
          title: 'Đơn hàng đã đặt',
          detail: orderPlacedLabel(order.createdAt),
          kind: 0,
          state: _Stage.complete,
        ),
        _Step(
          key: const ValueKey('order-step-cancelled'),
          title: 'Đã hủy đơn hàng',
          detail: 'Đơn hàng đã dừng xử lý',
          kind: 3,
          state: _Stage.cancelled,
          last: true,
        ),
      ];
    }
    final completed = switch (order.state) {
      OrderState.pending || OrderState.processing => 0,
      OrderState.shipping => 1,
      OrderState.delivered => 3,
      OrderState.cancelled => -1,
    };
    final active = order.state == OrderState.delivered ? -1 : completed + 1;
    final details = [
      orderPlacedLabel(order.createdAt),
      switch (order.state) {
        OrderState.pending => 'Chờ shop xác nhận',
        OrderState.processing => 'Shop đang chuẩn bị đơn hàng',
        _ => 'Shop đã xác nhận đơn hàng',
      },
      switch (order.state) {
        OrderState.delivered => 'Đã vận chuyển đến người nhận',
        OrderState.shipping =>
          order.deliveryEstimate == null
              ? 'Đơn hàng đang được vận chuyển'
              : 'Dự kiến: ${order.deliveryEstimate}',
        _ =>
          order.deliveryEstimate == null
              ? 'Chưa có lịch giao hàng'
              : 'Dự kiến: ${order.deliveryEstimate}',
      },
      order.state == OrderState.delivered
          ? 'Đã giao thành công'
          : 'Chờ giao hàng hoàn tất',
    ];
    return [
      for (var index = 0; index < 4; index++)
        _Step(
          key: ValueKey('order-step-$index'),
          title: const [
            'Đơn hàng đã đặt',
            'Xác nhận & chuẩn bị',
            'Giao hàng',
            'Hoàn tất',
          ][index],
          detail: details[index],
          kind: index,
          last: index == 3,
          state: index <= completed
              ? _Stage.complete
              : index == active
              ? _Stage.active
              : _Stage.upcoming,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: orderDetailPanel(blur: 4),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                P2.checkoutButton.withValues(alpha: 0),
                P2.checkoutButton.withValues(alpha: .05),
              ],
            ),
            border: Border(
              bottom: BorderSide(color: Colors.white.withValues(alpha: .05)),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 12,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MÃ ĐƠN HÀNG',
                      style: orderDetailType(
                        12,
                        weight: FontWeight.w500,
                        color: P2.green,
                        height: 16 / 12,
                      ).copyWith(letterSpacing: .6),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '#${order.displayCode}',
                      style: orderDetailType(
                        18,
                        weight: FontWeight.w700,
                        color: orderDetailRed,
                        height: 28 / 18,
                      ),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: OrderStatusPalette.of(order.state).$1,
                      border: Border.all(
                        color: statusColor.withValues(alpha: .2),
                      ),
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: P2.checkoutButton.withValues(alpha: .15),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            orderLabel(order.state),
                            style: orderDetailType(
                              12,
                              weight: FontWeight.w700,
                              color: statusColor,
                              height: 16 / 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(children: timeline),
        ),
      ],
    ),
  );
}

enum _Stage { complete, active, upcoming, cancelled }

class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.title,
    required this.detail,
    required this.kind,
    required this.state,
    this.last = false,
  });
  final String title, detail;
  final int kind;
  final _Stage state;
  final bool last;
  String get stateLabel => switch (state) {
    _Stage.complete => 'Đã hoàn thành',
    _Stage.active => 'Đang thực hiện',
    _Stage.upcoming => 'Chưa thực hiện',
    _Stage.cancelled => 'Đã hủy',
  };

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    excludeSemantics: true,
    label: '$title: $stateLabel. $detail',
    child: LayoutBuilder(
      builder: (context, constraints) {
        final complete = state == _Stage.complete;
        final active = state == _Stage.active;
        final cancelled = state == _Stage.cancelled;
        final color = cancelled
            ? orderDetailRed
            : complete
            ? orderDetailSuccess
            : active
            ? P2.ink
            : orderDetailText.withValues(alpha: .65);
        final titleStyle = orderDetailType(
          14,
          weight: active || cancelled ? FontWeight.w700 : FontWeight.w600,
          color: color,
          height: 1.3,
        );
        final detailStyle = orderDetailType(
          12,
          color: state == _Stage.upcoming
              ? orderDetailText.withValues(alpha: .65)
              : orderDetailText,
          height: 16 / 12,
        );
        double textHeight(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout(maxWidth: math.max(1, constraints.maxWidth - 44));
          final height = painter.height;
          painter.dispose();
          return height;
        }

        final rowHeight = math.max(
          last ? 44.0 : 64.0,
          textHeight(title, titleStyle) +
              6 +
              textHeight(detail, detailStyle) +
              (last ? 0 : 20),
        );
        final assetKind = complete || kind == 0 || kind == 3 ? 0 : kind;
        final iconColor = cancelled ? Colors.white : color;
        return SizedBox(
          height: rowHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 32,
                child: Column(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: cancelled
                            ? orderDetailRed
                            : complete
                            ? orderDetailSuccessSurface
                            : active
                            ? P2.checkoutButton
                            : P2.cream.withValues(alpha: .65),
                        shape: BoxShape.circle,
                        border: complete || state == _Stage.upcoming
                            ? Border.all(color: color.withValues(alpha: .3))
                            : null,
                      ),
                      child: cancelled
                          ? const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: Colors.white,
                            )
                          : complete
                          ? const Icon(
                              Icons.check_rounded,
                              size: 22,
                              color: orderDetailSuccess,
                            )
                          : state == _Stage.upcoming && kind == 3
                          ? Icon(
                              Icons.radio_button_unchecked,
                              size: 16,
                              color: color,
                            )
                          : ColorFiltered(
                              colorFilter: ColorFilter.mode(
                                iconColor,
                                BlendMode.srcIn,
                              ),
                              child: P2Asset.node(
                                orderDetailNode,
                                'imgContainer${assetKind == 0 ? '' : assetKind}',
                                width: assetKind == 0
                                    ? 10.867
                                    : assetKind == 1
                                    ? 16.667
                                    : 14.667,
                                height: assetKind == 0
                                    ? 8.017
                                    : assetKind == 1
                                    ? 16.667
                                    : 10.667,
                              ),
                            ),
                    ),
                    if (!last)
                      Container(
                        width: 2,
                        height: math.max(0, rowHeight - 32),
                        color: complete
                            ? orderDetailSuccess.withValues(alpha: .5)
                            : P2.brown.withValues(alpha: .2),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: titleStyle),
                    const SizedBox(height: 6),
                    Text(detail, style: detailStyle),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
