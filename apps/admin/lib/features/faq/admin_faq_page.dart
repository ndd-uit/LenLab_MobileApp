import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../app/admin_scope.dart';
import '../../data/admin_api.dart';
import '../../shared/admin_pagination.dart';
import '../../shared/widgets/admin_form_error.dart';
import '../../shared/widgets/admin_list_pagination.dart';
import '../../shared/widgets/admin_list_styles.dart';

part 'faq_editor.dart';

const _categories = {
  'products': 'Sản phẩm',
  'orders': 'Đơn hàng',
  'payments': 'Thanh toán',
  'shipping': 'Vận chuyển',
};

class _Faq {
  _Faq(Map row)
    : id = row['id'] as String,
      question = row['question'] as String,
      answer = row['answer'] as String,
      category = row['category'] as String?,
      keywords = (row['keywords'] as List? ?? []).cast<String>(),
      active = row['is_active'] == true;

  final String id, question, answer;
  final String? category;
  final List<String> keywords;
  final bool active;
}

Widget _choice(
  String value,
  Map<String, String> options,
  ValueChanged<String>? select,
) => styledDropdown<String>(
  admin: true,
  isExpanded: true,
  matchControlWidth: true,
  value: value,
  items: [
    for (final option in options.entries)
      DropdownMenuItem(value: option.key, child: Text(option.value)),
  ],
  onChanged: select == null
      ? null
      : (next) {
          if (next != null) select(next);
        },
  decoration: const InputDecoration(
    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    isDense: true,
  ),
);

class AdminFaqPage extends StatefulWidget {
  const AdminFaqPage({super.key, required this.api, this.onMenu});
  final AdminApi api;
  final VoidCallback? onMenu;
  @override
  State<AdminFaqPage> createState() => _AdminFaqPageState();
}

class _AdminFaqPageState extends State<AdminFaqPage> {
  final search = TextEditingController();
  String group = '', status = '';
  int page = 1;
  bool saving = false;
  late Future<List<_Faq>> request = load();

  Future<List<_Faq>> load() async {
    final rows = await widget.api.all('faq');
    return [for (final row in rows) _Faq(row as Map)];
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void reload() {
    final next = load();
    setState(() {
      request = next;
    });
  }

  void clearFilters() {
    search.clear();
    status = group = '';
    page = 1;
  }

  Future<void> edit([_Faq? item]) async {
    final api = widget.api;
    final session = AdminScope.of(context);
    final generation = session.generation;
    final token = api.token;
    bool current() =>
        mounted &&
        session.signedIn &&
        session.generation == generation &&
        token != null &&
        token == api.token;
    if (saving || !current()) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FaqEditor(
        item: item,
        save: (fields) async {
          if (!current()) throw StateError('Phiên đăng nhập đã thay đổi.');
          await api.request(
            item == null
                ? '/admin/manage/faq'
                : '/admin/manage/faq/${Uri.encodeComponent(item.id)}',
            method: item == null ? 'POST' : 'PATCH',
            body: fields,
          );
        },
      ),
    );
    if (!current() || saved != true) return;
    if (item == null) clearFilters();
    reload();
    notify(item == null ? 'Đã thêm câu hỏi.' : 'Đã lưu thay đổi.');
  }

