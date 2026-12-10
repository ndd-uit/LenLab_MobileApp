import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';
import '../../cart/data/api_cart.dart';

class BlogPage extends StatefulWidget {
  const BlogPage({super.key});
  @override
  State<BlogPage> createState() => _BlogPageState();
}

class _BlogPageState extends State<BlogPage> {
  CustomerApi? api;
  Future<dynamic>? request;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    api ??= CustomerApi(CustomerScope.of(context));
    request ??= api!.request('/blogs', authenticated: false);
  }

  void reload() => setState(() {
    request = api!.request('/blogs', authenticated: false);
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Góc đan móc'),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<dynamic>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: TextButton(
              onPressed: reload,
              child: Text('${snapshot.error}\nThử lại'),
            ),
          );
        final rows = snapshot.data as List;
        if (rows.isEmpty)
          return const Center(child: Text('Chưa có bài viết được đăng.'));
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final blog = rows[i] as Map;
            return Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => BlogDetailPage(blog: blog),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (blog['thumbnail'] is String &&
                        (blog['thumbnail'] as String).startsWith('https://'))
                      Image.network(
                        blog['thumbnail'] as String,
                        width: double.infinity,
                        height: 160,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        blog['title'].toString(),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class BlogDetailPage extends StatefulWidget {
  const BlogDetailPage({super.key, required this.blog});
  final Map blog;
  @override
  State<BlogDetailPage> createState() => _BlogDetailPageState();
}

class _BlogDetailPageState extends State<BlogDetailPage> {
  bool busy = false;
  Future<void> add(Map product) async {
    if (busy) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    if (!store.signedIn) {
      Navigator.pushNamed(context, '/login');
      return;
    }
    setState(() => busy = true);
    try {
      final variants = (product['product_variants'] as List? ?? [])
          .where((v) => (v['stock'] as num? ?? 0) > 0)
          .toList();
      if (variants.isEmpty)
        throw const RepositoryException('Sản phẩm đang hết hàng.');
      Map? chosen = variants.first as Map;
      if (variants.length > 1) {
        chosen = await showModalBottomSheet<Map>(
          context: context,
          builder: (context) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final v in variants)
                  ListTile(
                    title: Text('${v['name']}'),
                    subtitle: Text(money(v['price'] as num)),
                    onTap: () => Navigator.pop(context, v as Map),
                  ),
              ],
            ),
          ),
        );
      }
      if (chosen == null || !mounted) return;
      store.requireSession(actor);
      final products = await store.repository.products();
      store.requireSession(actor);
      final item = products.firstWhere(
        (p) => p.id == product['id'],
        orElse: () =>
            throw const RepositoryException('Sản phẩm không còn được bán.'),
      );
      await ApiCart.of(store).add(item, 1, chosen['name'] as String);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã thêm nguyên liệu vào giỏ.')),
        );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = (widget.blog['blog_products'] as List? ?? [])
        .map((row) => row['products'])
        .whereType<Map>()
        .where((p) => p['status'] == 'active');
    final content = (widget.blog['content'] ?? '')
        .toString()
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&');
    return Scaffold(
      appBar: AppBar(title: const Text('Bài viết')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            widget.blog['title'].toString(),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          SelectableText(content),
          const SizedBox(height: 24),
          if (products.isNotEmpty)
            Text(
              'Nguyên liệu trong bài',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          for (final p in products)
            Card(
              child: ListTile(
                title: Text(p['name'].toString()),
                subtitle: Text(money(p['price'] as num)),
                trailing: IconButton(
                  onPressed: busy ? null : () => add(p),
                  tooltip: 'Thêm vào giỏ',
                  icon: const Icon(Icons.add_shopping_cart),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
