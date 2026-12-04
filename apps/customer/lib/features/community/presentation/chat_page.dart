import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, this.support = false, this.api});
  final bool support;
  final CustomerApi? api;
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  CustomerApi? api;
  List<dynamic> messages = [];
  bool loading = true, busy = false;
  String? error;
  Timer? timer;
  String get historyPath => widget.support ? '/support' : '/chatbot/history';
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (api != null) return;
    api = widget.api ?? CustomerApi(CustomerScope.of(context));
    load();
    if (widget.support)
      timer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!busy && !loading) load(silent: true);
      });
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) setState(() => loading = true);
    try {
      final rows = await api!.request(historyPath) as List;
      if (mounted)
        setState(() {
          messages = rows;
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
    final text = input.text.trim();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api!.request(
        widget.support ? '/support' : '/chatbot/conversation',
        method: 'POST',
        body: {'message': text},
      );
      if (!mounted) return;
      if (input.text.trim() == text) input.clear();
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
      title: widget.support
          ? const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.headset_mic_outlined, size: 20),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Trung tâm hỗ trợ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          : const Text('Trợ lý LENLAB'),
      actions: [
        IconButton(
          onPressed: loading ? null : () => load(),
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        if (!widget.support)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('Tính nguyên liệu'),
                  onPressed: () =>
                      Navigator.pushNamed(context, '/material-estimate'),
                ),
                ActionChip(
                  label: const Text('Đặt theo mẫu'),
                  onPressed: () =>
                      Navigator.pushNamed(context, '/custom-orders'),
                ),
                ActionChip(
                  label: const Text('Nhắn nhân viên'),
                  onPressed: () =>
                      Navigator.pushNamed(context, '/live-support'),
                ),
              ],
            ),
          ),
        if (error != null)
          MaterialBanner(
            content: Text(error!),
            actions: [
              TextButton(onPressed: () => load(), child: const Text('Thử lại')),
            ],
          ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : messages.isEmpty
              ? Center(
                  child: Text(
                    widget.support
                        ? 'Gửi tin nhắn để được nhân viên hỗ trợ.'
                        : 'Hỏi về đan móc, sản phẩm hoặc cách đặt theo mẫu.',
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[i] as Map;
                    final mine = m['sender_type'] == 'user';
                    return Align(
                      alignment: mine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .82,
                        ),
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: mine ? P2.rose : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mine
                                  ? 'Bạn'
                                  : m['sender_type'] == 'admin'
                                  ? 'Nhân viên LENLAB'
                                  : 'Trợ lý LENLAB',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 5),
                            SelectableText(
                              (m['message'] ?? m['content'] ?? '').toString(),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    maxLength: 2000,
                    textInputAction: TextInputAction.send,
                    decoration: const InputDecoration(
                      hintText: 'Nhập tin nhắn…',
                      counterText: '',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(),
                    ),
                    onEditingComplete: () {},
                    onSubmitted: (_) => send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: busy ? null : send,
                  tooltip: 'Gửi',
                  icon: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class MaterialEstimatePage extends StatefulWidget {
  const MaterialEstimatePage({super.key});
  @override
  State<MaterialEstimatePage> createState() => _MaterialEstimatePageState();
}

class _MaterialEstimatePageState extends State<MaterialEstimatePage> {
  final type = TextEditingController(), size = TextEditingController();
  Map? result;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    type.dispose();
    size.dispose();
    super.dispose();
  }

  Future<void> estimate() async {
    if (busy) return;
    if (type.text.trim().isEmpty || size.text.trim().isEmpty) {
      setState(() => error = 'Nhập loại sản phẩm và kích thước cần làm.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      result = null;
    });
    try {
      final data = await CustomerApi(CustomerScope.of(context)).request(
        '/chatbot/material-estimate',
        method: 'POST',
        body: {'productType': type.text.trim(), 'size': size.text.trim()},
        authenticated: false,
      );
      if (mounted) setState(() => result = data as Map);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tính nguyên liệu')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: type,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Loại sản phẩm',
            hintText: 'Ví dụ: áo cardigan người lớn',
          ),
        ),
        TextField(
          controller: size,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Kích thước',
            hintText: 'Ví dụ: size M, vòng ngực 90 cm',
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : estimate,
          child: Text(busy ? 'Đang ước tính…' : 'Ước tính nguyên liệu'),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(error!, style: const TextStyle(color: Colors.red)),
          ),
        if (result != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Len: ${result!['yarnType']}'),
                  Text('Số cuộn dự kiến: ${result!['recommendedRolls']}'),
                  Text('Kim: ${result!['hookSize']}'),
                  Text(
                    'Thời gian dự kiến: ${result!['estimatedTimeHours']} giờ',
                  ),
                  const SizedBox(height: 12),
                  Text('${result!['advice']}'),
                  const SizedBox(height: 12),
                  const Text(
                    'Kết quả là ước tính; hãy đối chiếu mẫu và mật độ đan trước khi mua.',
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/products'),
                    child: const Text('Xem nguyên liệu'),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
