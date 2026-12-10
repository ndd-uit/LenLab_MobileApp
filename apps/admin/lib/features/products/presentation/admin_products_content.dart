import 'dart:async';

import 'package:flutter/material.dart';

import '../data/admin_products_source.dart';
import '../data/api_admin_products_source.dart';
import 'widgets/product_styles.dart';
import 'widgets/products_filters.dart';
import 'widgets/products_pagination.dart';
import 'widgets/products_table.dart';
import 'product_editor.dart';

import '../../../app/admin_scope.dart';
import '../../../widgets/admin_delete_confirmation.dart';
import '../../../shared/widgets/admin_selection_bar.dart';

class AdminProductsContent extends StatefulWidget {
  const AdminProductsContent({super.key, this.source});
  final AdminProductsSource? source;
  @override
  State<AdminProductsContent> createState() => _AdminProductsContentState();
}

class _AdminProductsContentState extends State<AdminProductsContent> {
  final _search = TextEditingController();
  late AdminProductsSource _source;
  ProductCategory? _category;
  ProductVisibility _visibility = ProductVisibility.all;
  AdminProductsResult? _result;
  bool _loading = true, _error = false;
  int _generation = 0;
  int _requestedPage = 1;
  Timer? _debounce;
  final _selected = <String, AdminProduct>{};

  @override
  void initState() {
    super.initState();
    _source = widget.source ?? MockAdminProductsSource();
    if (_source is Listenable) {
      (_source as Listenable).addListener(_changed);
    }
    _load();
  }

