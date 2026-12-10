import '../../../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';

import '../../../shared/layout/admin_styles.dart';
import '../data/dashboard_source.dart';
import '../data/api_dashboard_source.dart';
import 'widgets/dashboard_metrics.dart';
import 'widgets/dashboard_products.dart';
import 'widgets/dashboard_recent_orders.dart';
import 'widgets/dashboard_revenue.dart';

class DashboardContent extends StatefulWidget {
  const DashboardContent({super.key, this.source});
  final DashboardSource? source;

  @override
  State<DashboardContent> createState() => _DashboardContentState();
}

class _DashboardContentState extends State<DashboardContent> {
  late DashboardSource _source;
  late Future<DashboardSnapshot?> _request;
  Future<List<DashboardProductPreview>>? _productRequest;
  int _refreshVersion = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(covariant DashboardContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _reset();
  }

  void _reset() {
    _source = widget.source ?? MockDashboardSource();
    _loadSections();
  }

  void _loadSections() {
    _request = _source.load();
    final source = _source;
    _productRequest = source is ApiDashboardSource
        ? source.loadProducts()
        : null;
  }

  void _refresh() {
    setState(() {
      _loadSections();
      _refreshVersion++;
    });
  }

  Widget _buildLiveProducts(ApiDashboardSource source) =>
      FutureBuilder<List<DashboardProductPreview>>(
        future: _productRequest,
        builder: (context, result) {
          if (result.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator(
              semanticsLabel: 'Đang tải sản phẩm',
            );
          }
          if (result.hasError) {
            return DashboardCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Không tải được sản phẩm đang bán.'),
                  TextButton(
                    onPressed: () => setState(() {
                      _productRequest = source.loadProducts();
                    }),
                    child: const Text('Thử lại sản phẩm'),
                  ),
                ],
              ),
            );
          }
          return DashboardProducts(items: result.requireData);
        },
      );

  Widget _buildStats(AsyncSnapshot<DashboardSnapshot?> result) {
    if (result.connectionState != ConnectionState.done) {
      return const DashboardCard(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Đang tải thống kê',
            ),
          ),
        ),
      );
    }
    if (result.hasError || result.data == null) {
      return DashboardCard(
        child: Column(
          children: [
            Text(
              result.hasError
                  ? 'Không thể tải thống kê'
                  : 'Chưa có dữ liệu thống kê',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: adminHeading,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              result.hasError
                  ? 'Vui lòng thử lại.'
                  : 'Chưa có số liệu cho kỳ đang xem.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _refresh,
              child: Text(result.hasError ? 'Thử lại' : 'Tải lại'),
            ),
          ],
        ),
      );
    }
    return DashboardMetrics(
      snapshot: result.requireData!,
      live: _source is ApiDashboardSource,
      onLowStockTap: switch (_source) {
        final ApiDashboardSource source => () => _showLowStock(source),
        _ => null,
      },
    );
  }

  Future<void> _showLowStock(ApiDashboardSource source) {
    Future<List<LowStockVariant>>? request;
    return showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          titlePadding: adminDialogTitlePadding,
          contentPadding: adminDialogContentPadding,
          actionsPadding: adminDialogActionsPadding,
          title: const Text('Biến thể tồn dưới 5'),
          content: SizedBox(
            width: 560,
            height: (MediaQuery.sizeOf(context).height * .5)
                .clamp(120.0, 420.0)
                .toDouble(),
            child: FutureBuilder<List<LowStockVariant>>(
              future: request ??= source.loadLowStock(),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Đang tải tồn kho',
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Không tải được danh sách tồn kho thấp.'),
                      TextButton(
                        onPressed: () => setDialogState(() {
                          request = source.loadLowStock();
                        }),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  );
                }
                final rows = snapshot.requireData;
                if (rows.isEmpty) {
                  return const Center(
                    child: Text('Không có biến thể nào tồn dưới 5.'),
                  );
                }
                return ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(row.product),
                      subtitle: Text(
                        [
                          row.variant,
                          if (row.sku case final sku?) 'SKU $sku',
                        ].join(' · '),
                      ),
                      trailing: Text(
                        row.stock == 0 ? 'Hết hàng' : 'Còn ${row.stock}',
                      ),
                    );
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          const Text(
            'Tổng quan',
            style: TextStyle(
              fontSize: 24,
              height: 32 / 24,
              fontWeight: FontWeight.bold,
              color: adminHeading,
            ),
          ),
          FilledButton.icon(
            onPressed: _source is ApiDashboardSource
                ? () => Navigator.of(context).pushNamed('/orders')
                : null,
            style: FilledButton.styleFrom(
              backgroundColor: adminAccent,
              foregroundColor: const Color(0xFF332620),
              disabledBackgroundColor: adminDisabledBackground,
              disabledForegroundColor: adminDisabledForeground,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: _source is ApiDashboardSource
                ? const Icon(Icons.receipt_long_outlined, size: 18)
                : adminAsset('imgContainer11', 14, 14),
            label: Text(
              _source is ApiDashboardSource
                  ? 'Xem đơn hàng'
                  : 'Tạo đơn hàng mới',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        _source is ApiDashboardSource
            ? 'Số liệu tổng hợp từ backend. Doanh thu tính theo đơn đã xác nhận thanh toán hoặc COD đã giao.'
            : 'Thống kê minh họa; chưa hỗ trợ tạo đơn trực tiếp từ Admin.',
        style: const TextStyle(
          fontSize: 14,
          height: 1.5,
          color: adminDisabledForeground,
        ),
      ),
      const SizedBox(height: 24),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          const Text(
            'Thống kê kinh doanh',
            style: TextStyle(
              fontSize: 18,
              height: 28 / 18,
              fontWeight: FontWeight.bold,
              color: adminHeading,
            ),
          ),
          OutlinedButton(
            onPressed: _source is ApiDashboardSource ? _refresh : null,
            style: OutlinedButton.styleFrom(
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              backgroundColor: Colors.white,
              foregroundColor: adminActive,
              disabledForegroundColor: adminDisabledForeground,
              side: const BorderSide(color: Color(0xFFE5E7EB)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _source is ApiDashboardSource ? 'Tải lại' : 'Kỳ minh họa P2',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                if (_source is ApiDashboardSource)
                  const Icon(Icons.refresh, size: 16)
                else
                  adminAsset('imgContainer12', 7, 4),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      FutureBuilder<DashboardSnapshot?>(
        future: _request,
        builder: (context, result) {
          final snapshot = result.connectionState == ConnectionState.done
              ? result.data
              : null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStats(result),
              if (_source case final ApiDashboardSource source) ...[
                const SizedBox(height: 24),
                DashboardRevenue(
                  key: ObjectKey(source),
                  source: source,
                  refreshVersion: _refreshVersion,
                ),
                const SizedBox(height: 24),
                DashboardRecentOrders(
                  key: ValueKey(('recentOrders', source)),
                  api: source.api,
                  refreshVersion: _refreshVersion,
                ),
                const SizedBox(height: 24),
                _buildLiveProducts(source),
              ] else if (snapshot != null) ...[
                const SizedBox(height: 24),
                DashboardProducts(items: snapshot.products),
              ],
            ],
          );
        },
      ),
      const SizedBox(height: 16),
      if (_source is! ApiDashboardSource)
        const Text(
          'Dữ liệu minh họa • Chưa kết nối backend',
          style: TextStyle(fontSize: 12, color: adminText),
        ),
    ],
  );
}
