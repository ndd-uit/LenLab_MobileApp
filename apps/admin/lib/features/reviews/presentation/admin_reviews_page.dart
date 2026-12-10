import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/widgets/admin_list_styles.dart';
import '../../../shared/widgets/admin_list_pagination.dart';
import '../../../app/admin_scope.dart';
import '../data/admin_reviews_source.dart';
import '../data/api_admin_reviews_source.dart';
import 'widgets/review_card.dart';
import 'widgets/reviews_header.dart';

class AdminReviewsPage extends StatefulWidget {
  const AdminReviewsPage({super.key, this.source, this.onMenu});
  final AdminReviewsSource? source;
  final VoidCallback? onMenu;
  @override
  State<AdminReviewsPage> createState() => _AdminReviewsPageState();
}

class _AdminReviewsPageState extends State<AdminReviewsPage> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late AdminReviewsSource _source;
  AdminReviewFilter _filter = AdminReviewFilter.all;
  int? _stars;
  AdminReviewsResult? _result;
  bool _loading = true, _error = false;
  int _generation = 0, _requestedPage = 1;
  Timer? _debounce;
  @override
  void initState() {
    super.initState();
    _source = widget.source ?? MockAdminReviewsSource();
    _load();
  }

  @override
  void didUpdateWidget(covariant AdminReviewsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _source = widget.source ?? MockAdminReviewsSource();
      _load();
    }
  }

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _load({int page = 1, bool debounce = false}) {
    _requestedPage = page;
    _debounce?.cancel();
    final generation = ++_generation;
    final source = _source;
    final query = AdminReviewsQuery(
      search: _search.text,
      filter: _filter,
      stars: _stars,
      page: page,
    );
    setState(() {
      _loading = true;
      _error = false;
      _result = null;
    });
    Future<void> fetch() async {
      try {
        final result = await source.fetch(query);
        if (!mounted || generation != _generation) return;
        setState(() {
          _result = result;
          _loading = false;
        });
      } catch (_) {
        if (!mounted || generation != _generation) return;
        setState(() {
          _error = true;
          _loading = false;
        });
      }
    }

    if (debounce) {
      _debounce = Timer(const Duration(milliseconds: 250), fetch);
    } else {
      unawaited(fetch());
    }
  }

  bool get _filtered =>
      _search.text.trim().isNotEmpty ||
      _filter != AdminReviewFilter.all ||
      _stars != null;
  void _clear() {
    _search.clear();
    _filter = AdminReviewFilter.all;
    _stars = null;
    _load();
  }

  Future<void> _reply(
    AdminReview review,
    AdminReviewReplyCommands commands,
  ) async {
    final session = AdminScope.maybeOf(context);
    final sessionGeneration = session?.generation;
    bool stillCurrent() =>
        mounted &&
        identical(_source, commands) &&
        session?.generation == sessionGeneration;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReplyDialog(
        review: review,
        submit: (message) async {
          if (!stillCurrent()) throw StateError('Phiên quản trị đã thay đổi.');
          await commands.reply(review.id, message);
        },
      ),
    );
    if (saved == true && stillCurrent()) _load(page: _requestedPage);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ReviewsHeader(
        search: _search,
        onSearch: (_) => _load(debounce: true),
        stars: _stars,
        onStars: (value) {
          _stars = value;
          _load();
        },
        onRefresh: _source is ApiAdminReviewsSource
            ? () => _load(page: _requestedPage)
            : null,
        onMenu: widget.onMenu,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: adminListSurface(),
          child: ReviewsHeader(
            controlsOnly: true,
            search: _search,
            onSearch: (_) => _load(debounce: true),
            stars: _stars,
            onStars: (value) {
              _stars = value;
              _load();
            },
            onRefresh: _source is ApiAdminReviewsSource
                ? () => _load(page: _requestedPage)
                : null,
          ),
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final value in AdminReviewFilter.values.where(
                    (value) =>
                        value != AdminReviewFilter.hidden &&
                        (_source is! ApiAdminReviewsSource ||
                            value != AdminReviewFilter.pending),
                  ))
                    Semantics(
                      selected: _filter == value,
                      child: OutlinedButton(
                        key: ValueKey('reviews-filter-${value.name}'),
                        onPressed: () {
                          _filter = value;
                          _load();
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, adminControlSize),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: _filter == value
                              ? reviewAccent
                              : Colors.white,
                          foregroundColor: _filter == value
                              ? const Color(0xFF523A30)
                              : const Color(0xFF4B5563),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          side: BorderSide(
                            color: _filter == value
                                ? reviewAccent
                                : adminListBorder,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(switch (value) {
                          AdminReviewFilter.all => 'Tất cả',
                          AdminReviewFilter.pending =>
                            'Chờ duyệt (${_result?.pendingCount ?? '—'})',
                          AdminReviewFilter.fiveStars => '5 Sao',
                          AdminReviewFilter.withImages => 'Có hình ảnh',
                          AdminReviewFilter.hidden => 'Đã ẩn',
                        }, style: const TextStyle(fontSize: 14)),
                      ),
                    ),
                  if (_filtered)
                    TextButton(
                      onPressed: _clear,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, adminControlSize),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      child: const Text('Xóa bộ lọc'),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              if (_loading)
                const SizedBox(
                  height: 400,
                  child: Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Đang tải đánh giá',
                    ),
                  ),
                )
              else if (_error)
                _message(
                  'Không thể tải đánh giá',
                  'Bộ lọc được giữ nguyên. Vui lòng thử lại.',
                  'Thử lại',
                  () => _load(page: _requestedPage),
                )
              else if (_result!.total == 0)
                _message(
                  'Không có đánh giá',
                  _filtered
                      ? 'Không có đánh giá khớp tìm kiếm và bộ lọc.'
                      : 'Danh sách đánh giá hiện đang trống.',
                  _filtered ? 'Xóa bộ lọc' : 'Tải lại',
                  _filtered ? _clear : () => _load(),
                )
              else ...[
                for (final review in _result!.items) ...[
                  ReviewCard(
                    review: review,
                    onReply: _source is AdminReviewReplyCommands
                        ? () => _reply(
                            review,
                            _source as AdminReviewReplyCommands,
                          )
                        : null,
                  ),
                  const SizedBox(height: 16),
                ],
                AdminListPagination(
                  summary:
                      'Hiển thị ${_result!.start}-${_result!.end} trong số ${_result!.total} đánh giá',
                  page: _result!.page,
                  pages: _result!.pages,
                  onPage: (page) {
                    _load(page: page);
                    _scroll.jumpTo(0);
                  },
                  accent: reviewAccent,
                  previousIcon: reviewAsset('imgContainer15', 4.317, 7),
                  nextIcon: reviewAsset('imgContainer16', 4.317, 7),
                ),
              ],
              const SizedBox(height: 16),
              if (_source is! ApiAdminReviewsSource)
                const Text(
                  'Dữ liệu mock • Chỉ đọc • Chưa kết nối backend',
                  style: TextStyle(fontSize: 12, color: adminListMuted),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _message(
    String title,
    String description,
    String button,
    VoidCallback action,
  ) => Container(
    padding: const EdgeInsets.all(24),
    constraints: const BoxConstraints(minHeight: 300),
    decoration: adminListSurface(),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: adminListInk,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          description,
          textAlign: TextAlign.center,
          style: const TextStyle(color: adminListMuted),
        ),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: action, child: Text(button)),
      ],
    ),
  );
}

