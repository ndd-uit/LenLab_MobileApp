import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';
import '../../../shared/data/local_image_validation.dart';

class CustomOrdersPage extends StatefulWidget {
  const CustomOrdersPage({super.key});
  @override
  State<CustomOrdersPage> createState() => _CustomOrdersPageState();
}

class _CustomOrdersPageState extends State<CustomOrdersPage> {
  Future<dynamic>? request;
  CustomerApi? api;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    api ??= CustomerApi(CustomerScope.of(context));
    request ??= api!.request('/custom-orders');
  }

  void reload() => setState(() {
    request = api!.request('/custom-orders');
  });
  Future<void> create() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CustomRequestEditor()),
    );
    if (saved == true && mounted) reload();
  }

  Future<void> respond(Map row, bool accept) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(accept ? 'Đồng ý báo giá?' : 'Từ chối yêu cầu?'),
        content: Text(
          accept
              ? 'Giá báo: ${money(row['price'] as num)}. Đồng ý báo giá chưa phải xác nhận đã thanh toán.'
              : 'Yêu cầu này sẽ được đánh dấu từ chối.',
        ),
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
      await api!.request(
        '/custom-orders/${row['id']}/${accept ? 'accept' : 'reject'}',
        method: 'POST',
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
      title: const Text('Đặt theo mẫu'),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: create,
      icon: const Icon(Icons.add),
      label: const Text('Gửi yêu cầu'),
    ),
    body: FutureBuilder<dynamic>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(snapshot.error.toString()),
                TextButton(onPressed: reload, child: const Text('Thử lại')),
              ],
            ),
          );
        final rows = snapshot.data as List;
        if (rows.isEmpty)
          return const Center(
            child: Text('Chưa có yêu cầu. Bấm “Gửi yêu cầu” để đặt theo mẫu.'),
          );
        return RefreshIndicator(
          onRefresh: () async {
            reload();
            await request;
          },
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index] as Map;
              final state = row['state'];
              final label = switch (state) {
                'quoted' => 'Đã báo giá',
                'accepted' => 'Đã đồng ý báo giá',
                'in_progress' => 'Đang thực hiện',
                'completed' => 'Đã hoàn thành',
                'rejected' => 'Đã từ chối',
                _ => 'Chờ báo giá',
              };
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['title'].toString(),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(label),
                      const SizedBox(height: 8),
                      Text(row['description'].toString()),
                      if (row['image'] is String &&
                          (row['image'] as String).startsWith('https://'))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Image.network(
                            row['image'] as String,
                            height: 180,
                            errorBuilder: (_, _, _) =>
                                const Text('Không tải được ảnh mẫu.'),
                          ),
                        ),
                      if ((row['price'] as num? ?? 0) > 0)
                        Text('Giá báo: ${money(row['price'] as num)}'),
                      if (row['customer_note'] != null)
                        Text(row['customer_note'].toString()),
                      if (state == 'quoted')
                        Wrap(
                          spacing: 10,
                          children: [
                            FilledButton(
                              onPressed: () => respond(row, true),
                              child: const Text('Đồng ý báo giá'),
                            ),
                            TextButton(
                              onPressed: () => respond(row, false),
                              child: const Text('Từ chối'),
                            ),
                          ],
                        ),
                      if (state == 'waiting')
                        TextButton(
                          onPressed: () => respond(row, false),
                          child: const Text('Hủy yêu cầu'),
                        ),
                      TextButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, '/live-support'),
                        child: const Text('Trao đổi với nhân viên'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    ),
  );
}

class CustomRequestEditor extends StatefulWidget {
  const CustomRequestEditor({super.key});
  @override
  State<CustomRequestEditor> createState() => _CustomRequestEditorState();
}

class _CustomRequestEditorState extends State<CustomRequestEditor> {
  final title = TextEditingController(), description = TextEditingController();
  Uint8List? image;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1800,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await validatedLocalImage(await file.readAsBytes());
      if (mounted) setState(() => image = bytes);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> submit() async {
    if (busy) return;
    if (title.text.trim().isEmpty || description.text.trim().isEmpty) {
      setState(() => error = 'Nhập tên sản phẩm và mô tả mong muốn.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = CustomerApi(CustomerScope.of(context));
      final path = image == null
          ? null
          : await api.upload(
              image!,
              'custom',
              mime: image![0] == 137 ? 'image/png' : 'image/jpeg',
            );
      await api.request(
        '/custom-orders',
        method: 'POST',
        body: {
          'title': title.text.trim(),
          'description': description.text.trim(),
          if (path != null) 'image': path,
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Yêu cầu thiết kế riêng')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: title,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Tên sản phẩm mong muốn',
            ),
          ),
          TextField(
            controller: description,
            minLines: 4,
            maxLines: 8,
            maxLength: 4000,
            decoration: const InputDecoration(
              labelText: 'Mô tả, kích thước, màu sắc, thời gian cần nhận',
            ),
          ),
          if (image != null) Image.memory(image!, height: 180),
          TextButton.icon(
            onPressed: busy ? null : pick,
            icon: const Icon(Icons.add_photo_alternate),
            label: const Text('Chọn ảnh mẫu'),
          ),
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
          FilledButton(
            onPressed: busy ? null : submit,
            child: Text(busy ? 'Đang gửi…' : 'Gửi yêu cầu báo giá'),
          ),
        ],
      ),
    ),
  );
}