  void notify(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> toggle(_Faq row) async {
    final api = widget.api;
    final token = api.token;
    final session = AdminScope.of(context);
    final generation = session.generation;
    bool current() =>
        mounted &&
        session.signedIn &&
        session.generation == generation &&
        token != null &&
        token == api.token;
    if (saving || !current()) return;
    final action = row.active ? 'Ẩn' : 'Hiển thị';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text('$action câu hỏi?'),
        scrollable: true,
        content: SizedBox(
          width: 410,
          child: Text(
            '${row.question}\n\n${row.active ? "Câu hỏi sẽ được ẩn khỏi trang FAQ và nguồn tư vấn của trợ lý. Bạn có thể bật lại sau." : "Khách hàng và trợ lý LENLAB sẽ có thể sử dụng câu trả lời này."}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true || !current()) return;
    setState(() => saving = true);
    try {
      await api.request(
        '/admin/manage/faq/${Uri.encodeComponent(row.id)}',
        method: 'PATCH',
        body: {'is_active': !row.active},
      );
      if (current()) {
        reload();
        notify(row.active ? 'Đã ẩn câu hỏi.' : 'Đã hiển thị câu hỏi.');
      }
    } catch (e) {
      if (current()) notify(adminFormError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        color: Colors.white,
        padding: adminHeaderPadding,
        child: Row(
          children: [
            if (widget.onMenu != null)
              IconButton(
                onPressed: widget.onMenu,
                icon: const Icon(Icons.menu),
              ),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Câu hỏi thường gặp', style: adminPageTitleStyle),
                  SizedBox(height: 4),
                  Text(
                    'Quản lý câu trả lời cho khách hàng và trợ lý LENLAB.',
                    style: TextStyle(color: adminListMuted),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: saving ? null : () => edit(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Thêm câu hỏi'),
            ),
          ],
        ),
      ),
      Expanded(
        child: ListView(
          padding: adminPagePadding,
          children: [
            Container(
              decoration: adminListSurface(),
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 322,
                    height: adminControlSize,
                    child: TextField(
                      controller: search,
                      onChanged: (_) => setState(() => page = 1),
                      decoration: const InputDecoration(
                        hintText: 'Tìm câu hỏi, câu trả lời, từ khóa',
                        prefixIcon: Icon(Icons.search),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 178,
                    child: _choice(
                      group,
                      {'': 'Tất cả nhóm', ..._categories},
                      (v) => setState(() {
                        group = v;
                        page = 1;
                      }),
                    ),
                  ),
                  SizedBox(
                    width: 188,
                    child: _choice(
                      status,
                      const {
                        '': 'Tất cả trạng thái',
                        'on': 'Đang hiển thị',
                        'off': 'Đã ẩn',
                      },
                      (v) => setState(() {
                        status = v;
                        page = 1;
                      }),
                    ),
                  ),
                  adminTableAction(
                    tooltip: 'Tải lại',
                    icon: Icons.refresh,
                    onPressed: saving ? null : reload,
                  ),
                  if (search.text.isNotEmpty ||
                      status.isNotEmpty ||
                      group.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(clearFilters),
                      child: const Text('Xóa bộ lọc'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Container(
              decoration: adminListSurface(),
              clipBehavior: Clip.antiAlias,
              child: FutureBuilder<List<_Faq>>(
                future: request,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Text(adminFormError(snapshot.error!)),
                          TextButton(
                            onPressed: reload,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    );
                  }
                  final query = search.text.trim().toLowerCase();
                  final items = snapshot.requireData
                      .where(
                        (row) =>
                            (group.isEmpty || row.category == group) &&
                            (status.isEmpty ||
                                row.active == (status == 'on')) &&
                            [
                              row.question,
                              row.answer,
                              ...row.keywords,
                            ].any((s) => s.toLowerCase().contains(query)),
                      )
                      .toList();
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(36),
                      child: Center(
                        child: Text(
                          snapshot.requireData.isEmpty
                              ? 'Chưa có câu hỏi.'
                              : 'Không tìm thấy câu hỏi phù hợp.',
                        ),
                      ),
                    );
                  }
                  final pages = (items.length / adminPageSize).ceil();
                  final current = page.clamp(1, pages);
                  final start = (current - 1) * adminPageSize;
                  final rows = items.skip(start).take(adminPageSize).toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (saving) const LinearProgressIndicator(minHeight: 2),
                      LayoutBuilder(
                        builder: (context, box) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: box.maxWidth < 800 ? 800 : box.maxWidth,
                            child: Table(
                              columnWidths: const {
                                1: FixedColumnWidth(148),
                                2: FixedColumnWidth(155),
                                3: FixedColumnWidth(136),
                              },
                              defaultVerticalAlignment:
                                  TableCellVerticalAlignment.middle,
                              border: const TableBorder(
                                horizontalInside: BorderSide(
                                  color: adminListBorder,
                                ),
                              ),
                              children: [
                                TableRow(
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF8F9FB),
                                  ),
                                  children: [
                                    adminTableHeading('CÂU HỎI & TRẢ LỜI'),
                                    adminTableHeading('NHÓM'),
                                    adminTableHeading('TRẠNG THÁI'),
                                    adminTableHeading(
                                      'THAO TÁC',
                                      centered: true,
                                    ),
                                  ],
                                ),
                                for (final row in rows) tableRow(row),
                              ],
                            ),
                          ),
                        ),
                      ),
                      AdminListPagination(
                        summary:
                            'Hiển thị ${start + 1}–${start + rows.length} trong số ${items.length} câu hỏi',
                        page: current,
                        pages: pages,
                        onPage: (v) => setState(() => page = v),
                        accent: adminAccent,
                        previousIcon: const Icon(Icons.chevron_left, size: 18),
                        nextIcon: const Icon(Icons.chevron_right, size: 18),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ],
  );

  TableRow tableRow(_Faq row) => TableRow(
    key: ValueKey(row.id),
    children: [
      InkWell(
        onTap: saving ? null : () => edit(row),
        child: Padding(
          padding: adminTableCellPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row.question,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: adminListInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                row.answer,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: adminListMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
      Padding(
        padding: adminTableCellPadding,
        child: Text(_categories[row.category] ?? 'Chưa phân nhóm'),
      ),
      Padding(
        padding: adminTableCellPadding,
        child: Align(
          alignment: Alignment.centerLeft,
          child: adminStatusBadge(
            row.active ? 'Đang hiển thị' : 'Đã ẩn',
            background: row.active
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFF3F4F6),
            foreground: row.active ? const Color(0xFF166534) : adminListMuted,
          ),
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          adminTableAction(
            tooltip: 'Sửa câu hỏi',
            icon: Icons.edit_outlined,
            onPressed: saving ? null : () => edit(row),
          ),
          adminTableAction(
            tooltip: row.active ? 'Ẩn câu hỏi' : 'Hiển thị câu hỏi',
            icon: row.active
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            onPressed: saving ? null : () => toggle(row),
          ),
        ],
      ),
    ],
  );
}
