import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../data/admin_api.dart';

class OperationsPage extends StatefulWidget {
  const OperationsPage({super.key, required this.api, required this.kind});
  final AdminApi api;
  final String kind;
  @override
  State<OperationsPage> createState() => _OperationsPageState();
}

class _OperationsPageState extends State<OperationsPage> {
  late Future<dynamic> request = load();
  String search = '';
  Future<dynamic> load() => widget.api.request(
    widget.kind == 'customs'
        ? '/admin/manage/customs'
        : '/admin/${widget.kind}',
  );
  void reload() => setState(() { request = load(); });
  Future<void> action(Future<dynamic> Function() operation) async {
    try {
      await operation();
      if (mounted) reload();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> quote(Map row) async {
    final price = TextEditingController(text: (row['price'] ?? 0).toString()),
        note = TextEditingController(
          text: row['customer_note'] as String? ?? '',
        );
    final result = await showDialog<Map>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gửi báo giá cho khách'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Giá báo (đồng)'),
              ),
              TextField(
                controller: note,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú và thời gian dự kiến',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(price.text);
              if (value == null || value < 1) return;
              Navigator.pop(context, {
                'price': value,
                'note': note.text.trim(),
              });
            },
            child: const Text('Gửi báo giá'),
          ),
        ],
      ),
    );
    price.dispose();
    note.dispose();
    if (result != null)
      await action(
        () => widget.api.request(
          '/custom-orders/${row['id']}/quote',
          method: 'PATCH',
          body: result,
        ),
      );
  }

  Widget custom(Map row) {
    final state = row['state'] as String;
    final label = switch (state) {
      'quoted' => 'Đã báo giá',
      'accepted' => 'Khách đã đồng ý',
      'in_progress' => 'Đang làm',
      'completed' => 'Đã hoàn thành',
      'rejected' => 'Đã từ chối',
      _ => 'Chờ báo giá',
    };
    final user = row['users'] is Map ? row['users'] as Map : const {};
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${row['title']} · $label',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('${user['full_name'] ?? ''} · ${user['email'] ?? ''}'),
            const SizedBox(height: 8),
            Text('${row['description']}'),
            if (row['image'] is String &&
                (row['image'] as String).startsWith('https://'))
              Image.network(
                row['image'] as String,
                height: 180,
                errorBuilder: (_, _, _) =>
                    const Text('Không tải được ảnh mẫu.'),
              ),
            Text('Giá báo: ${money(row['price'] as num? ?? 0)}'),
            if (row['customer_note'] != null)
              Text(row['customer_note'].toString()),
            Wrap(
              spacing: 8,
              children: [
                if (['waiting', 'quoted'].contains(state))
                  FilledButton(
                    onPressed: () => quote(row),
                    child: const Text('Báo giá'),
                  ),
                if (['accepted', 'in_progress'].contains(state))
                  FilledButton(
                    onPressed: () => action(
                      () => widget.api.request(
                        '/admin/manage/customs/${row['id']}/progress',
                        method: 'PATCH',
                        body: {
                          'state': state == 'accepted'
                              ? 'in_progress'
                              : 'completed',
                        },
                      ),
                    ),
                    child: Text(
                      state == 'accepted' ? 'Bắt đầu thực hiện' : 'Hoàn thành',
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => AdminSupportPage(
                        api: widget.api,
                        user: Map.of(user)..['id'] = row['user_id'],
                      ),
                    ),
                  ),
                  child: const Text('Trao đổi với khách'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget order(Map row) {
    final state = row['status'];
    final next = switch (state) {
      'pending' || 'confirmed' => 'processing',
      'processing' => 'shipping',
      'shipping' => 'delivered',
      _ => null,
    };
    final nextLabel = switch (next) {
      'processing' => 'Tiếp nhận đơn',
      'shipping' => 'Bắt đầu giao hàng',
      'delivered' => 'Đã giao hàng',
      _ => '',
    };
    return Card(
      child: ExpansionTile(
        title: Text(
          '${row['order_code']} · ${money(row['total_amount'] as num)}',
        ),
        subtitle: Text(
          '${row['recipient_name'] ?? ''} · ${row['phone'] ?? ''}\n${orderStateLabel(state)}',
        ),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Địa chỉ: ${row['address'] ?? ''}'),
          Text('Ghi chú: ${row['note'] ?? ''}'),
          Text('Trạng thái thanh toán: ${row['payment_status']}'),
          for (final item in row['order_items'] as List? ?? [])
            Text(
              '${item['products']?['name'] ?? 'Sản phẩm'} · ${item['variant']} × ${item['quantity']} · ${money(item['unit_price'] as num)}',
            ),
          if (next != null && (row['payment_method'] != 'bankTransfer' || row['payment_status'] == 'confirmed'))
            FilledButton(
              onPressed: () => action(
                () => widget.api.request(
                  '/admin/orders/${row['id']}/status',
                  method: 'PATCH',
                  body: {'status': next},
                ),
              ),
              child: Text(nextLabel),
            ),
        ],
      ),
    );
  }

  Widget user(Map row) => Card(
    child: ListTile(
      isThreeLine: true,
      title: Text('${row['full_name']}'),
      subtitle: Text(
        '${row['email']}\n${row['phone'] ?? ''} · ${row['status'] == 'active' ? 'Hoạt động' : 'Đã khóa'}',
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (value) {
          if (value == 'toggle') {
            action(
              () => widget.api.request(
                '/admin/users/${row['id']}/status',
                method: 'PATCH',
                body: {
                  'status': row['status'] == 'active' ? 'inactive' : 'active',
                },
              ),
            );
          } else
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => AdminSupportPage(
                  api: widget.api,
                  user: row,
                  history: value == 'history',
                  orders: value == 'orders',
                ),
              ),
            );
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'support', child: Text('Nhắn khách hàng')),
          const PopupMenuItem(value: 'history', child: Text('Lịch sử chatbot')),
          const PopupMenuItem(value: 'orders', child: Text('Lịch sử mua hàng')),
          if (row['role'] == 'customer')
            PopupMenuItem(
              value: 'toggle',
              child: Text(
                row['status'] == 'active'
                    ? 'Khóa tài khoản'
                    : 'Mở khóa tài khoản',
              ),
            ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.kind == 'orders'
            ? 'Đơn hàng'
            : widget.kind == 'customs'
            ? 'Yêu cầu custom'
            : 'Khách hàng và hỗ trợ',
      ),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Tìm kiếm',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) =>
                setState(() => search = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: FutureBuilder<dynamic>(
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
              final rows = (snapshot.data as List)
                  .where(
                    (row) =>
                        '${row['order_code'] ?? ''} ${row['title'] ?? ''} ${row['recipient_name'] ?? ''} ${row['full_name'] ?? ''} ${row['email'] ?? ''}'
                            .toLowerCase()
                            .contains(search),
                  )
                  .toList();
              if (rows.isEmpty)
                return const Center(child: Text('Chưa có dữ liệu phù hợp.'));
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                itemBuilder: (context, index) => widget.kind == 'orders'
                    ? order(rows[index] as Map)
                    : widget.kind == 'customs'
                    ? custom(rows[index] as Map)
                    : user(rows[index] as Map),
              );
            },
          ),
        ),
      ],
    ),
  );
}

