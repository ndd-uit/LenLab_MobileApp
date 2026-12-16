import 'package:flutter/material.dart';

import '../../data/admin_conversations_source.dart';
import 'conversation_styles.dart';

class ConversationsList extends StatelessWidget {
  const ConversationsList({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelect,
    required this.search,
    required this.onSearch,
    this.loading = false,
    this.footer,
  });
  final List<AdminConversation> items;
  final String? selectedId;
  final ValueChanged<String> onSelect, onSearch;
  final TextEditingController search;
  final bool loading;
  final Widget? footer;
  @override
  Widget build(BuildContext context) => conversationCard(
    child: LayoutBuilder(
      builder: (context, box) {
        final results = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (loading)
              const LinearProgressIndicator(
                semanticsLabel: 'Đang tìm hội thoại',
              )
            else if (items.isEmpty)
              conversationText('Không có hội thoại phù hợp', size: 13),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 16),
              Semantics(
                selected: items[i].id == selectedId,
                button: true,
                child: Material(
                  color: items[i].id == selectedId
                      ? conversationSelected
                      : const Color(0xFFFAFAFA),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: ValueKey('conversation-${items[i].id}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onSelect(items[i].id),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: conversationText(
                                  '${items[i].name}${(items[i].unreadCount ?? 0) > 0 ? ' · ${items[i].unreadCount} tin mới' : ''}',
                                  bold: true,
                                ),
                              ),
                              if (items[i].resolved) ...[
                                const SizedBox(width: 8),
                                const Tooltip(
                                  message: 'Hội thoại đã xử lý',
                                  child: Icon(
                                    Icons.check_circle,
                                    size: 18,
                                    color: conversationInk,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          conversationText(items[i].preview, size: 12),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('conversation-search'),
              controller: search,
              onChanged: onSearch,
              style: const TextStyle(
                fontSize: 14,
                height: 20 / 14,
                color: conversationInk,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFFF9FAFB),
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: 'Tìm tên, email, mã yêu cầu…',
                hintStyle: const TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 13,
                ),
                isDense: true,
                constraints: const BoxConstraints(minHeight: 44),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                suffixIcon: search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa tìm kiếm hội thoại',
                        onPressed: () {
                          search.clear();
                          onSearch('');
                        },
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: conversationInk,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            if (box.hasBoundedHeight)
              Expanded(
                child: SingleChildScrollView(primary: false, child: results),
              )
            else
              results,
            if (footer != null) ...[const SizedBox(height: 8), footer!],
          ],
        );
      },
    ),
  );
}