  @override
  void didUpdateWidget(covariant AdminProductsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      if (_source is Listenable) {
        (_source as Listenable).removeListener(_changed);
      }
      _source = widget.source ?? MockAdminProductsSource();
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

  AdminProductsQuery _query(int page) => AdminProductsQuery(
    search: _search.text,
    category: _category,
    visibility: _visibility,
    page: page,
  );

  void _changePage(int page) {
    final source = _source;
    final cached = source is ApiAdminProductsSource
        ? source.pageFromSnapshot(_query(page))
        : null;
    if (cached == null) {
      _load(page: page, preserveSelection: true);
      return;
    }
    _debounce?.cancel();
    _generation++;
    setState(() {
      _requestedPage = cached.page;
      _result = cached;
      _loading = false;
      _error = false;
    });
  }

  void _load({
    int page = 1,
    bool debounce = false,
    bool preserveSelection = false,
  }) {
    _requestedPage = page;
    _debounce?.cancel();
    final generation = ++_generation;
    final query = _query(page);
    setState(() {
      _loading = true;
      _error = false;
      _result = null;
      if (!preserveSelection) _selected.clear();
    });
    Future<void> fetch() async {
      try {
        final result = await _source.fetch(query);
        if (!mounted || generation != _generation) return;
        setState(() {
          _result = result;
          _loading = false;
          for (final product in result.items) {
            if (_selected.containsKey(product.id)) {
              if (product.canChangeVisibility) {
                _selected[product.id!] = product;
              } else {
                _selected.remove(product.id);
              }
            }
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
    _category = null;
    _visibility = ProductVisibility.all;
    _load();
  }

  void _selectProduct(AdminProduct product, bool selected) {
    final id = product.id;
    if (id == null) return;
    setState(() {
      if (selected) {
        _selected[id] = product;
      } else {
        _selected.remove(id);
      }
    });
  }

  void _selectPage(bool selected) {
    setState(() {
      for (final product in _result!.items) {
        final id = product.id;
        if (id == null || !product.canChangeVisibility) continue;
        if (selected) {
          _selected[id] = product;
        } else {
          _selected.remove(id);
        }
      }
    });
  }

  Set<String> _visibilityTargets(bool visible) => _selected.values
      .where(
        (product) => product.canChangeVisibility && product.visible != visible,
      )
      .map((product) => product.id)
      .whereType<String>()
      .toSet();

  Future<void> _changeVisibility(bool visible) async {
    final session = AdminScope.maybeOf(context);
    final source = _source;
    final selection = _visibilityTargets(visible);
    if (session == null ||
        !session.signedIn ||
        source is! ApiAdminProductsSource ||
        selection.isEmpty ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final revision = source.revision;
    final generation = _generation;
    final sessionGeneration = session.generation;
    bool isCurrentSession() =>
        mounted &&
        _source == source &&
        session.signedIn &&
        session.generation == sessionGeneration;

    await confirmAdminDelete(
      context,
      title: '${visible ? 'Hiển thị' : 'Ẩn'} ${selection.length} sản phẩm?',
      description: visible
          ? 'Các sản phẩm này sẽ xuất hiện trở lại trong danh mục khách hàng.'
          : 'Các sản phẩm này sẽ rời khỏi danh mục khách hàng.',
      confirmLabel: visible ? 'Hiển thị sản phẩm' : 'Ẩn sản phẩm',
      busyLabel: visible ? 'Đang hiển thị…' : 'Đang ẩn…',
      failureLabel:
          'Không đổi được trạng thái sản phẩm. Hãy tải lại danh sách.',
      isCurrentSession: isCurrentSession,
      delete: () {
        if (generation != _generation) {
          throw Exception('Danh sách đã thay đổi. Hãy đóng và chọn lại.');
        }
        return source.setProductsVisibility(
          selection,
          visible: visible,
          expectedRevision: revision,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSetVisibility =
        _source is ApiAdminProductsSource &&
        AdminScope.maybeOf(context)?.signedIn == true;
    final hideCount = _visibilityTargets(false).length;
    final showCount = _visibilityTargets(true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProductsFilters(
          categories: _source is ApiAdminProductsSource
              ? (_source as ApiAdminProductsSource).categories
              : ProductCategory.values,
          search: _search,
          category: _category,
          visibility: _visibility,
          onSearch: (_) => _load(debounce: true),
          onCategory: (value) {
            _category = value;
            _load();
          },
          onVisibility: (value) {
            _visibility = value;
            _load();
          },
          onClear: _clear,
        ),
        const SizedBox(height: 24),
        Container(
          decoration: productSurface(),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const SizedBox(
                  height: 480,
                  child: Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Đang tải sản phẩm',
                    ),
                  ),
                )
              : _error
              ? _message(
                  'Không thể tải danh sách sản phẩm',
                  'Vui lòng thử lại. Bộ lọc của bạn được giữ nguyên.',
                  'Thử lại',
                  () => _load(page: _requestedPage, preserveSelection: true),
                )
              : _result!.total == 0
              ? _message(
                  'Không có sản phẩm',
                  _search.text.trim().isNotEmpty ||
                          _category != null ||
                          _visibility != ProductVisibility.all
                      ? 'Không có sản phẩm khớp tìm kiếm và bộ lọc.'
                      : 'Danh sách sản phẩm hiện đang trống.',
                  'Xóa bộ lọc',
                  _clear,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (canSetVisibility && (hideCount > 0 || showCount > 0))
                      AdminSelectionBar(
                        summary: 'Đã chọn ${_selected.length} sản phẩm',
                        hint:
                            _selected.keys.any(
                              (id) => !_result!.items.any((p) => p.id == id),
                            )
                            ? 'Lựa chọn bao gồm sản phẩm ở các trang khác.'
                            : null,
                        onClear: () => setState(_selected.clear),
                        actions: [
                          if (hideCount > 0)
                            _visibilityButton(false, hideCount),
                          if (showCount > 0) _visibilityButton(true, showCount),
                        ],
                      ),
                    ProductsTable(
                      products: _result!.items,
                      selected: _selected.keys.toSet(),
                      onSelect: canSetVisibility ? _selectProduct : null,
                      onSelectPage: canSetVisibility ? _selectPage : null,
                      onEdit:
                          _source is AdminProductsCommands &&
                              AdminScope.maybeOf(context)?.signedIn == true
                          ? (p) =>
                                editAdminProduct(context, _source, product: p)
                          : null,
                      onDelete:
                          _source is AdminProductsCommands &&
                              AdminScope.maybeOf(context)?.signedIn == true
                          ? (p) => deleteAdminProduct(context, _source, p)
                          : null,
                    ),
                    ProductsPagination(result: _result!, onPage: _changePage),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        Text(
          _source is ApiAdminProductsSource
              ? 'Dữ liệu sản phẩm từ backend'
              : _source is AdminProductsCommands
              ? 'Dữ liệu mock trong RAM • Chưa kết nối backend'
              : 'Dữ liệu mock • Chỉ đọc • Chưa kết nối backend',
          style: const TextStyle(fontSize: 12, color: productMuted),
        ),
      ],
    );
  }

  Widget _visibilityButton(bool visible, int count) {
    final action = visible ? 'Hiển thị' : 'Ẩn';
    return OutlinedButton.icon(
      onPressed: () => _changeVisibility(visible),
      icon: Icon(
        visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
      label: Text('$action $count mục đã chọn'),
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
              color: productInk,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: productMuted),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: action, child: Text(button)),
        ],
      ),
    ),
  );
}
