import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/admin_scope.dart';
import '../../data/admin_api.dart';
import '../../widgets/admin_catalog_image.dart';
import '../../widgets/admin_delete_confirmation.dart';
import '../../shared/widgets/admin_list_styles.dart';
import '../../shared/widgets/admin_form_error.dart';

class AdminBannersContent extends StatefulWidget {
  const AdminBannersContent({super.key, required this.api});
  final AdminApi api;

  @override
  State<AdminBannersContent> createState() => _AdminBannersContentState();
}

class _AdminBannersContentState extends State<AdminBannersContent> {
  late Future<List<dynamic>> request = widget.api.all('banners');
  List<Map<String, dynamic>>? _orderedRows;
  bool _savingOrder = false;
  String? _orderError;

  void reload() => setState(() {
    _orderedRows = null;
    _orderError = null;
    request = widget.api.all('banners');
  });

  Future<void> reorder(
    List<Map<String, dynamic>> rows,
    int oldIndex,
    int newIndex,
  ) async {
    if (_savingOrder || oldIndex == newIndex) return;
    final session = AdminScope.of(context);
    final generation = session.generation;
    final api = widget.api;
    final token = api.token;
    if (!session.signedIn ||
        token == null ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    bool sameSession() =>
        mounted &&
        session.signedIn &&
        session.generation == generation &&
        identical(widget.api, api) &&
        api.token == token;
    final next = [...rows];
    next.insert(newIndex, next.removeAt(oldIndex));
    final ordered = [
      for (var i = 0; i < next.length; i++) {...next[i], 'sort_order': i},
    ];
    setState(() {
      _savingOrder = true;
      _orderError = null;
      _orderedRows = ordered;
    });
    try {
      await api.request(
        '/admin/manage/banners/reorder',
        method: 'PATCH',
        body: {
          'ids': [for (final row in ordered) row['id']],
          'expected': [
            for (final row in rows)
              {'id': row['id'], 'sort_order': row['sort_order'] ?? 0},
          ],
        },
      );
      if (sameSession() && ModalRoute.of(context)?.isCurrent == true) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Đã lưu thứ tự banner.')));
      }
    } catch (error) {
      if (sameSession())
        setState(() {
          _orderedRows = null;
          _orderError = adminFormError(error);
          request = api.all('banners');
        });
    } finally {
      if (mounted) setState(() => _savingOrder = false);
    }
  }

  Future<void> edit({Map<String, dynamic>? row, int nextOrder = 0}) async {
    if (_savingOrder) return;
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
    if (_savingOrder) return;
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
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Quản lý banner', style: adminPageTitleStyle),
          FutureBuilder<List<dynamic>>(
            future: request,
            builder: (context, snapshot) => FilledButton(
              onPressed:
                  snapshot.connectionState == ConnectionState.done &&
                      snapshot.hasData &&
                      !_savingOrder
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
        'Kéo tay nắm để sắp xếp; thứ tự tự lưu khi thả. Banner đang bật đứng đầu là banner chính.',
      ),
      if (_savingOrder) ...[
        const SizedBox(height: 12),
        const LinearProgressIndicator(semanticsLabel: 'Đang lưu thứ tự banner'),
      ],
      if (_orderError != null) ...[
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            _orderError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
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
          final rows =
              _orderedRows ??
              (snapshot.data!.cast<Map<String, dynamic>>().toList()
                ..sort((a, b) {
                  final order = ((a['sort_order'] as num?) ?? 0).compareTo(
                    (b['sort_order'] as num?) ?? 0,
                  );
                  return order != 0
                      ? order
                      : (a['id'] as String).compareTo(b['id'] as String);
                }));
          if (rows.isEmpty) return const Text('Chưa có banner.');
          final main = rows
              .where((row) => row['is_active'] == true)
              .firstOrNull;
          return ReorderableListView.builder(
            shrinkWrap: true,
            primary: false,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: rows.length,
            onReorderItem: (oldIndex, newIndex) =>
                reorder(rows, oldIndex, newIndex),
            proxyDecorator: (child, index, animation) => Material(
              type: MaterialType.transparency,
              elevation: 4,
              borderRadius: BorderRadius.circular(16),
              child: child,
            ),
            itemBuilder: (context, index) {
              final row = rows[index];
              return Container(
                key: ValueKey('banner-row-${row['id']}'),
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: adminListSurface(),
                child: Row(
                  children: [
                    Focus(
                      onKeyEvent: (node, event) {
                        if (!_savingOrder && event is KeyDownEvent) {
                          final delta =
                              event.logicalKey == LogicalKeyboardKey.arrowUp
                              ? -1
                              : event.logicalKey == LogicalKeyboardKey.arrowDown
                              ? 1
                              : 0;
                          if (delta != 0 &&
                              index + delta >= 0 &&
                              index + delta < rows.length) {
                            reorder(rows, index, index + delta);
                            return KeyEventResult.handled;
                          }
                        }
                        return KeyEventResult.ignored;
                      },
                      child: Builder(
                        builder: (context) => Tooltip(
                          message: 'Kéo để sắp xếp. Có thể dùng phím lên/xuống khi chọn tay nắm.',
                          child: MouseRegion(
                            cursor: _savingOrder
                                ? SystemMouseCursors.basic
                                : SystemMouseCursors.grab,
                            child: ReorderableDragStartListener(
                              key: ValueKey('banner-drag-${row['id']}'),
                              index: index,
                              enabled: !_savingOrder,
                              child: Semantics(
                                label: 'Sắp xếp banner ${index + 1}',
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  margin: const EdgeInsets.only(right: 12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Focus.of(context).hasFocus
                                          ? const Color(0xFF6B3510)
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.drag_indicator,
                                    color: _savingOrder
                                        ? Colors.grey
                                        : adminListMuted,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 72,
                      height: 96,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: AdminCatalogImage(
                          row['image'] as String? ?? '',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row['title'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${identical(row, main)
                                ? 'Banner chính'
                                : row['is_active'] == true
                                ? 'Đang hiển thị'
                                : 'Đang ẩn'}'
                            ' · Vị trí ${index + 1}',
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        adminTableAction(
                          tooltip: 'Sửa banner ${row['sort_order'] ?? 0}',
                          onPressed: _savingOrder ? null : () => edit(row: row),
                          icon: Icons.edit_outlined,
                        ),
                        IconButton(
                          tooltip: 'Xóa banner ${row['title']}',
                          color: adminDanger,
                          onPressed: _savingOrder
                              ? null
                              : () => deleteBanner(row),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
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
  late bool active = widget.row == null || widget.row?['is_active'] == true;
  bool busy = false;
  Uint8List? previewBytes;
  String? error;
  bool get sessionActive =>
      widget.token != null && widget.api.token == widget.token;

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
          if (id == null) 'sort_order': widget.nextOrder,
        },
      );
      if (mounted && sessionActive) Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    titlePadding: adminDialogTitlePadding,
    contentPadding: adminDialogContentPadding,
    actionsPadding: adminDialogActionsPadding,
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
