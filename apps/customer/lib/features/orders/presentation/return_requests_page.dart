import 'package:flutter/material.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class ReturnRequestsPage extends StatefulWidget {
  const ReturnRequestsPage({super.key, this.orderId});
  final String? orderId;
  @override
  State<ReturnRequestsPage> createState() => _ReturnRequestsPageState();
}

class _ReturnRequestsPageState extends State<ReturnRequestsPage> {
  CustomerApi? api;
  Future<dynamic>? request;
  final reason = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    api ??= CustomerApi(CustomerScope.of(context));
    request ??= api!.request('/returns');
  }

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  void reload() => setState(() {
    request = api!.request('/returns');
  });
  Future<void> submit() async {
    if (busy || reason.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api!.request(
        '/returns',
        method: 'POST',
        body: {'orderId': widget.orderId, 'reason': reason.text.trim()},
      );
      if (mounted) {
        reason.clear();
        reload();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã gửi yêu cầu. Nhân viên sẽ xem xét và phản hồi.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Yêu cầu đổi/trả'),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.orderId != null) ...[
          const Text(
            'Mô tả sản phẩm cần đổi/trả và lý do để nhân viên xem xét.',
          ),
          TextField(
            controller: reason,
            minLines: 3,
            maxLines: 6,
            maxLength: 4000,
            decoration: const InputDecoration(
              labelText: 'Lý do và mong muốn đổi/trả',
            ),
          ),
          FilledButton(
            onPressed: busy ? null : submit,
            child: Text(busy ? 'Đang gửi…' : 'Gửi yêu cầu'),
          ),
        ],
        if (error != null)
          Text(error!, style: const TextStyle(color: Colors.red)),
        FutureBuilder<dynamic>(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return TextButton(
                onPressed: reload,
                child: Text('${snapshot.error}\nThử lại'),
              );
            final rows = snapshot.data as List;
            if (rows.isEmpty)
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Chưa có yêu cầu đổi/trả. Bạn có thể gửi từ chi tiết đơn đã giao.',
                ),
              );
            return Column(
              children: [
                for (final row in rows)
                  Card(
                    child: ListTile(
                      title: Text(
                        'Đơn ${row['orders']?['display_code'] ?? row['orders']?['order_code'] ?? ''} · ${switch (row['status']) {
                          'reviewing' => 'Đang xem xét',
                          'accepted' => 'Đã chấp nhận',
                          'rejected' => 'Đã từ chối',
                          'completed' => 'Đã hoàn thành',
                          _ => 'Chờ xem xét',
                        }}',
                      ),
                      subtitle: Text(
                        '${row['reason']}\n${row['admin_note'] ?? ''}',
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
