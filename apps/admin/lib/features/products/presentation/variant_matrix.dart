import 'package:flutter/material.dart';

import '../data/api_admin_products_source.dart';
import '../../../shared/widgets/admin_form_error.dart';

class VariantMatrix extends StatefulWidget {
  const VariantMatrix({
    super.key,
    required this.source,
    required this.id,
    required this.rows,
    required this.first,
    required this.second,
    required this.onLabels,
    required this.close,
    required this.saved,
    required this.onBusy,
  });
  final ApiAdminProductsSource source;
  final String id, first, second;
  final List<AdminProductVariant> rows;
  final void Function(String, String) onLabels;
  final VoidCallback close, saved;
  final ValueChanged<bool> onBusy;
  @override
  State<VariantMatrix> createState() => _VariantMatrixState();
}

class _VariantMatrixState extends State<VariantMatrix> {
  late String first = widget.first, second = widget.second;
  String colors = '', sizes = '', price = '', stock = '', sale = '';
  String? error;
  bool busy = false;

  final drafts = <Map<String, dynamic>>[];
  List<String> options(String s) {
    final values = s
        .split(',')
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toSet();
    return values.isEmpty ? [''] : values.toList();
  }

  void preview() {
    final a = options(colors), b = options(sizes);
    final existing = {
      for (final v in widget.rows)
        (
          (v.color ?? '').trim().toLowerCase(),
          (v.size ?? '').trim().toLowerCase(),
        ),
    };
    setState(() {
      drafts.clear();
      error = null;
      if (a.length * b.length > 100) {
        error = 'Tối đa 100 tổ hợp mỗi lần.';
        return;
      }
      for (final x in a) {
        for (final y in b) {
          if ((x.isEmpty && y.isEmpty) ||
              !existing.add((x.toLowerCase(), y.toLowerCase())))
            continue;
          drafts.add({
            'color': x.isEmpty ? null : x,
            'size': y.isEmpty ? null : y,
            'price': price,
            'sale': sale,
            'stock': stock,
          });
        }
      }
      if (drafts.isEmpty) error = 'Hãy nhập ít nhất một lựa chọn mới.';
    });
  }

  Future<void> save() async {
    final data = <Map<String, dynamic>>[];
    for (final d in drafts) {
      final base = int.tryParse(d['price']) ?? 0,
          qty = int.tryParse(d['stock']) ?? -1;
      final discount = d['sale'] == '' ? null : int.tryParse(d['sale']) ?? 0;
      if (base <= 0 ||
          qty < 0 ||
          discount != null && (discount <= 0 || discount >= base)) {
        setState(
          () => error =
              'Dòng ${data.length + 1} cần giá gốc dương, giá giảm thấp hơn giá gốc và tồn kho không âm.',
        );
        return;
      }
      data.add({
        'color': d['color'],
        'size': d['size'],
        'price': discount ?? base,
        'old_price': discount == null ? null : base,
        'stock': qty,
      });
    }
    setState(() {
      busy = true;
      error = null;
    });
    widget.onBusy(true);
    try {
      if (first.trim() != widget.first || second.trim() != widget.second) {
        await widget.source.saveLabels(widget.id, first.trim(), second.trim());
        if (!mounted) return;
        widget.onLabels(first.trim(), second.trim());
      }
      if (data.isNotEmpty) await widget.source.createVariants(widget.id, data);
      if (mounted) widget.saved();
    } catch (e) {
      if (mounted) setState(() => error = adminFormError(e));
    } finally {
      if (mounted) {
        widget.onBusy(false);
        setState(() => busy = false);
      }
    }
  }

  Widget input(String label, String value, ValueChanged<String> change) =>
      Expanded(
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: TextFormField(
            enabled: !busy,
            initialValue: value,
            onChanged: (s) => change(s.trim()),
            decoration: InputDecoration(
              isDense: true,
              labelText: label,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Nhóm phân loại', style: Theme.of(context).textTheme.titleMedium),
      const Text(
        'Nhập các lựa chọn cách nhau bằng dấu phẩy. Có thể bỏ trống một nhóm. Tên nhóm áp dụng cho toàn sản phẩm.',
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          input('Tên nhóm 1', first, (s) => first = s),
          input('Tên nhóm 2', second, (s) => second = s),
        ],
      ),
      Row(
        children: [
          input(
            'Nhóm 1 · ví dụ Kem, Đen',
            colors,
            (s) => setState(() {
              colors = s;
              drafts.clear();
            }),
          ),
          input(
            'Nhóm 2 · ví dụ S, M, L',
            sizes,
            (s) => setState(() {
              sizes = s;
              drafts.clear();
            }),
          ),
        ],
      ),
      Row(
        children: [
          input('Giá gốc', price, (s) => price = s),
          input('Giá khuyến mãi', sale, (s) => sale = s),
          input('Tồn mỗi loại', stock, (s) => stock = s),
        ],
      ),
      OutlinedButton(
        onPressed: busy ? null : preview,
        child: const Text('Tạo lại bảng từ giá và tồn kho trên'),
      ),
      const Text(
        'Các dòng cũ được giữ nguyên. Nếu không bán dòng Tiêu chuẩn, hãy tắt dòng đó trong phần chỉnh sửa.',
      ),
      for (final d in drafts)
        Row(
          key: ObjectKey(d),
          children: [
            Expanded(
              child: Text(
                [d['color'], d['size']].whereType<String>().join(' · '),
              ),
            ),
            input('Giá gốc', d['price'], (s) => d['price'] = s),
            input('Giá giảm', d['sale'], (s) => d['sale'] = s),
            input('Tồn', d['stock'], (s) => d['stock'] = s),
            IconButton(
              tooltip: 'Bỏ tổ hợp',
              onPressed: busy ? null : () => setState(() => drafts.remove(d)),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: busy ? null : widget.close,
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed:
                busy ||
                    drafts.isEmpty &&
                        (colors.isNotEmpty ||
                            sizes.isNotEmpty ||
                            first == widget.first && second == widget.second)
                ? null
                : save,
            child: Text(
              drafts.isEmpty
                  ? 'Lưu tên nhóm'
                  : 'Thêm ${drafts.length} phân loại',
            ),
          ),
        ],
      ),
    ],
  );
}
