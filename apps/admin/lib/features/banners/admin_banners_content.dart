import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/admin_scope.dart';
import '../../data/admin_api.dart';
import '../../widgets/admin_catalog_image.dart';
import '../../widgets/admin_delete_confirmation.dart';

class AdminBannersContent extends StatefulWidget {
  const AdminBannersContent({super.key, required this.api});
  final AdminApi api;

  @override
  State<AdminBannersContent> createState() => _AdminBannersContentState();
}

class _AdminBannersContentState extends State<AdminBannersContent> {
  late Future<List<dynamic>> request = widget.api.all('banners');

  void reload() => setState(() {
    request = widget.api.all('banners');
  });

  Future<void> edit({Map<String, dynamic>? row, int nextOrder = 0}) async {
    final token = widget.api.token;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BannerEditor(
        api: widget.api,
        row: row,
        token: token,
        nextOrder: nextOrder,
      ),
    );
    if (mounted && saved == true && token == widget.api.token) reload();
  }

  Future<void> deleteBanner(Map<String, dynamic> row) async {
    final api = widget.api;
    final token = api.token;
    final session = AdminScope.of(context);
    final generation = session.generation;
    if (!session.signedIn ||
        token == null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    bool isCurrentSession() =>
        mounted &&
        session.signedIn &&
        session.generation == generation &&
        widget.api == api &&
        api.token == token;
    final id = Uri.encodeComponent(row['id'] as String);
    final deleted = await confirmAdminDelete(
      context,
      title: 'Xóa banner?',
      description: 'Xóa “${row['title']}” khỏi danh sách banner trang chủ.',
      isCurrentSession: isCurrentSession,
      delete: () async {
        await api.request('/admin/manage/banners/$id', method: 'DELETE');
      },
    );
    if (deleted && isCurrentSession()) reload();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 16,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Quản lý banner',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          FutureBuilder<List<dynamic>>(
            future: request,
            builder: (context, snapshot) => FilledButton(
              onPressed:
                  snapshot.connectionState == ConnectionState.done &&
                      snapshot.hasData
                  ? () {
                      var nextOrder = 0;
                      for (final row in snapshot.data!) {
                        final order = row['sort_order'] as int? ?? 0;
                        if (order >= nextOrder) nextOrder = order + 1;
                      }
                      edit(nextOrder: nextOrder);
                    }
                  : null,
              child: const Text('Thêm banner'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const Text(
        'Banner đang bật có thứ tự nhỏ nhất làm ảnh đầu trang Customer. '
        'Nên dùng ảnh dọc cho banner chính.',
      ),
      const SizedBox(height: 16),
      FutureBuilder<List<dynamic>>(
        future: request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator(
              semanticsLabel: 'Đang tải banner',
            );
          }
          if (snapshot.hasError) {
            return TextButton(
              onPressed: reload,
              child: const Text('Tải lại banner'),
            );
          }
          final rows = snapshot.data!.cast<Map<String, dynamic>>().toList()
            ..sort((a, b) {
              final order = ((a['sort_order'] as num?) ?? 0).compareTo(
                (b['sort_order'] as num?) ?? 0,
              );
              return order != 0
                  ? order
                  : (a['id'] as String).compareTo(b['id'] as String);
            });
          if (rows.isEmpty) return const Text('Chưa có banner.');
          final main = rows
              .where((row) => row['is_active'] == true)
              .firstOrNull;
          return Column(
            children: [
              for (final row in rows)
                Card(
                  child: ListTile(
                    leading: SizedBox(
                      width: 64,
                      height: 44,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: AdminCatalogImage(row['image'] as String? ?? ''),
                      ),
                    ),
                    title: Text(row['title'] as String),
                    subtitle: Text(
                      '${identical(row, main)
                          ? 'Banner chính'
                          : row['is_active'] == true
                          ? 'Đang hiển thị'
                          : 'Đang ẩn'}'
                      ' · Thứ tự ${row['sort_order'] ?? 0}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => edit(row: row),
                          child: const Text('Sửa'),
                        ),
                        IconButton(
                          tooltip: 'Xóa banner ${row['title']}',
                          onPressed: () => deleteBanner(row),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _BannerEditor extends StatefulWidget {
  const _BannerEditor({
    required this.api,
    this.row,
    required this.token,
    required this.nextOrder,
  });
  final int nextOrder;
  final AdminApi api;
  final Map<String, dynamic>? row;
  final String? token;

  @override
  State<_BannerEditor> createState() => _BannerEditorState();
}

class _BannerEditorState extends State<_BannerEditor> {
  final form = GlobalKey<FormState>();
  late String imageUrl = widget.row?['image'] as String? ?? '';
  late final sort = TextEditingController(
    text: '${widget.row?['sort_order'] ?? widget.nextOrder}',
  );
  late bool active = widget.row == null || widget.row?['is_active'] == true;
  bool busy = false;
  Uint8List? previewBytes;
  String? error;
  bool get sessionActive =>
      widget.token != null && widget.api.token == widget.token;

  @override
  void dispose() {
    sort.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy || !sessionActive) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted && sessionActive) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    await run(() async {
      final id = widget.row?['id'];
      await widget.api.request(
        id == null ? '/admin/manage/banners' : '/admin/manage/banners/$id',
        method: id == null ? 'POST' : 'PATCH',
        body: {
          if (id == null) 'title': 'Banner trang chủ',
          if (id == null || previewBytes != null) 'image': imageUrl,
          if (id == null) 'link': null,
          'is_active': active,
          'sort_order': int.parse(sort.text),
        },
      );
      if (mounted && sessionActive) Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.row == null ? 'Thêm banner' : 'Sửa banner'),
    content: SizedBox(
      width: 500,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => run(() async {
                          final url = await widget.api.pickAndUpload(
                            digital: false,
                            banner: true,
                            onFileReady: (bytes) {
                              if (!mounted || !sessionActive) return;
                              setState(() {
                                imageUrl = '';
                                previewBytes = bytes;
                              });
                            },
                          );
                          if (mounted && sessionActive && url != null) {
                            imageUrl = url;
                          }
                        }),
                  icon: const Icon(Icons.upload),
                  label: Text(widget.row == null ? 'Chọn ảnh' : 'Đổi ảnh'),
                ),
              ),
              if (previewBytes != null || imageUrl.isNotEmpty)
                SizedBox(
                  height: (MediaQuery.sizeOf(context).height * 0.45)
                      .clamp(160.0, 380.0)
                      .toDouble(),
                  child: previewBytes == null
                      ? AdminCatalogImage(imageUrl, fit: BoxFit.contain)
                      : Image.memory(
                          previewBytes!,
                          fit: BoxFit.contain,
                          semanticLabel: 'Xem trước ảnh banner',
                          errorBuilder: (_, _, _) => const Text(
                            'Không đọc được ảnh xem trước. Hãy chọn ảnh khác.',
                          ),
                        ),
                ),
              if (widget.row != null) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: sort,
                  enabled: !busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Thứ tự hiển thị',
                  ),
                  validator: (value) => (int.tryParse(value ?? '') ?? -1) < 0
                      ? 'Nhập số nguyên không âm.'
                      : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hiển thị banner'),
                  value: active,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => active = value),
                ),
              ],
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed:
            busy ||
                ((widget.row == null || previewBytes != null) &&
                    !widget.api.acceptsImageUrl(imageUrl))
            ? null
            : save,
        child: Text(busy ? 'Đang xử lý…' : 'Lưu banner'),
      ),
    ],
  );
}
