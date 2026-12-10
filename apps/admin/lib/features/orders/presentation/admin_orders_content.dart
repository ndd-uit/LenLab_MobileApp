import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/admin_list_pagination.dart';
import '../../../shared/widgets/admin_selection_bar.dart';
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

class _AdminOrdersContentState extends State<AdminOrdersContent>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  late AdminOrdersSource _source;
  AdminOrderStatus? _status;
  AdminOrderPayment? _payment;
  AdminOrdersResult? _result;
  final _selectedOrders = <String, AdminOrderSummary>{};
  bool _updatingSelection = false;
  bool _loading = true, _error = false;
  int _generation = 0, _requestedPage = 1;
  Timer? _debounce;
  Timer? _refreshTimer;
  Object? _backgroundRequest;
  bool _foreground = true, _routeWasCurrent = true, _refreshError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _source = widget.source ?? MockAdminOrdersSource();
    if (_source is Listenable) {
      (_source as Listenable).addListener(_changed);
    }
    _load();
    _startPolling();
  }

  void _startPolling() {
    _refreshTimer?.cancel();
    _backgroundRequest = null;
    if (_source is ApiAdminOrdersSource) {
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 6),
        (_) => unawaited(_refresh()),
      );
    }
  }

  bool get _mayRefresh =>
      mounted &&
      _foreground &&
      _source is ApiAdminOrdersSource &&
      !_loading &&
      !_updatingSelection &&
      _debounce?.isActive != true &&
      ModalRoute.of(context)?.isCurrent != false;

  Future<void> _refresh() async {
    if (!_mayRefresh || _backgroundRequest != null) return;
    final source = _source as ApiAdminOrdersSource;
    final token = source.api.token;
    if (token == null) return;
    final generation = _generation;
    final request = Object();
    _backgroundRequest = request;
    final query = AdminOrdersQuery(
      search: _search.text,
      status: _status,
      payment: _payment,
      page: _requestedPage,
    );
    bool current() =>
        _mayRefresh &&
        generation == _generation &&
        identical(source, _source) &&
        token == source.api.token;
    try {
      final result = await source.fetch(query);
      if (!current()) return;
      setState(() {
        _result = result;
        _requestedPage = result.page;
        _error = false;
        _refreshError = false;
        for (final order in result.items) {
          if (_selectedOrders.containsKey(order.id)) {
            _selectedOrders[order.id] = order;
          }
        }
      });
    } catch (_) {
      if (current() && _result != null) {
        setState(() => _refreshError = true);
      }
    } finally {
      if (identical(_backgroundRequest, request)) _backgroundRequest = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent != false;
    if (current && !_routeWasCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_refresh());
      });
    }
    _routeWasCurrent = current;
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
      _startPolling();
    }
  }

  @override
  void dispose() {
    if (_source is Listenable) {
      (_source as Listenable).removeListener(_changed);
    }
    _generation++;
    _debounce?.cancel();
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) _load(page: _requestedPage);
  }

  void _changePage(int page) {
    if (_loading || _updatingSelection) return;
    _load(page: page, preserveSelection: true, keepRows: true);
  }

  void _load({
    int page = 1,
    bool debounce = false,
    bool preserveSelection = false,
    bool keepRows = false,
  }) {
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
      _refreshError = false;
      if (!keepRows) _result = null;
      if (!preserveSelection) _selectedOrders.clear();
    });
    Future<void> fetch() async {
      try {
        final result = await source.fetch(query);
        if (!mounted || generation != _generation) return;
        setState(() {
          _result = result;
          _loading = false;
          for (final order in result.items) {
            if (_selectedOrders.containsKey(order.id))
              _selectedOrders[order.id] = order;
          }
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
    final orders = _selectedOrders.values.toList(growable: false);
    if (_loading || _updatingSelection || orders.isEmpty) return;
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
          titlePadding: adminDialogTitlePadding,
          contentPadding: adminDialogContentPadding,
          actionsPadding: adminDialogActionsPadding,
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
    final selected = _selectedOrders.values.toList(growable: false);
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
        if (_refreshError)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  const Icon(
                    Icons.sync_problem_outlined,
                    size: 18,
                    color: adminListMuted,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Chưa thể tự cập nhật. Đang giữ danh sách đã tải.',
                      style: TextStyle(fontSize: 13, color: adminListMuted),
                    ),
                  ),
                  TextButton(
                    onPressed: () => unawaited(_refresh()),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          ),
        Container(
          decoration: adminListSurface(),
          clipBehavior: Clip.antiAlias,
          child: _loading && _result == null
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
                  () => _load(page: _requestedPage, preserveSelection: true),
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
                    if (_loading)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Đang tải trang đơn hàng',
                      ),
                    if (_selectedOrders.isNotEmpty)
                      AdminSelectionBar(
                        summary: 'Đã chọn ${_selectedOrders.length} đơn',
                        onClear: _updatingSelection || _loading
                            ? null
                            : () => setState(_selectedOrders.clear),
                        hint: !canAdvance
                            ? 'Nhóm đơn đã chọn chưa thể cập nhật trạng thái hàng loạt. Bạn vẫn có thể xuất CSV.'
                            : _selectedOrders.keys.any(
                                (id) => !_result!.items.any((o) => o.id == id),
                              )
                            ? 'Lựa chọn bao gồm đơn hàng ở các trang khác.'
                            : null,
                        actions: [
                          OutlinedButton.icon(
                            onPressed: _updatingSelection || _loading
                                ? null
                                : _exportSelected,
                            icon: const Icon(Icons.download_outlined),
                            label: const Text('Xuất CSV'),
                          ),
                          if (source is ApiAdminOrdersSource && canAdvance)
                            FilledButton(
                              onPressed: _updatingSelection || _loading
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
                            ),
                        ],
                      ),
                    OrdersTable(
                      orders: _result!.items,
                      fromApi: _source is ApiAdminOrdersSource,
                      selected: _selectedOrders.keys.toSet(),
                      selectionBusy: _updatingSelection || _loading,
                      onOrderSelected: (id, selected) => setState(() {
                        if (selected) {
                          _selectedOrders[id] = _result!.items.firstWhere(
                            (o) => o.id == id,
                          );
                        } else {
                          _selectedOrders.remove(id);
                        }
                      }),
                      onPageSelected: (selected) => setState(() {
                        for (final order in _result!.items) {
                          if (selected) {
                            _selectedOrders[order.id] = order;
                          } else {
                            _selectedOrders.remove(order.id);
                          }
                        }
                      }),
                    ),
                    AdminListPagination(
                      summary:
                          'Hiển thị ${_result!.start}-${_result!.end} trong số ${_result!.total} đơn hàng',
                      page: _result!.page,
                      pages: _result!.pages,
                      onPage: _changePage,
                      enabled: !_loading && !_updatingSelection,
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
