import '../../../data/admin_api.dart';
import '../../../shared/admin_pagination.dart';
import 'admin_conversations_source.dart';

class ApiAdminConversationsSource implements LiveAdminConversationsSource {
  ApiAdminConversationsSource(this.api);

  final AdminApi api;
  static const pageSize = adminPageSize;

  Future<({List<AdminConversation> items, int page, int total})> fetchPage(
    int page,
    String search,
  ) async {
    final params = Uri(
      queryParameters: {
        'page': '$page',
        'paged': 'true',
        if (search.trim().isNotEmpty) 'q': search.trim(),
      },
    ).query;
    final response = await api.request('/admin/manage/support?$params') as Map;
    return (
      items: [
        for (final row in (response['data'] as List).cast<Map>())
          AdminConversation(
            id: row['id'] as String,
            name: row['full_name'] as String,
            email: row['email'] as String?,
            preview: row['preview'] as String,
            resolved: row['resolved'] == true,
          ),
      ],
      page: (response['page'] as num).toInt(),
      total: (response['total'] as num).toInt(),
    );
  }

  Future<int> unreadCount() async {
    final response = await api.request('/admin/manage/support/unread-count');
    return (response['count'] as num).toInt();
  }

  Future<void> markRead(String userId, List<String> ids) async {
    if (ids.isEmpty) return;
    final token = api.token;
    for (var offset = 0; offset < ids.length; offset += 100) {
      if (token == null || api.token != token) return;
      final end = (offset + 100).clamp(0, ids.length).toInt();
      final batch = ids.sublist(offset, end);
      await api.request(
        '${_path(userId)}/read',
        method: 'PATCH',
        body: {'ids': batch},
      );
    }
  }

  @override
  Future<List<AdminConversation>> fetch() async {
    final rows = (await api.all('support')).cast<Map>();
    Map last(Map row) => (row['last'] as List).first as Map;
    Map? latestCustomer(Map row) =>
        (row['latest_customer'] as List?)?.whereType<Map>().firstOrNull;
    rows.sort((a, b) {
      final latest = (last(b)['created_at'] as String? ?? '').compareTo(
        last(a)['created_at'] as String? ?? '',
      );
      return latest != 0
          ? latest
          : (a['id'] as String).compareTo(b['id'] as String);
    });
    return rows
        .map(
          (row) => AdminConversation(
            id: row['id'] as String,
            name: row['full_name'] as String,
            email: row['email'] as String?,
            preview: last(row)['message'] as String,
            resolved: latestCustomer(row)?['admin_resolved_at'] != null,
          ),
        )
        .toList(growable: false);
  }

  String _path(String userId) =>
      '/admin/manage/support/${Uri.encodeComponent(userId)}';

  Future<void> resolve(String userId, String messageId) async {
    await api.request(
      '${_path(userId)}/resolve/${Uri.encodeComponent(messageId)}',
      method: 'PATCH',
    );
  }

  @override
  Future<List<AdminConversationMessage>> history(String userId) async =>
      (await api.request(_path(userId)) as List)
          .map((row) => _message(row as Map))
          .toList(growable: false);

  @override
  Future<AdminConversationMessage> reply(String userId, String text) async =>
      _message(
        await api.request(
          _path(userId),
          method: 'POST',
          body: {'message': text},
        ) as Map,
      );

  AdminConversationMessage _message(Map row) {
    final fromAdmin = row['sender_type'] == 'admin';
    final instant = DateTime.tryParse(row['created_at'] as String? ?? '')
        ?.toLocal();
    final sender = fromAdmin ? 'Nhân viên LENLAB' : 'Khách hàng';
    String pad(int n) => n.toString().padLeft(2, '0');
    return AdminConversationMessage(
      text: row['message'] as String,
      caption: instant == null
          ? sender
          : '$sender · ${pad(instant.day)}/${pad(instant.month)}/${instant.year} ${pad(instant.hour)}:${pad(instant.minute)}',
      fromAdmin: fromAdmin,
      resolvableId: !fromAdmin && row.containsKey('admin_resolved_at')
          ? row['id'] as String?
          : null,
      resolved: row['admin_resolved_at'] != null,
      unreadId:
          !fromAdmin &&
              row.containsKey('admin_read_at') &&
              row['admin_read_at'] == null
          ? row['id'] as String?
          : null,
    );
  }
}
