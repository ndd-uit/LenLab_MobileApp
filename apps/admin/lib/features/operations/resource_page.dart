import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../data/admin_api.dart';

String rowTitle(Map row) =>
    (row['name'] ??
            row['title'] ??
            row['code'] ??
            row['file_name'] ??
            row['question'] ??
            row['comment'] ??
            row['reason'] ??
            'Mục đã lưu')
        .toString();
String optionLabel(String value) =>
    const <String, String>{
      'physical': 'Sản phẩm vật lý',
      'digital': 'Sản phẩm số',
      'active': 'Hoạt động',
      'inactive': 'Ngừng hoạt động',
      'hidden': 'Ẩn',
      'fixed': 'Giảm tiền',
      'percent': 'Giảm phần trăm',
      'percentage': 'Giảm phần trăm',
      'public': 'Công khai',
      'draft': 'Bản nháp',
      'published': 'Đã đăng',
      'pdf': 'PDF',
      'video': 'Video',
      'products': 'Sản phẩm',
      'orders': 'Đơn hàng',
      'payments': 'Thanh toán',
      'shipping': 'Giao hàng',
    }[value] ??
    value;

class AdminResourcePage extends StatefulWidget {
  const AdminResourcePage({
    super.key,
    required this.api,
    required this.resource,
    required this.definition,
  });
  final AdminApi api;
  final String resource;
  final Map definition;
  @override
  State<AdminResourcePage> createState() => _AdminResourcePageState();
}

