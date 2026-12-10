import '../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';

import '../app/admin_scope.dart';
import '../data/admin_api.dart';

enum AdminNoteTarget { customer, order }

class AdminNotesButton extends StatelessWidget {
  const AdminNotesButton({super.key, required this.target, required this.id});

  final AdminNoteTarget target;
  final String id;

  @override
  Widget build(BuildContext context) {
    final session = AdminScope.maybeOf(context);
    final api = session?.api;
    if (session == null || api == null || !session.signedIn) {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      icon: const Icon(Icons.notes_outlined),
      label: const Text('Ghi chú nội bộ'),
      onPressed: () {
        final generation = session.generation;
        showDialog<void>(
          context: context,
          builder: (_) => _NotesDialog(
            api: api,
            path: '/admin/erp/notes/${target.name}/${Uri.encodeComponent(id)}',
            isCurrentSession: () =>
                session.signedIn && session.generation == generation,
          ),
        );
      },
    );
  }
}

class _NotesDialog extends StatefulWidget {
  const _NotesDialog({
    required this.api,
    required this.path,
    required this.isCurrentSession,
  });

  final AdminApi api;
  final String path;
  final bool Function() isCurrentSession;

  @override
  State<_NotesDialog> createState() => _NotesDialogState();
}

class _NotesDialogState extends State<_NotesDialog> {
  final _body = TextEditingController();
  final _form = GlobalKey<FormState>();
  late Future<List<Map<String, dynamic>>> _notes = _load();
  bool _flagged = false;
  bool _busy = false;
  String? _error;

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await widget.api.request(widget.path) as List;
    return rows.cast<Map<String, dynamic>>();
  }

  void _reload() => setState(() {
    _error = null;
    _notes = _load();
  });

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _write({String? noteId}) async {
    if (_busy || !widget.isCurrentSession()) return;
    if (noteId == null && !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (noteId == null) {
        await widget.api.request(
          widget.path,
          method: 'POST',
          body: {'body': _body.text.trim(), 'flagged': _flagged},
        );
      } else {
        await widget.api.request(
          '/admin/erp/notes/${Uri.encodeComponent(noteId)}/resolve',
          method: 'PATCH',
        );
      }
      if (!mounted || !widget.isCurrentSession()) return;
      if (noteId == null) {
        _body.clear();
        _flagged = false;
      }
      _reload();
    } catch (failure) {
      if (mounted && widget.isCurrentSession()) {
        setState(() {
          _error = failure.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted && widget.isCurrentSession()) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    AdminScope.maybeOf(context);
    final active = widget.isCurrentSession();
    return PopScope(
      canPop: !_busy || !active,
      child: AlertDialog(
        titlePadding: adminDialogTitlePadding,
        contentPadding: adminDialogContentPadding,
        actionsPadding: adminDialogActionsPadding,
        title: const Text('Ghi chú nội bộ'),
        scrollable: true,
        content: SizedBox(
          width: 520,
          child: active
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _notes,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const LinearProgressIndicator();
                        }
                        if (snapshot.hasError) {
                          return TextButton(
                            onPressed: _busy ? null : _reload,
                            child: const Text(
                              'Không tải được ghi chú. Thử lại',
                            ),
                          );
                        }
                        final notes = snapshot.requireData;
                        if (notes.isEmpty)
                          return const Text('Chưa có ghi chú.');
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [for (final note in notes) _note(note)],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    Form(
                      key: _form,
                      child: TextFormField(
                        controller: _body,
                        enabled: !_busy,
                        minLines: 2,
                        maxLines: 5,
                        maxLength: 4000,
                        decoration: const InputDecoration(
                          labelText: 'Nội dung ghi chú',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) => (value?.trim().isEmpty ?? true)
                            ? 'Nhập nội dung ghi chú.'
                            : null,
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Cần theo dõi'),
                      value: _flagged,
                      onChanged: _busy
                          ? null
                          : (value) =>
                                setState(() => _flagged = value ?? false),
                    ),
                    if (_error case final message?)
                      Text(
                        message,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                )
              : const Text('Phiên đăng nhập đã thay đổi.'),
        ),
        actions: [
          TextButton(
            onPressed: _busy && active ? null : () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
          if (active)
            FilledButton(
              onPressed: _busy ? null : () => _write(),
              child: Text(_busy ? 'Đang lưu…' : 'Lưu ghi chú'),
            ),
        ],
      ),
    );
  }

  Widget _note(Map<String, dynamic> note) {
    final author = note['author'];
    final authorName = author is Map ? author['full_name'] as String? : null;
    final resolved = note['status'] == 'resolved';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(note['body'] as String),
            Text(
              [
                if (authorName != null && authorName.isNotEmpty) authorName,
                if (note['flagged'] == true && !resolved) 'Cần theo dõi',
                resolved ? 'Đã xử lý' : 'Đang mở',
              ].join(' · '),
            ),
            if (!resolved)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _write(noteId: note['id'] as String),
                child: const Text('Đánh dấu đã xử lý'),
              ),
          ],
        ),
      ),
    );
  }
}
