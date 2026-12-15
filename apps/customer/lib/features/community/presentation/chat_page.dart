import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../shared/data/customer_api.dart';
import 'chat_product_cards.dart';
import '../data/support_notifications.dart';

enum _ChatFailure { history, older, send }

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, this.support = false, this.api, this.orderCode});
  final String? orderCode;
  final bool support;
  final CustomerApi? api;
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final latestMessage = GlobalKey();
  final historyCenter = const ValueKey('chat-history-center');
  int scrollGeneration = 0;
  bool hasHistory = false, hasNewMessages = false;
  int loadGeneration = 0;
  CustomerApi? api;
  List<dynamic> messages = [];
  bool loading = true, busy = false;
  bool loadingOlder = false;
  int olderCount = 0;
  String? nextCursor;
  String? error;
  _ChatFailure? failedAction;
  bool get awaitingReply => busy && !widget.support && pendingText != null;
  String? pendingText, pendingRequestId;
  CustomerSessionStamp? pendingActor;
  Timer? timer;
  String get historyPath =>
      widget.support ? '/support' : '/chatbot/history?page=true';
  @override
  void initState() {
    super.initState();
    final code = widget.orderCode?.trim();
    if (widget.support && code != null && code.isNotEmpty) {
      input.text = 'Mình cần hỗ trợ đơn $code. ';
      input.selection = TextSelection.collapsed(offset: input.text.length);
    }
    input.addListener(composerChanged);
    scroll.addListener(scrolled);
  }

  void composerChanged() {
    if (mounted) setState(() {});
  }

  bool get nearBottom => scroll.hasClients && scroll.position.extentAfter < 80;
  void scrolled() {
    if (hasNewMessages && nearBottom && mounted) {
      setState(() => hasNewMessages = false);
    }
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
            !scroll.hasClients) {
          return;
        }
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
    if (widget.support) {
      timer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!busy && !loading && ModalRoute.of(context)?.isCurrent == true) {
          load(silent: true);
        }
      });
    }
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
          olderCount = 0;
          nextCursor = data is Map ? data['nextCursor'] as String? : null;
          hasHistory = true;
          if (changed && !follow) hasNewMessages = true;
          if (!silent || failedAction == _ChatFailure.history) {
            error = null;
            failedAction = null;
          }
        });
        if (follow) showLatest(animate: !first);
        if (mounted &&
            widget.support &&
            ModalRoute.of(context)?.isCurrent == true &&
            (WidgetsBinding.instance.lifecycleState == null ||
                WidgetsBinding.instance.lifecycleState ==
                    AppLifecycleState.resumed)) {
          unawaited(
            SupportNotificationScope.maybeOf(context)
                    ?.read(rows)
                    .catchError((Object _) {}) ??
                Future<void>.value(),
          );
        }
      }
    } catch (e) {
      if (current() && (!silent || error == null)) {
        setState(() {
          error = e.toString();
          failedAction = _ChatFailure.history;
        });
      }
    } finally {
      if (current()) setState(() => loading = false);
    }
  }

  Future<void> loadOlder() async {
    if (loadingOlder || loading || busy || nextCursor == null) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final revision = ++loadGeneration;
    setState(() => loadingOlder = true);
    try {
      final data = await api!.request(
        '$historyPath&before=${Uri.encodeQueryComponent(nextCursor!)}',
      ) as Map;
      if (!mounted ||
          revision != loadGeneration ||
          !store.isCurrentSession(actor)) {
        return;
      }
      final ids = messages.map((row) => row['id']).toSet();
      final older = (data['messages'] as List)
          .where((row) => !ids.contains(row['id']))
          .toList();
      setState(() {
        messages = [...older, ...messages];
        olderCount += older.length;
        nextCursor = data['nextCursor'] as String?;
        error = null;
        failedAction = null;
      });
    } catch (e) {
      if (mounted &&
          revision == loadGeneration &&
          store.isCurrentSession(actor)) {
        setState(() {
          error = e.toString();
          failedAction = _ChatFailure.older;
        });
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
    if (!widget.support &&
        (pendingText != text ||
            pendingActor == null ||
            !store.isCurrentSession(pendingActor!) ||
            pendingRequestId == null)) {
      final random = Random.secure();
      final bytes = List<int>.generate(16, (_) => random.nextInt(256));
      bytes[6] = (bytes[6] & 15) | 64;
      bytes[8] = (bytes[8] & 63) | 128;
      final hex = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
      pendingRequestId =
          '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
      pendingText = text;
      pendingActor = actor;
    }
    setState(() {
      busy = true;
      error = null;
      failedAction = null;
    });
    if (!widget.support) {
      input.clear();
      showLatest();
    }
    try {
      final response = await api!.request(
        widget.support ? '/support' : '/chatbot/conversation',
        method: 'POST',
        body: {
          'message': text,
          if (!widget.support) 'requestId': pendingRequestId,
        },
      );
      if (!mounted || !store.isCurrentSession(actor)) return;
      pendingRequestId = null;
      pendingText = null;
      pendingActor = null;
      if (widget.support && input.text.trim() == text) input.clear();
      if (!widget.support && response is Map && response['messages'] is List) {
        setState(() {
          final ids = messages.map((row) => row['id']).toSet();
          messages = [
            ...messages,
            ...(response['messages'] as List).where(
              (row) => row['id'] == null || ids.add(row['id']),
            ),
          ];
          hasHistory = true;
        });
        showLatest();
      } else {
        // Compatibility with older deployed backends and the separate staff inbox.
        await load(silent: true, forceBottom: true);
      }
    } catch (e) {
      if (mounted && store.isCurrentSession(actor)) {
        setState(() {
          error = e.toString();
          failedAction = _ChatFailure.send;
          if (!widget.support && input.text.isEmpty) {
            input.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> retryError() => switch (failedAction) {
    _ChatFailure.send => send(),
    _ChatFailure.older => loadOlder(),
    _ => load(),
  };

  Widget messageRow(BuildContext context, int i) {
    final pending = i == messages.length;
    final m = pending
        ? {'sender_type': 'user', 'content': pendingText}
        : messages[i] as Map;
    final mine = m['sender_type'] == 'user';
    return Align(
      key: !awaitingReply && i == messages.length - 1
          ? latestMessage
          : ValueKey('chat-message-${m['id'] ?? i}'),
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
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
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 5),
            SelectableText((m['message'] ?? m['content'] ?? '').toString()),
            if (!widget.support && !mine && m['products'] is List)
              ChatProductCards(rows: m['products'] as List),
            if (chatMessageTime(m['created_at']) case final String time) ...[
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
          Semantics(
            liveRegion: true,
            child: MaterialBanner(
              backgroundColor: Theme.of(context).colorScheme.errorContainer,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              leadingPadding: const EdgeInsets.only(right: 10),
              leading: Icon(
                Icons.error_outline_rounded,
                color: Theme.of(context).colorScheme.onErrorContainer,
                size: 22,
              ),
              content: Text(chatErrorMessage(error!)),
              contentTextStyle: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
              actions: [
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context)
                        .colorScheme
                        .onErrorContainer,
                    textStyle: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed:
                      busy ||
                          loading ||
                          loadingOlder ||
                          (failedAction == _ChatFailure.send &&
                              input.text.trim().isEmpty)
                      ? null
                      : retryError,
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        if (loading && hasHistory) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: loading && !hasHistory
                    ? const Center(child: CircularProgressIndicator())
                    : messages.isEmpty && !awaitingReply
                    ? Center(
                        child: Text(
                          widget.support
                              ? 'Gửi tin nhắn để được nhân viên hỗ trợ.'
                              : 'Hỏi về đan móc, sản phẩm hoặc cách mua hàng tại LENLAB.',
                        ),
                      )
                    : CustomScrollView(
                        key: const ValueKey('customer-chat-messages'),
                        controller: scroll,
                        center: historyCenter,
                        slivers: [
                          if (nextCursor != null)
                            SliverToBoxAdapter(
                              child: Center(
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
                              ),
                            ),
                          // Earlier rows grow upwards from a stable center, without estimated-extent corrections.
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, i) =>
                                    messageRow(context, olderCount - i - 1),
                                childCount: olderCount,
                              ),
                            ),
                          ),
                          SliverPadding(
                            key: historyCenter,
                            padding: const EdgeInsets.all(16),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, i) {
                                  final index = olderCount + i;
                                  if (index > messages.length) {
                                    return _TypingBubble(key: latestMessage);
                                  }
                                  return messageRow(context, index);
                                },
                                childCount:
                                    messages.length -
                                    olderCount +
                                    (awaitingReply ? 2 : 0),
                              ),
                            ),
                          ),
                        ],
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
                  icon: busy && widget.support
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

class _TypingBubble extends StatelessWidget {
  const _TypingBubble({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TypingDots(),
            SizedBox(width: 10),
            Flexible(
              child: Text(
                'Trợ lý đang trả lời…',
                style: TextStyle(
                  color: P2.brown,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      animation.stop();
    } else if (!animation.isAnimating) {
      animation.repeat();
    }
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < 3; i++)
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: P2.brown.withValues(
                alpha: animation.isAnimating
                    ? .65 + .35 * cos(2 * pi * (animation.value - i / 3))
                    : .8,
              ),
            ),
          ),
      ],
    ),
  );
}

// Older deployed APIs may still expose their provider name in errors.
String chatErrorMessage(String message) =>
    message.toLowerCase().contains('gemini')
    ? 'Trợ lý LENLAB tạm thời chưa thể trả lời. Bạn thử lại hoặc chọn Trung tâm hỗ trợ nhé.'
    : message;

String? chatMessageTime(Object? raw) {
  if (raw is! String) return null;
  final date = DateTime.tryParse(raw);
  if (date == null) return null;
  final vn = date.toUtc().add(const Duration(hours: 7));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(vn.hour)}:${two(vn.minute)} · ${two(vn.day)}/${two(vn.month)}/${vn.year}';
}