class _AdminResourcePageState extends State<AdminResourcePage> {
  late Future<List<dynamic>> request = widget.api.all(widget.resource);
  String search = '';
  void reload() => setState(() => request = widget.api.all(widget.resource));
  Future<void> edit([Map? row]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminResourceEditor(
          api: widget.api,
          resource: widget.resource,
          definition: widget.definition,
          row: row,
        ),
      ),
    );
    if (saved == true && mounted) reload();
  }

  Future<void> remove(Map row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          widget.resource == 'products' ? 'Ẩn sản phẩm?' : 'Xóa mục này?',
        ),
        content: Text(rowTitle(row)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.request(
        '/admin/manage/${widget.resource}/${row['id']}',
        method: 'DELETE',
      );
      if (mounted) reload();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.definition['label'] as String),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: widget.definition['noCreate'] == true
        ? null
        : FloatingActionButton.extended(
            onPressed: () => edit(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm mới'),
          ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Tìm trong danh sách',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) =>
                setState(() => search = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<dynamic>>(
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
              final rows = snapshot.data!
                  .where(
                    (row) =>
                        rowTitle(row as Map).toLowerCase().contains(search),
                  )
                  .toList();
              if (rows.isEmpty)
                return const Center(child: Text('Chưa có dữ liệu phù hợp.'));
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final row = rows[i] as Map;
                  final subtitle = <String>[
                    if (row['price'] is num) money(row['price'] as num),
                    if (row['stock'] != null) 'Tồn kho: ${row['stock']}',
                    if (row['status'] is String)
                      optionLabel(row['status'] as String),
                    if (row['rating'] != null) '${row['rating']} sao',
                    if (row['is_visible'] != null)
                      row['is_visible'] == true ? 'Đang hiển thị' : 'Đã ẩn',
                  ];
                  return Card(
                    child: ListTile(
                      title: Text(rowTitle(row)),
                      subtitle: Text(subtitle.join(' · ')),
                      onTap: () => edit(row),
                      trailing: widget.definition['noDelete'] == true
                          ? const Icon(Icons.edit_outlined)
                          : IconButton(
                              onPressed: () => remove(row),
                              tooltip: widget.resource == 'products'
                                  ? 'Ẩn sản phẩm'
                                  : 'Xóa',
                              icon: const Icon(Icons.delete_outline),
                            ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}

class AdminResourceEditor extends StatefulWidget {
  const AdminResourceEditor({
    super.key,
    required this.api,
    required this.resource,
    required this.definition,
    this.row,
  });
  final AdminApi api;
  final String resource;
  final Map definition;
  final Map? row;
  @override
  State<AdminResourceEditor> createState() => _AdminResourceEditorState();
}

class _AdminResourceEditorState extends State<AdminResourceEditor> {
  final form = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  final values = <String, dynamic>{}, dirty = <String>{};
  final references = <String, List<dynamic>>{};
  late final Map fields = widget.definition['fields'] as Map;
  late final Future<void> ready = initialize();
  bool busy = false;
  String? error;
  Future<void> initialize() async {
    final row = Map<dynamic, dynamic>.of(widget.row ?? {});
    if (widget.resource == 'products' && widget.row != null) {
      final variants = row['product_variants'] as List? ?? [];
      final standard = variants.where((v) => v['name'] == 'Tiêu chuẩn');
      if (standard.isNotEmpty) {
        row['stock'] = standard.first['stock'];
        row['sku'] = standard.first['sku'];
      }
      final images = row['product_images'] as List? ?? [];
      final primary = images.where((v) => v['is_primary'] == true);
      row['cover_url'] = primary.isNotEmpty ? primary.first['url'] : null;
    }
    for (final entry in fields.entries) {
      final key = entry.key as String, field = entry.value as Map;
      var value = row[key];
      if (widget.row == null && field['choices'] is List)
        value = (field['choices'] as List).first;
      if (field['type'] == 'boolean') value ??= true;
      values[key] = value;
      controllers[key] = TextEditingController(
        text: value is List ? value.join(', ') : value?.toString() ?? '',
      );
    }
    for (final field in fields.values.cast<Map>().where(
      (field) => field['type'] == 'reference',
    )) {
      final resource = field['reference'] as String;
      references[resource] ??= await widget.api.all(resource);
    }
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> upload(String key, bool digital) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final url = await widget.api.pickAndUpload(digital: digital);
      if (url != null && mounted)
        setState(() {
          controllers[key]!.text = url;
          values[key] = url;
          dirty.add(key);
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy || !(form.currentState?.validate() ?? false)) return;
    final data = <String, dynamic>{};
    for (final entry in fields.entries) {
      final key = entry.key as String, field = entry.value as Map;
      if (widget.row != null && !dirty.contains(key)) continue;
      final text = controllers[key]!.text.trim();
      if (widget.row == null && text.isEmpty && values[key] == null) continue;
      data[key] = switch (field['type']) {
        'boolean' => values[key] == true,
        'number' => text.isEmpty ? null : int.tryParse(text),
        'list' =>
          text.isEmpty
              ? <String>[]
              : text
                    .split(',')
                    .map((v) => v.trim())
                    .where((v) => v.isNotEmpty)
                    .toList(),
        'reference' => values[key],
        _ => text.isEmpty ? null : text,
      };
    }
    if (data.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        '/admin/manage/${widget.resource}${widget.row == null ? '' : '/${widget.row!['id']}'}',
        method: widget.row == null ? 'POST' : 'PATCH',
        body: data,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget fieldWidget(String key, Map field) {
    final label = field['label'] as String;
    final required = field['required'] == true;
    if (field['type'] == 'boolean')
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: values[key] == true,
        onChanged: busy
            ? null
            : (v) => setState(() {
                values[key] = v;
                dirty.add(key);
              }),
      );
    if (field['type'] == 'reference' || field['choices'] is List) {
      final items = field['type'] == 'reference'
          ? (references[field['reference']] ?? [])
                .map(
                  (row) => DropdownMenuItem<String>(
                    value: row['id'] as String,
                    child: Text(
                      rowTitle(row as Map),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList()
          : (field['choices'] as List)
                .map(
                  (value) => DropdownMenuItem<String>(
                    value: value as String,
                    child: Text(optionLabel(value)),
                  ),
                )
                .toList();
      final value = values[key] as String?;
      return DropdownButtonFormField<String>(
        initialValue: items.any((item) => item.value == value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: '$label${required ? ' *' : ''}'),
        items: items,
        onChanged: busy
            ? null
            : (v) {
                values[key] = v;
                controllers[key]!.text = v ?? '';
                dirty.add(key);
              },
        validator: (v) =>
            required && v == null ? 'Vui lòng chọn $label.' : null,
      );
    }
    if (field['type'] == 'image' || field['type'] == 'file')
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label${required ? ' *' : ''}'),
          if (field['type'] == 'image' &&
              controllers[key]!.text.startsWith('https://'))
            Image.network(
              controllers[key]!.text,
              height: 140,
              errorBuilder: (_, _, _) => const Text('Không tải được ảnh.'),
            ),
          if (field['type'] == 'file' && controllers[key]!.text.isNotEmpty)
            const Text('Đã có tệp đính kèm.'),
          TextButton.icon(
            onPressed: busy ? null : () => upload(key, field['type'] == 'file'),
            icon: const Icon(Icons.upload_file),
            label: Text(
              controllers[key]!.text.isEmpty ? 'Chọn tệp' : 'Thay tệp',
            ),
          ),
          if (field['type'] == 'image')
            TextFormField(
              controller: controllers[key],
              decoration: const InputDecoration(
                labelText: 'Hoặc nhập liên kết ảnh HTTPS',
              ),
              onChanged: (_) => dirty.add(key),
              validator: (v) => required && (v?.trim().isEmpty ?? true)
                  ? 'Vui lòng chọn ảnh.'
                  : null,
            ),
        ],
      );
    if (field['type'] == 'date')
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('$label${required ? ' *' : ''}'),
        subtitle: Text(
          controllers[key]!.text.isEmpty
              ? 'Chọn ngày'
              : controllers[key]!.text.split('T').first,
        ),
        trailing: const Icon(Icons.calendar_month),
        onTap: busy
            ? null
            : () async {
                final selected = await showDatePicker(
                  context: context,
                  initialDate:
                      DateTime.tryParse(controllers[key]!.text) ??
                      DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (selected != null && mounted)
                  setState(() {
                    controllers[key]!.text =
                        (key == 'end_date'
                                ? selected.add(
                                    const Duration(hours: 23, minutes: 59),
                                  )
                                : selected)
                            .toUtc()
                            .toIso8601String();
                    dirty.add(key);
                  });
              },
      );
    return TextFormField(
      controller: controllers[key],
      maxLines: field['type'] == 'long' ? 6 : 1,
      keyboardType: field['type'] == 'number'
          ? TextInputType.number
          : TextInputType.text,
      decoration: InputDecoration(labelText: '$label${required ? ' *' : ''}'),
      onChanged: (_) => dirty.add(key),
      validator: (v) {
        if (required && (v?.trim().isEmpty ?? true))
          return 'Vui lòng nhập $label.';
        if (field['type'] == 'number' &&
            (v?.isNotEmpty ?? false) &&
            int.tryParse(v!) == null)
          return 'Nhập số nguyên.';
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.row == null ? 'Thêm' : 'Sửa'} ${widget.definition['label']}',
        ),
      ),
      body: FutureBuilder<void>(
        future: ready,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError)
            return Center(child: Text(snapshot.error.toString()));
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Form(
                key: form,
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    if (widget.resource == 'reviews' && widget.row != null) ...[
                      Text(
                        '${widget.row!['rating']} sao · ${widget.row!['comment'] ?? ''}',
                      ),
                      const SizedBox(height: 16),
                    ],
                    for (final entry in fields.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: fieldWidget(
                          entry.key as String,
                          entry.value as Map,
                        ),
                      ),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                    FilledButton(
                      onPressed: busy ? null : save,
                      child: Text(busy ? 'Đang lưu…' : 'Lưu thay đổi'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
