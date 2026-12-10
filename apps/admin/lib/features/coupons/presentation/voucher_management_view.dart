part of 'managed_coupon_page.dart';

extension _VoucherManagementView<T extends AdminCouponFields>
    on _ManagedCouponPageState<T> {
  Future<void> openVoucher([
    AdminVoucherRecord? record,
    bool? fixedType,
  ]) async {
    if (!canAct || busy) return;
    final fixed = record == null
        ? fixedType ?? T == AdminFixedCoupon
        : record.fields is AdminFixedCoupon;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.white,
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 880,
          height: MediaQuery.sizeOf(context).height * .88,
          child: fixed
              ? ManagedCouponPage<AdminFixedCoupon>(
                  source: MockAdminFixedCouponSource(),
                  memory: widget.memory,
                  editorOnly: true,
                  initialRecord: record,
                )
              : ManagedCouponPage<AdminPercentageCoupon>(
                  source: MockAdminPercentageCouponSource(),
                  memory: widget.memory,
                  editorOnly: true,
                  initialRecord: record,
                ),
        ),
      ),
    );
    if (saved == true && mounted) {
      updateView(() => feedback = 'Đã lưu bản nháp voucher.');
    }
  }

  Widget voucherEditor() => PopScope(
    canPop: !busy && !hasUnsavedChanges,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            editing == null
                ? 'Thêm mã giảm giá'
                : 'Sửa bản nháp ${editing!.fields.code}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Scrollbar(
            controller: scrollController,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    T == AdminFixedCoupon
                        ? 'Giảm tiền cố định'
                        : 'Giảm theo phần trăm',
                  ),
                  const SizedBox(height: 16),
                  compactVoucherFields(),
                  if (feedback != null) ...[
                    const SizedBox(height: 16),
                    Semantics(liveRegion: true, child: Text(feedback!)),
                  ],
                  const SizedBox(height: 16),
                  const Text(
                    'Lưu nháp trước, sau đó công bố để khách sử dụng. Ngày áp dụng tính theo giờ Việt Nam.',
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (await canLeave() && mounted) {
                          // Reset the dirty guard only after explicit discard.
                          updateView(() => cleanFields = fieldSnapshot());
                          await WidgetsBinding.instance.endOfFrame;
                          if (mounted) Navigator.of(context).pop();
                        }
                      },
                child: const Text('Hủy'),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: busy ? null : save,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(busy ? 'Đang lưu…' : 'Lưu nháp'),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget voucherManagement() {
    final records = widget.memory.items.where((record) {
      final matchesQuery = (record.fields.code ?? '').toLowerCase().contains(
        query.toLowerCase().trim(),
      );
      return matchesQuery &&
          (statusFilter == 'all' || record.publication.name == statusFilter);
    }).toList();
    final pages = ((records.length + 9) ~/ 10).clamp(1, 1000000);
    final current = page.clamp(1, pages);
    final visible = records.skip((current - 1) * 10).take(10);
    return ColoredBox(
      color: couponCanvas,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Quản lý mã giảm giá',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Lưu nháp, công bố và theo dõi lượt sử dụng voucher.',
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<bool>(
                  enabled: !busy,
                  tooltip: 'Thêm mã giảm giá',
                  position: PopupMenuPosition.under,
                  onSelected: (fixed) => openVoucher(null, fixed),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: true,
                      child: Text('Giảm tiền cố định'),
                    ),
                    PopupMenuItem(
                      value: false,
                      child: Text('Giảm theo phần trăm'),
                    ),
                  ],
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: couponAccent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.add, size: 18),
                        SizedBox(width: 8),
                        Text('Thêm mã giảm giá'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: adminListSurface(),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 300,
                          child: SizedBox(
                            height: 44,
                            child: TextField(
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'Tìm theo mã giảm giá',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                              ),
                              onChanged: (value) => updateView(() {
                                query = value;
                                page = 1;
                              }),
                            ),
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(width: 16),
                        PopupMenuButton<String>(
                          tooltip: 'Lọc trạng thái',
                          position: PopupMenuPosition.under,
                          onSelected: (value) => updateView(() {
                            statusFilter = value;
                            page = 1;
                          }),
                          itemBuilder: (_) => [
                            for (final entry in const {
                              'all': 'Tất cả trạng thái',
                              'draft': 'Bản nháp',
                              'published': 'Đã công bố',
                              'hidden': 'Ngừng công bố',
                            }.entries)
                              CheckedPopupMenuItem(
                                value: entry.key,
                                checked: statusFilter == entry.key,
                                child: Text(entry.value),
                              ),
                          ],
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              border: Border.all(color: couponBorder),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  const {
                                    'all': 'Tất cả trạng thái',
                                    'draft': 'Bản nháp',
                                    'published': 'Đã công bố',
                                    'hidden': 'Ngừng công bố',
                                  }[statusFilter]!,
                                ),
                                const SizedBox(width: 12),
                                const Icon(Icons.expand_more, size: 18),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          tooltip: 'Tải lại voucher',
                          onPressed: busy ? null : refresh,
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (feedback != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(feedback!),
                      ),
                    ),
                  voucherTable(
                    visible.toList(),
                    AdminListPagination(
                      summary: records.isEmpty
                          ? '0 mã giảm giá'
                          : 'Hiển thị ${(current - 1) * 10 + 1}–${((current - 1) * 10 + visible.length)} trong số ${records.length} mã giảm giá',
                      page: current,
                      pages: pages,
                      onPage: (value) => updateView(() => page = value),
                      enabled: !busy,
                      accent: couponAccent,
                      previousIcon: const Icon(Icons.chevron_left, size: 18),
                      nextIcon: const Icon(Icons.chevron_right, size: 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
