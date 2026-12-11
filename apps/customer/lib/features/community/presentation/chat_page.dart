import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';
import 'chat_product_cards.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, this.support = false, this.api});
  final bool support;
  final CustomerApi? api;
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final latestMessage = GlobalKey();
  int scrollGeneration = 0;
  bool hasHistory = false, hasNewMessages = false;
  int loadGeneration = 0;
  CustomerApi? api;
  List<dynamic> messages = [];
  bool loading = true, busy = false;
  bool loadingOlder = false;
  String? nextCursor;
  String? error;
  Timer? timer;
  String get historyPath =>
      widget.support ? '/support' : '/chatbot/history?page=true';
  @override
  void initState() {
    super.initState();
    input.addListener(composerChanged);
    scroll.addListener(scrolled);
  }

  void composerChanged() {
    if (mounted) setState(() {});
  }

  bool get nearBottom => scroll.hasClients && scroll.position.extentAfter < 80;
  void scrolled() {
    if (hasNewMessages && nearBottom && mounted)
      setState(() => hasNewMessages = false);
  }

  void showLatest({bool animate = true}) {
    final request = ++scrollGeneration;
    final revision = loadGeneration;
    // A lazy list estimates its extent until variable-height rows are laid out.
    // Reach the actual final row, then align it instead of trusting that estimate.
    void reachEnd(int attempt) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            request != scrollGeneration ||
            revision != loadGeneration ||
            !scroll.hasClients)
          return;
        final last = latestMessage.currentContext;
        if (last != null) {
          if (hasNewMessages) setState(() => hasNewMessages = false);
          if (animate && !MediaQuery.disableAnimationsOf(context)) {
            unawaited(
              scroll.animateTo(
                scroll.position.maxScrollExtent,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              ),
            );
          } else {
            scroll.jumpTo(scroll.position.maxScrollExtent);
          }
        } else if (attempt <= messages.length) {
          scroll.jumpTo(scroll.position.maxScrollExtent);
          reachEnd(attempt + 1);
          WidgetsBinding.instance.scheduleFrame();
        }
      });
    }

    reachEnd(0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (api != null) return;
    api = widget.api ?? CustomerApi(CustomerScope.of(context));
    load();
    if (widget.support)
      timer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!busy && !loading && ModalRoute.of(context)?.isCurrent == true)
          load(silent: true);
      });
  }

  Future<void> load({bool silent = false, bool forceBottom = false}) async {
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final revision = ++loadGeneration;
    bool current() =>
        mounted && revision == loadGeneration && store.isCurrentSession(actor);
    if (!silent) setState(() => loading = true);
    try {
      final data = await api!.request(historyPath);
      final rows = data is Map ? data['messages'] as List : data as List;
      if (current()) {
        final first = !hasHistory;
        final follow = first || forceBottom || messages.isEmpty || nearBottom;
        final changed =
            rows.length != messages.length ||
            (rows.isNotEmpty &&
                rows.last.toString() != messages.lastOrNull.toString());
        setState(() {
          messages = rows;
          nextCursor = data is Map ? data['nextCursor'] as String? : null;
          hasHistory = true;
          if (changed && !follow) hasNewMessages = true;
          error = null;
        });
        if (follow) showLatest(animate: !first);
      }
    } catch (e) {
      if (current()) setState(() => error = e.toString());
    } finally {
      if (current()) setState(() => loading = false);
    }
  }

  Future<void> loadOlder() async {
    if (loadingOlder || loading || busy || nextCursor == null) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final revision = ++loadGeneration;
    final oldExtent = scroll.hasClients ? scroll.position.maxScrollExtent : 0.0;
    final oldOffset = scroll.hasClients ? scroll.offset : 0.0;
    setState(() => loadingOlder = true);
    try {
      final data = await api!.request(
        '$historyPath&before=${Uri.encodeQueryComponent(nextCursor!)}',
      ) as Map;
      if (!mounted ||
          revision != loadGeneration ||
          !store.isCurrentSession(actor))
        return;
      final ids = messages.map((row) => row['id']).toSet();
      setState(() {
        messages = [
          ...(data['messages'] as List).where(
            (row) => !ids.contains(row['id']),
          ),
          ...messages,
        ];
        nextCursor = data['nextCursor'] as String?;
        error = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && revision == loadGeneration && scroll.hasClients) {
          scroll.jumpTo(
            (oldOffset + scroll.position.maxScrollExtent - oldExtent).clamp(
              0.0,
              scroll.position.maxScrollExtent,
            ),
          );
        }
      });
    } catch (e) {
      if (mounted &&
          revision == loadGeneration &&
          store.isCurrentSession(actor)) {
        setState(() => error = e.toString());
      }
    } finally {
      if (mounted) setState(() => loadingOlder = false);
    }
  }

  Future<void> send() async {
    if (busy || loading || loadingOlder || input.text.trim().isEmpty) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    loadGeneration++;
    final text = input.text.trim();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final response = await api!.request(
        widget.support ? '/support' : '/chatbot/conversation',
        method: 'POST',
        body: {'message': text},
      );
      if (!mounted || !store.isCurrentSession(actor)) return;
      if (input.text.trim() == text) input.clear();
      if (!widget.support && response is Map && response['messages'] is List) {
        setState(() {
          messages = [...messages, ...response['messages'] as List];
          hasHistory = true;
        });
        showLatest();
      } else {
        // Compatibility with older deployed backends and the separate staff inbox.
        await load(silent: true, forceBottom: true);
      }
    } catch (e) {
      if (mounted && store.isCurrentSession(actor))
        setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    loadGeneration++;
    input.removeListener(composerChanged);
    input.dispose();
    scroll.dispose();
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
          onPressed: loading || loadingOlder || busy ? null : () => load(),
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
                  label: const Text('Trung tâm hỗ trợ'),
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
              TextButton(
                onPressed: busy ? null : () => load(),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        if (loading && hasHistory) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: loading && !hasHistory
                    ? const Center(child: CircularProgressIndicator())
                    : messages.isEmpty
                    ? Center(
                        child: Text(
                          widget.support
                              ? 'Gửi tin nhắn để được nhân viên hỗ trợ.'
                              : 'Hỏi về đan móc, sản phẩm hoặc cách mua hàng tại LENLAB.',
                        ),
                      )
                    : ListView.builder(
                        key: const ValueKey('customer-chat-messages'),
                        controller: scroll,
                        padding: const EdgeInsets.all(16),
                        itemCount:
                            messages.length + (nextCursor != null ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (nextCursor != null) {
                            if (i == 0)
                              return Center(
                                child: TextButton.icon(
                                  onPressed: loadingOlder || busy
                                      ? null
                                      : loadOlder,
                                  icon: loadingOlder
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.history, size: 18),
                                  label: const Text('Xem tin cũ'),
                                ),
                              );
                            i--;
                          }
                          final m = messages[i] as Map;
                          final mine = m['sender_type'] == 'user';
                          return Align(
                            key: i == messages.length - 1
                                ? latestMessage
                                : ValueKey(m['id'] ?? i),
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * .82,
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
                                    (m['message'] ?? m['content'] ?? '')
                                        .toString(),
                                  ),
                                  if (!widget.support &&
                                      !mine &&
                                      m['products'] is List)
                                    ChatProductCards(
                                      rows: m['products'] as List,
                                    ),
                                  if (chatMessageTime(m['created_at'])
                                      case final String time) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      time,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        height: 1.4,
                                        color: P2.brown,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (hasNewMessages)
                Positioned(
                  right: 12,
                  bottom: 8,
                  child: FilledButton.icon(
                    onPressed: showLatest,
                    icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    label: const Text('Tin nhắn mới'),
                  ),
                ),
            ],
          ),
        ),
        if (busy && !widget.support)
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 4),
            child: Semantics(
              liveRegion: true,
              child: const Text(
                'Trợ lý đang trả lời…',
                style: TextStyle(fontSize: 12),
              ),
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
                  onPressed:
                      busy ||
                          loading ||
                          loadingOlder ||
                          input.text.trim().isEmpty
                      ? null
                      : send,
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

String? chatMessageTime(Object? raw) {
  if (raw is! String) return null;
  final date = DateTime.tryParse(raw);
  if (date == null) return null;
  final vn = date.toUtc().add(const Duration(hours: 7));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(vn.hour)}:${two(vn.minute)} · ${two(vn.day)}/${two(vn.month)}/${vn.year}';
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
