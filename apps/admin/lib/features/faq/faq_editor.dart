part of 'admin_faq_page.dart';

class _FaqEditor extends StatefulWidget {
  const _FaqEditor({required this.item, required this.save});
  final _Faq? item;
  final Future<void> Function(Map<String, dynamic>) save;

  @override
  State<_FaqEditor> createState() => _FaqEditorState();
}

class _FaqEditorState extends State<_FaqEditor> {
  final form = GlobalKey<FormState>();
  late final question = TextEditingController(text: widget.item?.question);
  late final answer = TextEditingController(text: widget.item?.answer);
  late final keywords = TextEditingController(
    text: widget.item?.keywords.join(', '),
  );
  late String group = widget.item == null
      ? 'products'
      : widget.item?.category ?? '';
  late bool active = widget.item?.active ?? false;
  bool saving = false, preview = false;
  String? error;

  @override
  void dispose() {
    question.dispose();
    answer.dispose();
    keywords.dispose();
    super.dispose();
  }

  List<String> get tags => keywords.text
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .toList();

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    final old = widget.item;
    final fields = <String, dynamic>{
      if (question.text.trim() != old?.question)
        'question': question.text.trim(),
      if (answer.text.trim() != old?.answer) 'answer': answer.text.trim(),
      if (group != (old?.category ?? '')) 'category': group,
      if (keywords.text != old?.keywords.join(', ')) 'keywords': tags,
      if (active != old?.active) 'is_active': active,
    };
    if (fields.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.save(fields);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = adminFormError(e);
        });
      }
    }
  }

  String? requiredText(String? value) =>
      value == null || value.trim().isEmpty ? 'Vui lòng nhập nội dung.' : null;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      scrollable: true,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      titlePadding: adminDialogTitlePadding,
      contentPadding: adminDialogContentPadding,
      actionsPadding: adminDialogActionsPadding,
      title: Text(widget.item == null ? 'Thêm câu hỏi' : 'Chỉnh sửa câu hỏi'),
      content: SizedBox(
        width: 560,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Nhóm câu hỏi',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              _choice(group, {
                if (!_categories.containsKey(group)) group: 'Chưa phân nhóm',
                ..._categories,
              }, saving ? null : (v) => setState(() => group = v)),
              const SizedBox(height: 16),
              TextFormField(
                controller: question,
                enabled: !saving,
                validator: requiredText,
                minLines: 1,
                maxLines: 3,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'Câu hỏi',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: answer,
                enabled: !saving,
                validator: requiredText,
                minLines: 4,
                maxLines: 8,
                maxLength: 50000,
                decoration: const InputDecoration(
                  labelText: 'Câu trả lời',
                  alignLabelWithHint: true,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: keywords,
                enabled: !saving,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Từ khóa cho trợ lý',
                  helperText: 'Phân cách bằng dấu phẩy, tối đa 30 từ khóa.',
                ),
                validator: (_) {
                  if (keywords.text == widget.item?.keywords.join(', ')) {
                    return null;
                  }
                  if (tags.length > 30) return 'Chỉ nhập tối đa 30 từ khóa.';
                  if (tags.any((s) => s.length > 100)) {
                    return 'Mỗi từ khóa tối đa 100 ký tự.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hiển thị cho khách hàng'),
                subtitle: Text(
                  active
                      ? 'Dùng trên trang FAQ và trong trợ lý LENLAB.'
                      : 'Chỉ quản trị viên xem được câu hỏi này.',
                ),
                value: active,
                onChanged: saving ? null : (v) => setState(() => active = v),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: Icon(
                    preview ? Icons.expand_less : Icons.visibility_outlined,
                    size: 18,
                  ),
                  label: Text(preview ? 'Đóng xem trước' : 'Xem trước'),
                  onPressed: () => setState(() => preview = !preview),
                ),
              ),
              if (preview)
                ListenableBuilder(
                  listenable: Listenable.merge([question, answer]),
                  builder: (_, child) => Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7EBDE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          question.text.trim(),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Text(answer.text.trim()),
                      ],
                    ),
                  ),
                ),
              if (error != null)
                Text(error!, style: const TextStyle(color: adminDanger)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: saving ? null : submit,
          child: Text(saving ? 'Đang lưu…' : 'Lưu câu hỏi'),
        ),
      ],
    ),
  );
}
