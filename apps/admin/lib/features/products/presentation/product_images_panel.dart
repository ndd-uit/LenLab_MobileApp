import '../../../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';

import '../../../shared/widgets/admin_form_error.dart';
import '../../../widgets/admin_catalog_image.dart';
import '../data/api_admin_products_source.dart';
import 'widgets/product_editor_ui.dart';

class ProductImagesPanel extends StatefulWidget {
  const ProductImagesPanel({
    super.key,
    required this.source,
    required this.productId,
    required this.canEdit,
    required this.onChanged,
    required this.onBusy,
    required this.onCoverChanged,
  });
  final ApiAdminProductsSource source;
  final String productId;
  final bool Function() canEdit;
  final VoidCallback onChanged;
  final ValueChanged<bool> onBusy;
  final ValueChanged<String?> onCoverChanged;

  @override
  State<ProductImagesPanel> createState() => _ProductImagesPanelState();
}

class _ProductImagesPanelState extends State<ProductImagesPanel> {
  late Future<List<AdminProductImage>> request = load();
  bool busy = false;
  String? error;
  bool get current =>
      mounted && widget.canEdit() && ModalRoute.of(context)?.isCurrent == true;

  Future<List<AdminProductImage>> load() async {
    final rows = await widget.source.loadImages(widget.productId);
    if (current)
      widget.onCoverChanged(
        (rows.where((i) => i.primary).firstOrNull ?? rows.firstOrNull)?.url,
      );
    return rows;
  }

  Future<void> run(Future<void> Function() action) async {
    if (!current || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    widget.onBusy(true);
    try {
      await action();
    } catch (e) {
      if (current) setState(() => error = adminFormError(e));
    } finally {
      if (mounted) {
        setState(() => busy = false);
        widget.onBusy(false);
      }
    }
  }

  void changed() {
    widget.onChanged();
    setState(() {
      request = load();
    });
  }

  Future<void> add(List<AdminProductImage> rows) => run(() async {
    final url = await widget.source.api.pickAndUpload(digital: false);
    if (!current || url == null) return;
    var order = 0;
    for (final image in rows) {
      if (image.order >= order) order = image.order + 1;
    }
    await widget.source.addImage(
      widget.productId,
      url,
      primary: rows.isEmpty,
      order: order,
    );
    if (current) changed();
  });

  Future<void> remove(AdminProductImage image) => run(() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        titlePadding: adminDialogTitlePadding,
        contentPadding: adminDialogContentPadding,
        actionsPadding: adminDialogActionsPadding,
        title: const Text('Xóa ảnh sản phẩm?'),
        content: const Text(
          'Ảnh sẽ được gỡ khỏi sản phẩm. Nếu xóa ảnh chính, ảnh đầu tiên còn lại sẽ được dùng làm ảnh bìa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa ảnh'),
          ),
        ],
      ),
    );
    if (!current || confirmed != true) return;
    await widget.source.deleteImage(image);
    if (current) changed();
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<List<AdminProductImage>>(
    future: request,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done)
        return const SizedBox(
          height: 240,
          child: Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Đang tải ảnh sản phẩm',
            ),
          ),
        );
      if (snapshot.hasError)
        return Column(
          children: [
            const Text('Không tải được ảnh sản phẩm.'),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      request = load();
                    }),
              child: const Text('Thử lại ảnh'),
            ),
          ],
        );
      final rows = snapshot.requireData;
      final cover =
          rows.where((i) => i.primary).firstOrNull ?? rows.firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${rows.length} ảnh sản phẩm',
                  style: ProductEditorUi.heading,
                ),
              ),
              IconButton(
                tooltip: 'Tải lại ảnh',
                onPressed: busy
                    ? null
                    : () => setState(() {
                        request = load();
                      }),
                icon: const Icon(Icons.refresh),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('images-add'),
                onPressed: busy ? null : () => add(rows),
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(busy ? 'Đang xử lý…' : 'Thêm ảnh'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Ảnh được lưu ngay. Ảnh chính dùng trên thẻ sản phẩm; các ảnh còn lại hiển thị trong chi tiết sản phẩm.',
            style: ProductEditorUi.caption,
          ),
          const SizedBox(height: 16),
          if (error != null) ...[
            Semantics(
              key: const ValueKey('images-error'),
              liveRegion: true,
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text('Chưa có ảnh. Thêm ảnh đầu tiên để làm ảnh chính.'),
              ),
            ),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final image in rows)
                SizedBox(
                  width: 232,
                  child: ProductEditorUi.card(
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            height: 180,
                            child: AdminCatalogImage(
                              image.url,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: image == cover
                                  ? const Row(
                                      children: [
                                        Icon(
                                          Icons.star,
                                          size: 18,
                                          color: ProductEditorUi.ink,
                                        ),
                                        SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'Ảnh chính',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    )
                                  : TextButton(
                                      key: ValueKey(
                                        'image-primary-${image.id}',
                                      ),
                                      onPressed: busy
                                          ? null
                                          : () => run(() async {
                                              await widget.source
                                                  .setPrimaryImage(image);
                                              if (current) changed();
                                            }),
                                      child: const Text('Đặt làm ảnh chính'),
                                    ),
                            ),
                            IconButton(
                              key: ValueKey('image-delete-${image.id}'),
                              tooltip: 'Xóa ảnh ${rows.indexOf(image) + 1}',
                              onPressed: busy ? null : () => remove(image),
                              icon: const Icon(Icons.delete_outline),
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}
