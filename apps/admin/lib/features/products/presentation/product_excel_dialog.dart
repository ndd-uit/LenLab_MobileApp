import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/admin_form_error.dart';
import '../data/api_admin_products_source.dart';
import 'excel_drop_stub.dart'
    if (dart.library.js_interop) 'excel_drop_web.dart';
import 'widgets/product_styles.dart';

Future<void> downloadProducts(
  BuildContext context,
  ApiAdminProductsSource source, {
  bool template = false,
}) async {
  final zip = template
      ? false
      : await showDialog<bool>(
          context: context,
          builder: (dialog) => SimpleDialog(
            title: const Text('Xuất sản phẩm'),
            backgroundColor: Colors.white,
            children: [
              ListTile(
                leading: const Icon(Icons.folder_zip_outlined),
                title: const Text('Excel kèm ảnh (.zip)'),
                subtitle: const Text('Lưu ảnh và bảng sản phẩm để nhập lại.'),
                onTap: () => Navigator.pop(dialog, true),
              ),
              ListTile(
                leading: const Icon(Icons.table_chart_outlined),
                title: const Text('Chỉ Excel (.xlsx)'),
                subtitle: const Text('Xem giá, tồn kho, SKU và trạng thái.'),
                onTap: () => Navigator.pop(dialog, false),
              ),
            ],
          ),
        );
  if (zip == null || !context.mounted) return;
  final name = template
      ? 'LENLAB-mau-san-pham.xlsx'
      : zip
      ? 'LENLAB-san-pham.zip'
      : 'LENLAB-san-pham.xlsx';
  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await source.api.request(
      '/admin/manage/excel/${template
          ? 'template'
          : zip
          ? 'export-zip'
          : 'export'}',
    );
    final file = XFile.fromData(
      base64Decode(result['file'] as String),
      name: name,
      mimeType: zip
          ? 'application/zip'
          : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    final path = kIsWeb
        ? name
        : (await getSaveLocation(suggestedName: name))?.path;
    if (path != null) await file.saveTo(path);
  } catch (e) {
    if (template) rethrow;
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(adminFormError(e))));
    }
  }
}

Future<void> showProductImport(
  BuildContext context,
  ApiAdminProductsSource source,
) async {
  final count = await showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ProductExcelDialog(source: source),
  );
  if (count != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Đã thêm $count sản phẩm ẩn. Kiểm tra trước khi hiển thị.',
        ),
      ),
    );
  }
}

class ProductExcelDialog extends StatefulWidget {
  const ProductExcelDialog({super.key, required this.source, this.pick});
  final Future<List<XFile>> Function(bool images)? pick;
  final ApiAdminProductsSource source;
  @override
  State<ProductExcelDialog> createState() => _ProductExcelDialogState();
}