String orderStateLabel(dynamic value) => switch (value) {
  'pending' => 'Chờ xác nhận',
  'confirmed' || 'processing' => 'Đang xử lý',
  'shipping' => 'Đang giao',
  'delivered' || 'completed' => 'Đã giao',
  'cancelled' => 'Đã hủy',
  _ => value.toString(),
};

class AdminSupportPage extends StatefulWidget {
  const AdminSupportPage({
    super.key,
    required this.api,
    required this.user,
    this.history = false,
    this.orders = false,
  });
  final AdminApi api;
  final Map user;
  final bool history, orders;
  @override
  State<AdminSupportPage> createState() => _AdminSupportPageState();
}

class _AdminSupportPageState extends State<AdminSupportPage> {
  final input = TextEditingController();
  List<dynamic> rows = [];
  bool loading = true, busy = false;
  String? error;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
    if (!widget.history && !widget.orders)
      timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!busy && !loading) load(silent: true);
      });
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) setState(() => loading = true);
    final id = widget.user['id'];
    try {
      final data = await widget.api.request(
        widget.orders
            ? '/admin/users/$id/orders'
            : widget.history
            ? '/admin/users/$id/chat-history'
            : '/admin/manage/support/$id',
      );
      if (mounted)
        setState(() {
          rows = data as List;
          error = null;
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> send() async {
    if (busy || input.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      await widget.api.request(
        '/admin/manage/support/${widget.user['id']}',
        method: 'POST',
        body: {'message': input.text.trim()},
      );
      if (!mounted) return;
      input.clear();
      await load(silent: true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${widget.orders
            ? 'Đơn hàng'
            : widget.history
            ? 'Chatbot'
            : 'Hỗ trợ'} · ${widget.user['full_name'] ?? 'Khách hàng'}',
      ),
      actions: [
        IconButton(
          onPressed: () => load(),
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(error!, style: const TextStyle(color: Colors.red)),
          ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : rows.isEmpty
              ? const Center(child: Text('Chưa có dữ liệu.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index] as Map;
                    if (widget.orders)
                      return Card(
                        child: ListTile(
                          title: Text(
                            '${row['order_code']} · ${money(row['total_amount'] as num)}',
                          ),
                          subtitle: Text(orderStateLabel(row['status'])),
                        ),
                      );
                    return Align(
                      alignment: row['sender_type'] == 'admin'
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row['sender_type'] == 'admin'
                                    ? 'Nhân viên'
                                    : row['sender_type'] == 'bot'
                                    ? 'Trợ lý'
                                    : 'Khách hàng',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SelectableText(
                                '${row['message'] ?? row['content']}',
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (!widget.history && !widget.orders)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      maxLength: 4000,
                      decoration: const InputDecoration(
                        labelText: 'Trả lời khách hàng',
                      ),
                      onSubmitted: (_) => send(),
                    ),
                  ),
                  IconButton(
                    onPressed: busy ? null : send,
                    tooltip: 'Gửi',
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