class _ReplyDialog extends StatefulWidget {
  const _ReplyDialog({required this.review, required this.submit});

  final AdminReview review;
  final Future<void> Function(String) submit;

  @override
  State<_ReplyDialog> createState() => _ReplyDialogState();
}

class _ReplyDialogState extends State<_ReplyDialog> {
  final _form = GlobalKey<FormState>();
  late final _input = TextEditingController(text: widget.review.adminReply);
  bool _busy = false;
  String? _error;

  Future<void> _send() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.submit(_input.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      titlePadding: adminDialogTitlePadding,
      contentPadding: adminDialogContentPadding,
      actionsPadding: adminDialogActionsPadding,
      title: Text(
        widget.review.adminReply?.isNotEmpty == true
            ? 'Sửa phản hồi'
            : 'Phản hồi đánh giá',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${widget.review.customerName} · ${widget.review.productName}',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('review-reply-input'),
                  controller: _input,
                  enabled: !_busy,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 50000,
                  decoration: const InputDecoration(
                    labelText: 'Nội dung phản hồi',
                    counterText: '',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Nhập nội dung phản hồi.'
                      : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _busy ? null : _send,
          child: Text(_busy ? 'Đang lưu…' : 'Lưu phản hồi'),
        ),
      ],
    ),
  );
}
