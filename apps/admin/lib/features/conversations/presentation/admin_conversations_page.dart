import 'dart:async';

import 'package:flutter/material.dart';

import '../data/admin_conversations_source.dart';
import '../data/api_admin_conversations_source.dart';
import 'widgets/conversation_styles.dart';
import 'widgets/conversations_list.dart';
import 'widgets/selected_conversation.dart';
import '../../../shared/widgets/admin_list_styles.dart';

class AdminConversationsPage extends StatefulWidget {
  const AdminConversationsPage({super.key, this.source, this.onMenu});
  final AdminConversationsSource? source;
  final VoidCallback? onMenu;
  @override
  State<AdminConversationsPage> createState() => _AdminConversationsPageState();
}

class _AdminConversationsPageState extends State<AdminConversationsPage> {
  late AdminConversationsSource _source;
  final _search = TextEditingController();
  List<AdminConversation>? _inbox;
  Timer? _inboxTimer;
  Timer? _searchTimer;
  int _sourceGeneration = 0;
  bool _loadingInbox = false;
  bool _refreshQueued = false;
  bool _inboxError = false;
  String? _selectedId;
  AdminConversation? _selectedPreview;
  int _page = 1, _total = 0;
  int get _pages => (_total / ApiAdminConversationsSource.pageSize).ceil();
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _inboxTimer?.cancel();
    _searchTimer?.cancel();
    _sourceGeneration++;
    _source = widget.source ?? MockAdminConversationsSource();
    _inbox = null;
    _loadingInbox = false;
    _refreshQueued = false;
    _inboxError = false;
    _selectedId = null;
    _selectedPreview = null;
    _page = 1;
    _total = 0;
    _refreshInbox();
    if (_source is LiveAdminConversationsSource) {
      _inboxTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (_searchTimer?.isActive != true &&
            ModalRoute.of(context)?.isCurrent != false) {
          _refreshInbox(silent: true);
        }
      });
    }
  }

  Future<void> _refreshInbox({bool silent = false}) async {
    if (_loadingInbox) {
      if (!silent) _refreshQueued = true;
      return;
    }
    final generation = _sourceGeneration;
    _loadingInbox = true;
    if (!silent) setState(() => _inboxError = false);
    try {
      final source = _source;
      final page = source is ApiAdminConversationsSource
          ? await source.fetchPage(_page, _search.text)
          : null;
      final conversations = page?.items ?? await source.fetch();
      if (!mounted || generation != _sourceGeneration) return;
      setState(() {
        _inbox = conversations;
        _inboxError = false;
        if (page != null) {
          _page = page.page;
          _total = page.total;
        }
        _selectedId ??= conversations
            .where((item) => page != null || item.matches(_search.text))
            .firstOrNull
            ?.id;
        if (page != null) {
          _selectedPreview =
              conversations
                  .where((item) => item.id == _selectedId)
                  .firstOrNull ??
              _selectedPreview;
        }
      });
    } catch (_) {
      if (mounted &&
          generation == _sourceGeneration &&
          (!silent || _inbox == null)) {
        setState(() => _inboxError = true);
      }
    } finally {
      if (mounted && generation == _sourceGeneration) {
        _loadingInbox = false;
        if (_refreshQueued) {
          _refreshQueued = false;
          unawaited(_refreshInbox());
        }
      }
    }
  }

  void _openInboxPage(int page, {bool debounce = false}) {
    _searchTimer?.cancel();
    _sourceGeneration++;
    setState(() {
      _page = page;
      if (debounce) _total = 0;
      _inbox = [];
      _selectedId = null;
      _selectedPreview = null;
      _loadingInbox = false;
      _refreshQueued = false;
      _inboxError = false;
    });
    if (debounce) {
      _searchTimer = Timer(const Duration(milliseconds: 250), _refreshInbox);
    } else {
      unawaited(_refreshInbox());
    }
  }

  @override
  void didUpdateWidget(covariant AdminConversationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _load();
  }

  @override
  void dispose() {
    _inboxTimer?.cancel();
    _searchTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paged = _source is ApiAdminConversationsSource;
    final live = _source is LiveAdminConversationsSource
        ? _source as LiveAdminConversationsSource
        : null;
    return Padding(
      padding: adminPagePadding,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide =
              box.maxWidth >= 900 &&
              box.maxHeight >= 360 &&
              MediaQuery.textScalerOf(context).scale(14) <= 16;
          final inbox = Builder(
            builder: (context) {
              if (_inbox == null && !_inboxError) {
                return const SizedBox(
                  height: 400,
                  child: Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Đang tải hội thoại',
                    ),
                  ),
                );
              }
              if (_inboxError && _inbox == null) {
                return conversationCard(
                  child: Column(
                    children: [
                      conversationText('Không thể tải hội thoại'),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: _refreshInbox,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                );
              }
              final all = _inbox!;
              if (all.isEmpty && !paged) {
                return conversationCard(
                  child: conversationText('Chưa có hội thoại'),
                );
              }
              final items = paged
                  ? all
                  : all
                        .where((item) => item.matches(_search.text))
                        .toList(growable: false);
              final selected =
                  items.where((item) => item.id == _selectedId).firstOrNull ??
                  _selectedPreview ??
                  items.firstOrNull;
              final list = ConversationsList(
                items: items,
                selectedId: selected?.id,
                search: _search,
                loading:
                    paged &&
                    all.isEmpty &&
                    (_loadingInbox || _searchTimer?.isActive == true),
                footer: paged && _pages > 1 ? _inboxPagination() : null,
                onSearch: paged
                    ? (_) => _openInboxPage(1, debounce: true)
                    : (query) => setState(() {
                        _selectedId = all
                            .where((item) => item.matches(query))
                            .firstOrNull
                            ?.id;
                      }),
                onSelect: (id) => setState(() {
                  _selectedId = id;
                  if (paged) {
                    _selectedPreview = items.firstWhere(
                      (item) => item.id == id,
                    );
                  }
                }),
              );
              final detail = SelectedConversation(
                key: live == null ? null : ValueKey((live, selected?.id)),
                conversation: selected,
                live: live,
                onRefreshInbox: _refreshInbox,
              );
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 280, child: list),
                        const SizedBox(width: 24),
                        Expanded(
                          child: SingleChildScrollView(
                            primary: false,
                            child: detail,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [list, const SizedBox(height: 24), detail],
                    );
            },
          );
          final body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (widget.onMenu != null)
                    IconButton(
                      tooltip: 'Mở menu quản trị',
                      onPressed: widget.onMenu,
                      icon: const Icon(Icons.menu, color: conversationInk),
                    ),
                  const Expanded(
                    child: Text(
                      'Hội thoại khách hàng',
                      style: adminPageTitleStyle,
                    ),
                  ),
                  if (live != null &&
                      _selectedPreview == null &&
                      !(_inbox?.any(
                            (item) => paged || item.matches(_search.text),
                          ) ??
                          false) &&
                      !(_inbox == null && _inboxError))
                    IconButton(
                      tooltip: 'Tải lại danh sách hội thoại',
                      onPressed: _refreshInbox,
                      icon: const Icon(Icons.refresh),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              if (wide) Expanded(child: inbox) else inbox,
              if (_inboxError && _inbox != null)
                conversationText(
                  'Không thể tải danh sách mới. Vui lòng thử lại.',
                ),
              const SizedBox(height: 16),
              if (live == null)
                const Text(
                  'Dữ liệu minh họa P2 • Chỉ đọc • Chưa kết nối dịch vụ nhắn tin',
                  style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                ),
            ],
          );
          return wide ? body : SingleChildScrollView(child: body);
        },
      ),
    );
  }

  Widget _inboxPagination() => Row(
    children: [
      IconButton(
        tooltip: 'Trang hội thoại trước',
        onPressed: _page > 1 ? () => _openInboxPage(_page - 1) : null,
        icon: const Icon(Icons.chevron_left),
      ),
      Expanded(child: Text('$_page/$_pages', textAlign: TextAlign.center)),
      IconButton(
        tooltip: 'Trang hội thoại sau',
        onPressed: _page < _pages ? () => _openInboxPage(_page + 1) : null,
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
}