class _ProductExcelDialogState extends State<ProductExcelDialog> {
  static const mb = 1024 * 1024;
  bool busy = false;
  String? error, workbook;
  String fileName = '';
  bool get archive => fileName.toLowerCase().endsWith('.zip');
  List<XFile> photos = [];
  Map? preview;
  int revision = 0;
  late final VoidCallback stop;
  @override
  void initState() {
    super.initState();
    stop = listenForFiles(
      (files) {
        if (mounted && !busy) run(() => load(files));
      },
      () {
        if (mounted && !busy) {
          setState(
            () => error = 'Không đọc được tệp. Kiểm tra dung lượng và thử lại.',
          );
        }
      },
    );
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = adminFormError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choose(bool images) async {
    final files =
        await (widget.pick?.call(images) ??
            openFiles(
              acceptedTypeGroups: [
                XTypeGroup(
                  label: images ? 'Ảnh' : 'Excel',
                  extensions: images
                      ? ['jpg', 'jpeg', 'webp', 'png']
                      : ['xlsx', 'zip'],
                ),
              ],
            ));
    if (files.isNotEmpty && mounted) await load(files);
  }

  Future<void> load(List<XFile> files) async {
    preview = null;
    final sheets = files
        .where(
          (f) =>
              RegExp(r'\.(xlsx|zip)$', caseSensitive: false).hasMatch(f.name),
        )
        .toList();
    final images = files.where((f) => !sheets.contains(f)).toList();
    if (images.isNotEmpty &&
        (sheets.isEmpty
            ? archive
            : sheets.first.name.toLowerCase().endsWith('.zip'))) {
      throw Exception('Chỉ chọn ZIP hoặc chọn Excel cùng các ảnh rời.');
    }
    if (sheets.length > 1 ||
        images.any(
          (f) => !RegExp(
            r'\.(jpe?g|png|webp)$',
            caseSensitive: false,
          ).hasMatch(f.name),
        )) {
      throw Exception('Chọn một file .xlsx và các ảnh JPG, PNG hoặc WebP.');
    }
    if (sheets.isNotEmpty) {
      final sheet = sheets.single;
      if (sheet.name.toLowerCase().endsWith('.zip')) {
        if (await sheet.length() > 22 * mb)
          throw Exception('ZIP tối đa 22 MB.');
        photos = [];
      } else if (await sheet.length() > 2 * mb) {
        throw Exception('File Excel tối đa 2 MB.');
      }
      workbook = base64Encode(await sheet.readAsBytes());
      fileName = sheet.name;
    }
    if (images.isNotEmpty) {
      int total = 0;
      for (final image in images) {
        final size = await image.length();
        total += size;
        if (size > 5 * mb || total > 20 * mb) {
          throw Exception('Mỗi ảnh tối đa 5 MB, tổng ảnh tối đa 20 MB.');
        }
      }
      photos = images;
    }
    if (workbook != null && mounted) {
      revision = widget.source.revision;
      preview = await widget.source.api.request(
        '/admin/manage/excel/preview',
        method: 'POST',
        body: {
          'file': workbook,
          if (archive) 'archive': true,
          'photos': [
            for (final f in photos) {'name': f.name},
          ],
        },
      ) as Map;
    }
  }

  Future<void> confirm() async {
    final data = preview!;
    final needed = data['needed'] as List;
    final files = [
      for (final f in photos)
        if (needed.contains(f.name))
          {'name': f.name, 'data': base64Encode(await f.readAsBytes())},
    ];
    if (!mounted) return;
    await widget.source.importWorkbook({
      'file': workbook,
      if (archive) 'archive': true,
      'digest': data['digest'],
      'photos': files,
    }, revision);
    if (mounted) Navigator.pop(context, data['count'] as int);
  }

  @override
  Widget build(BuildContext context) {
    final rows = (preview?['rows'] as List? ?? []).cast<Map>();
    final invalid = rows.where((r) => (r['errors'] as List).isNotEmpty).length;
    final missing = preview?['withoutImages'] ?? 0;
    return PopScope(
      canPop: !busy,
      child: Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940, maxHeight: 680),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Nhập sản phẩm từ Excel hoặc ZIP',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                          color: productInk,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => run(
                              () => downloadProducts(
                                context,
                                widget.source,
                                template: true,
                              ),
                            ),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Tải file mẫu'),
                    ),
                  ],
                ),
                const Text(
                  'Mỗi dòng là một phân loại. Các dòng cùng mã SP được gộp lại. Chỉ tạo mới ở trạng thái ẩn.',
                  style: TextStyle(color: productMuted),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: productBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: busy
                                ? null
                                : () => run(() => choose(false)),
                            icon: const Icon(Icons.upload_file, size: 18),
                            label: Text(
                              workbook == null
                                  ? 'Chọn Excel hoặc ZIP'
                                  : 'Đổi tệp',
                            ),
                          ),
                          if (!archive)
                            OutlinedButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => run(() => choose(true)),
                              icon: const Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 18,
                              ),
                              label: Text(
                                photos.isEmpty
                                    ? 'Chọn ảnh từ máy'
                                    : 'Đổi ảnh (${photos.length})',
                              ),
                            ),
                          Text(
                            fileName.isEmpty
                                ? 'Hoặc kéo thả tệp vào đây'
                                : fileName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Chọn ZIP kèm ảnh (tối đa 22 MB) hoặc Excel (500 dòng, 2 MB) và ảnh rời (5 MB/ảnh, tổng 20 MB). SKU tự sinh lại, sản phẩm nhập luôn ẩn.',
                        style: TextStyle(fontSize: 13, color: productMuted),
                      ),
                    ],
                  ),
                ),
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                if (preview != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    "${preview!['count']} sản phẩm   ·   ${rows.length} phân loại   ·   $invalid dòng lỗi",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: invalid > 0 ? Colors.red.shade800 : productInk,
                    ),
                  ),
                  if (missing > 0)
                    Text(
                      '$missing sản phẩm chưa có ảnh. Có thể bổ sung sau khi nhập.',
                      style: const TextStyle(color: Color(0xFF975323)),
                    ),
                  const SizedBox(height: 8),
                  const _PreviewRow(),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: rows.length,
                      itemBuilder: (_, i) => _PreviewRow(row: rows[i]),
                    ),
                  ),
                ],
                const Divider(height: 30),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: const Text('Hủy'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed:
                          busy || rows.isEmpty || invalid > 0 || error != null
                          ? null
                          : () => run(confirm),
                      child: const Text('Nhập sản phẩm ẩn'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({this.row});
  final Map? row;
  @override
  Widget build(BuildContext context) {
    final r = row;
    final problems = r?['errors'] as List? ?? [];
    final values = r == null
        ? ['Dòng', 'Mã và sản phẩm', 'Phân loại', 'Giá bán', 'Tồn', 'Kiểm tra']
        : [
            "${r['line']}",
            "${r['code']} · ${r['name']}\n${r['category']}",
            r['variant'].toString(),
            productMoney(
              int.tryParse(r['promo'] == '' ? r['base'] : r['promo']) ?? 0,
            ),
            "${r['qty']}",
            problems.isEmpty
                ? "Hợp lệ · ${r['images']} ảnh"
                : problems.join('\n'),
          ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: r == null ? const Color(0xFFF7F8FA) : null,
        border: const Border(bottom: BorderSide(color: productBorder)),
      ),
      child: Row(
        children: [
          for (int i = 0; i < values.length; i++)
            Expanded(
              flex: const [2, 8, 5, 5, 2, 9][i],
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  values[i],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: r == null ? FontWeight.bold : FontWeight.normal,
                    color: i == 5 && problems.isNotEmpty
                        ? Colors.red.shade800
                        : productInk,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
