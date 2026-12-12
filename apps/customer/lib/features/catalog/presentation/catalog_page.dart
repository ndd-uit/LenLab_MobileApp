import '../../../shared/widgets/customer_refresh.dart';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/shared/navigation/customer_drawer.dart';

import 'catalog_styles.dart';
import 'widgets/catalog_header.dart';
import 'widgets/catalog_categories.dart';
import 'widgets/catalog_grid.dart';
import 'widgets/catalog_product_card.dart';
import 'widgets/catalog_load_more.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    this.initialCategory = 'Tất cả',
    this.autofocusSearch = false,
  });
  final String initialCategory;
  final bool autofocusSearch;
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final scroll = ScrollController();
  Future<List<Product>>? request;
  late String category = widget.initialCategory;
  String sort = 'Mặc định';
  int? minPrice, maxPrice;
  List<String> categories = List.of(catalogCategoryLabels);
  static const batchSize = 6;
  int visibleCount = batchSize;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    request ??= CustomerScope.of(context).repository.products();
  }

  @override
  void dispose() {
    search.dispose();
    searchFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  void selectCategory(String value) => setState(() {
    category = value;
    visibleCount = batchSize;
  });
  void reset() => setState(() {
    category = 'Tất cả';
    search.clear();
    sort = 'Mặc định';
    minPrice = null;
    maxPrice = null;
    visibleCount = batchSize;
  });

  void filter() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lọc sản phẩm',
                style: P2.serif(22, weight: FontWeight.w700),
              ),
              gap,
              if (CustomerScope.of(context).repository
                  is! MockLenlabRepository) ...[
                for (final range in <(String, int?, int?)>[
                  ('Tất cả mức giá', null, null),
                  ('Dưới 100.000đ', null, 100000),
                  ('100.000đ – 300.000đ', 100000, 300000),
                  ('Trên 300.000đ', 300000, null),
                ])
                  ListTile(
                    title: Text(range.$1),
                    trailing: minPrice == range.$2 && maxPrice == range.$3
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () {
                      setState(() {
                        minPrice = range.$2;
                        maxPrice = range.$3;
                        visibleCount = batchSize;
                      });
                      Navigator.pop(sheet);
                    },
                  ),
                const Divider(),
              ],
              for (final value in categories)
                ListTile(
                  title: Text(value),
                  selected: category == value,
                  trailing: category == value ? const Icon(Icons.check) : null,
                  onTap: () {
                    selectCategory(value);
                    Navigator.pop(sheet);
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );
  Future<void> refreshData() async {
    final next = customerReload(
      context,
      () => CustomerScope.of(context).repository.products(),
    );
    setState(() {
      request = next;
      visibleCount = batchSize;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const CustomerDrawer(),
    drawerScrimColor: const Color(0x996E6E6D),
    appBar: CatalogHeader(onSearch: searchFocus.requestFocus),
    body: CustomerRefresh(
      onRefresh: refreshData,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: TextField(
                key: const ValueKey('catalog-search'),
                controller: search,
                focusNode: searchFocus,
                autofocus: widget.autofocusSearch,
                onChanged: (_) => setState(() => visibleCount = batchSize),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => searchFocus.unfocus(),
                decoration: InputDecoration(
                  hintText: 'Tìm kiếm sản phẩm',
                  filled: true,
                  fillColor: P2.cream,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 22,
                    color: P2.brown,
                  ),
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa tìm kiếm',
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () {
                            setState(() {
                              search.clear();
                              visibleCount = batchSize;
                            });
                            searchFocus.requestFocus();
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: P2.brown),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: P2.brown),
                  ),
                ),
              ),
            ),
            CatalogCategories(
              labels: categories,
              value: category,
              onChanged: selectCategory,
              onFilter: filter,
            ),
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('catalog-scroll'),
                controller: scroll,
                padding: EdgeInsets.fromLTRB(16, 24, 16, 56),
                child: FutureBuilder<List<Product>>(
                  future: request,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const CatalogLoading();
                    }
                    if (snapshot.hasError) {
                      return EmptyPanel(
                        'Không thể tải sản phẩm',
                        description: 'Không thể kết nối. Vui lòng thử lại.',
                        action: P2Button(
                          'Thử lại',
                          onPressed: () => setState(() {
                            request = CustomerScope.of(context).repository
                                .products();
                          }),
                        ),
                      );
                    }
                    if (CustomerScope.of(context).repository
                        is! MockLenlabRepository) {
                      final actual = <String>{
                        'Tất cả',
                        ...snapshot.data!
                            .map((p) => p.category)
                            .where((name) => name.isNotEmpty),
                      }.toList();
                      if (actual.join('|') != categories.join('|')) {
                        categories = actual;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) setState(() {});
                        });
                      }
                    }
                    final products = snapshot.data!
                        .where(
                          (p) =>
                              p.published &&
                              p.stock > 0 &&
                              ((minPrice == null && maxPrice == null) ||
                                  (p.variants.isEmpty
                                          ? [p.price]
                                          : p.variants
                                                .where((v) => v.stock > 0)
                                                .map((v) => v.price))
                                      .any(
                                        (price) =>
                                            (minPrice == null ||
                                                price >= minPrice!) &&
                                            (maxPrice == null ||
                                                price <= maxPrice!),
                                      )) &&
                              (category == 'Tất cả' ||
                                  p.category == category) &&
                              p.name.toLowerCase().contains(
                                search.text.trim().toLowerCase(),
                              ),
                        )
                        .toList();
                    if (sort != 'Mặc định') {
                      products.sort(
                        (a, b) => sort == 'Giá tăng dần'
                            ? a.price.compareTo(b.price)
                            : b.price.compareTo(a.price),
                      );
                    }
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(text: 'Hiển thị '),
                                    TextSpan(
                                      text: '${products.length}',
                                      style: const TextStyle(color: P2.green),
                                    ),
                                    const TextSpan(text: ' sản phẩm'),
                                  ],
                                ),
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 20 / 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Sắp xếp',
                              initialValue: sort,
                              onSelected: (value) => setState(() {
                                sort = value;
                                visibleCount = batchSize;
                              }),
                              itemBuilder: (_) => [
                                for (final value in catalogSortOptions)
                                  CheckedPopupMenuItem(
                                    value: value,
                                    checked: sort == value,
                                    child: Text(value),
                                  ),
                              ],
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                child: Row(
                                  children: [
                                    const Text(
                                      'Sắp xếp',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    P2Asset.node(
                                      catalogNode,
                                      'imgContainer5',
                                      width: 9,
                                      height: 5.55,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (products.isEmpty)
                          EmptyPanel(
                            'Không có kết quả',
                            description: 'Thử từ khóa hoặc danh mục khác.',
                            action: P2Button('Xóa bộ lọc', onPressed: reset),
                          )
                        else
                          CatalogGrid(
                            children: [
                              for (final product in products.take(visibleCount))
                                CatalogProductCard(product: product),
                            ],
                          ),
                        if (products.isNotEmpty)
                          CatalogLoadMore(
                            shown: products.take(visibleCount).length,
                            total: products.length,
                            onLoadMore: () => setState(() {
                              visibleCount = (visibleCount + batchSize).clamp(
                                0,
                                products.length,
                              );
                            }),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
