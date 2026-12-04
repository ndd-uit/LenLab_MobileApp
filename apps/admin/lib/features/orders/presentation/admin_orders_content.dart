import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/admin_list_pagination.dart';
import '../data/admin_orders_source.dart';
import '../data/api_admin_orders_source.dart';
import '../data/selected_orders_csv.dart';
import 'widgets/order_styles.dart';
import 'widgets/orders_filters.dart';
import 'widgets/orders_table.dart';

class AdminOrdersContent extends StatefulWidget {
  const AdminOrdersContent({super.key, this.source});
  final AdminOrdersSource? source;
  @override
  State<AdminOrdersContent> createState() => _AdminOrdersContentState();
}

class _AdminOrdersContentState extends State<AdminOrdersContent> {
  final _search = TextEditingController();
  late AdminOrdersSource _source;
  AdminOrderStatus? _status;
  AdminOrderPayment? _payment;
  AdminOrdersResult? _result;
  final _selectedOrders = <String>{};
  bool _updatingSelection = false;
  bool _loading = true, _error = false;
  int _generation = 0, _requestedPage = 1;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _source = widget.source ?? MockAdminOrdersSource();
    if (_source is Listenable) {
      (_source as Listenable).addListener(_changed);
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant AdminOrdersContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      if (_source is Listenable) {
        (_source as Listenable).removeListener(_changed);
      }
      _source = widget.source ?? MockAdminOrdersSource();
      if (_source is Listenable) {
        (_source as Listenable).addListener(_changed);
      }
      _load();
    }
  }

  @override
  void dispose() {
    if (_source is Listenable) {
      (_source as Listenable).removeListener(_changed);
    }
    _generation++;
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) _load(page: _requestedPage);
  }

  void _load({int page = 1, bool debounce = false}) {
    _requestedPage = page;
    _debounce?.cancel();
    final generation = ++_generation;
    final source = _source;
    final query = AdminOrdersQuery(
      search: _search.text,
      status: _status,
      payment: _payment,
      page: page,
    );
    setState(() {
      _loading = true;
      _error = false;
      _result = null;
      _selectedOrders.clear();
    });
    Future<void> fetch() async {
      try {
        final result = await source.fetch(query);
        if (!mounted || generation != _generation) return;
        setState(() {
          _result = result;
          _loading = false;
        });
      } catch (_) {
        if (!mounted || generation != _generation) return;
        setState(() {
          _error = true;
          _loading = false;
        });
      }
    }

    if (debounce) {
      _debounce = Timer(const Duration(milliseconds: 250), fetch);
    } else {
      unawaited(fetch());
    }
  }

  void _clear() {
    _search.clear();
    _status = null;
    _payment = null;
    _load();
  }

  Future<void> _exportSelected() async {
    final orders = _result?.items
        .where((order) => _selectedOrders.contains(order.id))
        .toList();
    if (orders == null || orders.isEmpty) return;
    const filename = 'lenlab-don-hang.csv';
    final file = XFile.fromData(
      selectedOrdersCsv(orders),
      name: filename,
      mimeType: 'text/csv;charset=utf-8',
    );
    try {
      if (kIsWeb) {
        await file.saveTo(filename);
      } else {
        final target = await getSaveLocation(suggestedName: filename);
        if (target != null) await file.saveTo(target.path);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể lưu file CSV. Vui lòng thử lại.'),
        ),
      );
    }
  }

  Future<void> _advanceSelection(
    ApiAdminOrdersSource source,
    List<AdminOrderSummary> orders,
    AdminOrderStatus next,
  ) async {
    if (_updatingSelection) return;
    final token = source.api.token;
    bool isCurrent() =>
        mounted && identical(_source, source) && token == source.api.token;
    setState(() => _updatingSelection = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Chuyển ${orders.length} đơn sang ${next.label}?'),
          content: const Text(
            'Hệ thống sẽ kiểm tra và cập nhật từng đơn. '
            'Đơn đã thay đổi hoặc chưa đủ điều kiện sẽ được bỏ qua.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      );
      if (confirmed != true || !isCurrent()) return;
      final result = await source.transitionSelection(orders, next);
      if (!isCurrent()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.unconfirmed.isEmpty
                ? 'Đã cập nhật ${result.updated} đơn.'
                : 'Đã cập nhật ${result.updated}/${orders.length} đơn. '
                      'Chưa xác nhận: ${result.unconfirmed.join(', ')}.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _updatingSelection = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    final selected =
        _result?.items
            .where((order) => _selectedOrders.contains(order.id))
            .toList() ??
        [];
    final next = selected.firstOrNull?.nextStatus;
    final canAdvance =
        next != null && selected.every((order) => order.nextStatus == next);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OrdersFilters(
          search: _search,
          status: _status,
          payment: _payment,
          onSearch: (_) => _load(debounce: true),
          onStatus: (value) {
            _status = value;
            _load();
          },
          onPayment: (value) {
            _payment = value;
            _load();
          },
          onClear: _clear,
        ),
        const SizedBox(height: 24),
        Container(
          decoration: adminListSurface(),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const SizedBox(
                  height: 480,
                  child: Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Đang tải đơn hàng',
                    ),
                  ),
                )
              : _error
              ? _message(
                  'Không thể tải danh sách đơn hàng',
                  'Vui lòng thử lại. Bộ lọc của bạn được giữ nguyên.',
                  'Thử lại',
                  () => _load(page: _requestedPage),
                )
              : _result!.total == 0
              ? _message(
                  'Không có đơn hàng',
                  _search.text.trim().isNotEmpty ||
                          _status != null ||
                          _payment != null
                      ? 'Không có đơn hàng khớp tìm kiếm và bộ lọc.'
                      : 'Danh sách đơn hàng hiện đang trống.',
                  'Xóa bộ lọc',
                  _clear,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_selectedOrders.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                'Đã chọn ${_selectedOrders.length} đơn',
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: _updatingSelection
                                  ? null
                                  : _exportSelected,
                              icon: const Icon(Icons.download_outlined),
                              label: const Text('Xuất CSV'),
                            ),
                            if (source is ApiAdminOrdersSource && canAdvance)
                              FilledButton(
                                onPressed: _updatingSelection
                                    ? null
                                    : () => _advanceSelection(
                                        source,
                                        selected,
                                        next,
                                      ),
                                child: Text(
                                  _updatingSelection
                                      ? 'Đang cập nhật…'
                                      : 'Chuyển sang ${next.label}',
                                ),
                              )
                            else
                              const Text(
                                'Chọn các đơn có cùng bước tiếp theo để cập nhật.',
                              ),
                            TextButton(
                              onPressed: _updatingSelection
                                  ? null
                                  : () => setState(_selectedOrders.clear),
                              child: const Text('Bỏ chọn'),
                            ),
                          ],
                        ),
                      ),
                    OrdersTable(
                      orders: _result!.items,
                      fromApi: _source is ApiAdminOrdersSource,
                      selected: _selectedOrders,
                      selectionBusy: _updatingSelection,
                      onOrderSelected: (id, selected) => setState(() {
                        if (selected) {
                          _selectedOrders.add(id);
                        } else {
                          _selectedOrders.remove(id);
                        }
                      }),
                      onPageSelected: (selected) => setState(() {
                        _selectedOrders.clear();
                        if (selected) {
                          _selectedOrders.addAll(
                            _result!.items.map((o) => o.id),
                          );
                        }
                      }),
                    ),
                    AdminListPagination(
                      summary:
                          'Hiển thị ${_result!.start}-${_result!.end} trong số ${_result!.total} đơn hàng',
                      page: _result!.page,
                      pages: _result!.pages,
                      onPage: (page) => _load(page: page),
                      accent: orderAccent,
                      previousIcon: orderAsset('imgContainer14', 3.849, 6.508),
                      nextIcon: orderAsset('imgContainer15', 3.849, 6.508),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        Text(
          _source is ApiAdminOrdersSource
              ? 'Dữ liệu đơn hàng từ backend'
              : _source is AdminOrderCommands
              ? 'Dữ liệu mock trong RAM • Mở Chi tiết để cập nhật trạng thái. Chưa hỗ trợ chọn hàng loạt.'
              : 'Dữ liệu mock • Chỉ đọc • Chưa kết nối backend',
          style: const TextStyle(fontSize: 12, color: adminListMuted),
        ),
      ],
    );
  }

  Widget _message(
    String title,
    String description,
    String button,
    VoidCallback action,
  ) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 480),
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: adminListInk,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: adminListMuted),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: action, child: Text(button)),
        ],
      ),
    ),
  );
}
