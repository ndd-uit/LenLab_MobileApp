import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/admin_conversations_source.dart';
import '../../data/api_admin_conversations_source.dart';
import 'conversation_styles.dart';

class SelectedConversation extends StatefulWidget {
  const SelectedConversation({
    super.key,
    required this.conversation,
    this.live,
    this.onRefreshInbox,
  });
  final AdminConversation? conversation;
  final LiveAdminConversationsSource? live;
  final VoidCallback? onRefreshInbox;

  @override
  State<SelectedConversation> createState() => _SelectedConversationState();
}

class _SelectedConversationState extends State<SelectedConversation> {
  final _reply = TextEditingController();
  List<AdminConversationMessage>? _messages;
  Timer? _historyTimer;
  int _messageRevision = 0;
  bool _fetching = false;
  bool _loading = false;
  bool _sending = false;
  bool _resolving = false;
  bool _replyFocused = false;
  String? _resolvedMessageId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.live != null && widget.conversation != null) {
      _historyTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (ModalRoute.of(context)?.isCurrent != false) {
          _load(silent: true);
        }
      });
    }
  }

  Future<void> _load({bool silent = false}) async {
    final live = widget.live;
    final id = widget.conversation?.id;
    if (live == null || id == null || _fetching || _sending || _resolving) {
      return;
    }
    final revision = _messageRevision;
    _fetching = true;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final messages = await live.history(id);
      if (mounted && revision == _messageRevision) {
        setState(() {
          if (_messages == null) _error = null;
          _messages = messages;
        });
        if (live is ApiAdminConversationsSource &&
            ModalRoute.of(context)?.isCurrent != false) {
          final ids = messages
              .map((message) => message.unreadId)
              .whereType<String>()
              .toList();
          try {
            await live.markRead(id, ids);
          } catch (_) {
            // The next refresh retries the read acknowledgement.
          }
        }
      }
    } catch (_) {
      if (mounted &&
          revision == _messageRevision &&
          (!silent || _messages == null)) {
        setState(() => _error = 'Không thể tải tin nhắn. Vui lòng thử lại.');
      }
    } finally {
      _fetching = false;
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final live = widget.live;
    final id = widget.conversation?.id;
    final text = _reply.text.trim();
    if (live == null ||
        id == null ||
        _sending ||
        _loading ||
        text.isEmpty ||
        text.length > 2000 ||
        _messages == null) {
      return;
    }
    setState(() {
      _messageRevision++;
      _sending = true;
      _error = null;
    });
    try {
      final message = await live.reply(id, text);
      if (!mounted) return;
      _reply.clear();
      setState(() => _messages = [..._messages!, message]);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Chưa xác nhận gửi thành công. Hãy tải lại tin nhắn trước khi gửi lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resolve(String messageId) async {
    final live = widget.live;
    final id = widget.conversation?.id;
    if (live is! ApiAdminConversationsSource || id == null || _resolving) {
      return;
    }
    final token = live.api.token;
    setState(() {
      _resolving = true;
      _error = null;
    });
    try {
      await live.resolve(id, messageId);
      if (mounted && live.api.token == token) {
        setState(() => _resolvedMessageId = messageId);
        widget.onRefreshInbox?.call();
      }
    } catch (error) {
      if (mounted && live.api.token == token) {
        setState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  @override
  void dispose() {
    _historyTimer?.cancel();
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.conversation;
    final live = widget.live != null;
    final messages = live ? _messages : item?.messages;
    final latestCustomerMessage = _messages?.reversed
        .where((message) => !message.fromAdmin)
        .firstOrNull;
    final resolvableId = latestCustomerMessage?.resolvableId;
    final resolved =
        latestCustomerMessage?.resolved == true ||
        (resolvableId != null && resolvableId == _resolvedMessageId);
    return conversationCard(
      padding: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: item == null
            ? [conversationText('Chưa có hội thoại được chọn')]
            : [
                if (live)
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: conversationSelected,
                        foregroundColor: conversationInk,
                        child: Icon(Icons.person_outline),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.name,
                          key: const ValueKey('conversation-selected-name'),
                          style: const TextStyle(
                            fontSize: 18,
                            height: 1.5,
                            fontWeight: FontWeight.bold,
                            color: conversationInk,
                          ),
                        ),
                      ),
                      if (resolved)
                        const SizedBox.square(
                          dimension: 48,
                          child: Tooltip(
                            message: 'Đã xử lý',
                            child: Icon(
                              Icons.check_circle,
                              color: conversationInk,
                            ),
                          ),
                        )
                      else if (resolvableId != null)
                        IconButton(
                          key: const ValueKey('conversation-resolve'),
                          tooltip: _resolving
                              ? 'Đang cập nhật…'
                              : 'Đánh dấu đã xử lý',
                          onPressed: _resolving || _loading
                              ? null
                              : () => _resolve(resolvableId),
                          icon: _resolving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline),
                          color: conversationInk,
                        ),
                      IconButton(
                        tooltip: 'Tải lại hội thoại',
                        onPressed: _loading || _sending || _resolving
                            ? null
                            : () {
                                widget.onRefreshInbox?.call();
                                _load();
                              },
                        icon: const Icon(Icons.refresh, color: conversationInk),
                      ),
                    ],
                  )
                else
                  Text(
                    item.name,
                    key: const ValueKey('conversation-selected-name'),
                    style: const TextStyle(
                      fontSize: 18,
                      height: 1.5,
                      fontWeight: FontWeight.bold,
                      color: conversationInk,
                    ),
                  ),
                const SizedBox(height: 20),
                if (!live) ...[
                  const Text(
                    'Hội thoại mẫu chỉ đọc; chưa hỗ trợ gửi phản hồi hoặc đánh dấu đã xử lý.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  const SizedBox(height: 12),
                  conversationText(
                    item.supportLabel ?? 'Chưa có dữ liệu trạng thái hỗ trợ',
                    size: 13,
                    height: 20 / 13,
                  ),
                ] else ...[
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Semantics(liveRegion: true, child: Text(_error!)),
                  ],
                ],
                const SizedBox(height: 20),
                if (_loading && messages == null)
                  const Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Đang tải tin nhắn',
                    ),
                  )
                else if (messages == null)
                  conversationText(
                    'Chưa có dữ liệu nội dung hội thoại',
                    size: 14,
                  )
                else if (messages.isEmpty)
                  conversationText('Hội thoại chưa có tin nhắn', size: 14)
                else if (live)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: ListView.separated(
                      shrinkWrap: true,
                      reverse: true,
                      itemCount: messages.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) =>
                          _liveBubble(messages[messages.length - 1 - index]),
                    ),
                  )
                else
                  for (final message in messages) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: message.fromAdmin
                            ? const Color(0xFFF2E0CC)
                            : const Color(0xFFF7F0E5),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          conversationText(message.text),
                          const SizedBox(height: 8),
                          conversationText(
                            message.caption,
                            size: 11,
                            height: 17 / 11,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                if (messages == null || messages.isEmpty)
                  const SizedBox(height: 20),
                if (live) ...[
                  const SizedBox(height: 20),
                  _composer(messages != null),
                ] else ...[
                  Tooltip(
                    message: 'Phản hồi chưa khả dụng, đây là màn chỉ đọc',
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const TextField(
                            key: ValueKey('conversation-reply'),
                            enabled: false,
                            minLines: 1,
                            maxLines: null,
                            style: TextStyle(
                              fontSize: 14,
                              color: conversationInk,
                            ),
                            decoration: InputDecoration(
                              filled: false,
                              hintText: 'Chưa hỗ trợ nhập phản hồi',
                              hintStyle: TextStyle(color: Color(0xFF6B7280)),
                              border: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              width: 180,
                              child: conversationDisabledAction(
                                'Gửi phản hồi',
                                key: const ValueKey('conversation-send'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  conversationDisabledAction(
                    'Đánh dấu đã xử lý',
                    key: const ValueKey('conversation-resolve'),
                  ),
                ],
              ],
      ),
    );
  }

  Widget _liveBubble(AdminConversationMessage message) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: message.fromAdmin
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: constraints.maxWidth * .82),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: message.fromAdmin
                ? const Color(0xFFF2E0CC)
                : const Color(0xFFF7F0E5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                conversationText(message.text),
                const SizedBox(height: 4),
                conversationText(message.caption, size: 11, height: 17 / 11),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _composer(bool hasMessages) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Focus(
          onFocusChange: (value) => setState(() => _replyFocused = value),
          child: Container(
            key: const ValueKey('conversation-composer-field'),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(10),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _replyFocused
                    ? conversationInk
                    : const Color(0xFFE5E7EB),
                width: _replyFocused ? 2 : 1,
              ),
            ),
            child: TextField(
              key: const ValueKey('conversation-reply'),
              controller: _reply,
              enabled: !_sending && hasMessages,
              maxLength: 2000,
              buildCounter: (
                _, {
                required currentLength,
                required isFocused,
                maxLength,
              }) => null,
              minLines: 1,
              maxLines: 4,
              style: const TextStyle(fontSize: 14, height: 20 / 14),
              textInputAction: TextInputAction.send,
              onEditingComplete: () {},
              onSubmitted: (_) => _send(),
              decoration: const InputDecoration(
                filled: false,
                hintText: 'Nhập phản hồi cho khách hàng…',
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                constraints: BoxConstraints(minHeight: 48),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Tooltip(
        message: 'Gửi phản hồi',
        child: SizedBox(
          width: 48,
          height: 48,
          child: FilledButton(
            key: const ValueKey('conversation-send'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              maximumSize: const Size(48, 48),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
            ),
            onPressed:
                _loading ||
                    _sending ||
                    !hasMessages ||
                    _reply.text.trim().isEmpty
                ? null
                : _send,
            child: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send, size: 19),
          ),
        ),
      ),
    ],
  );
}
