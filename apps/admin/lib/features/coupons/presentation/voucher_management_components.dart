part of 'managed_coupon_page.dart';

extension _VoucherComponents<T extends AdminCouponFields>
    on _ManagedCouponPageState<T> {
  Widget compactVoucherFields() {
    Widget field(String key, String label, {String? unit, String? hint}) =>
        CouponReadonlyField(
          label: label,
          controller: fields[key],
          unit: unit,
          placeholder: hint,
          valueColor: adminListInk,
          onPickDate: key == 'start' || key == 'end'
              ? () => pickDate(key)
              : null,
        );
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 20),
        Expanded(child: b),
      ],
    );
    Widget section(String title, Widget body) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: adminListInk,
          ),
        ),
        const SizedBox(height: 14),
        body,
      ],
    );
    final fixed = T == AdminFixedCoupon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(
          'Thông tin mã giảm giá',
          pair(
            field('code', 'Mã giảm giá *', hint: 'Ví dụ: LENLAB50'),
            field('quantity', 'Tổng lượt sử dụng *', hint: 'Ví dụ: 100'),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Mã chỉ gồm chữ cái A–Z và số 0–9. Mỗi khách sử dụng tối đa một lần.',
          style: TextStyle(fontSize: 12, color: adminListMuted),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Divider(height: 1),
        ),
        section(
          'Giá trị & điều kiện',
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: field(
                  'value',
                  fixed ? 'Số tiền giảm *' : 'Phần trăm giảm *',
                  unit: fixed ? 'đ' : '%',
                  hint: fixed ? '50000' : '10',
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: field(
                  'minimum',
                  'Đơn hàng tối thiểu',
                  unit: 'đ',
                  hint: '0',
                ),
              ),
              if (!fixed) ...[
                const SizedBox(width: 20),
                Expanded(
                  child: field(
                    'cap',
                    'Số tiền giảm tối đa *',
                    unit: 'đ',
                    hint: 'Ví dụ: 50000',
                  ),
                ),
              ],
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Divider(height: 1),
        ),
        section(
          'Thời gian áp dụng',
          pair(
            field('start', 'NGÀY BẮT ĐẦU', hint: 'dd/mm/yyyy'),
            field('end', 'NGÀY HẾT HẠN', hint: 'dd/mm/yyyy'),
          ),
        ),
      ],
    );
  }

  Widget voucherTable(
    List<AdminVoucherRecord> records,
    Widget pagination,
  ) => Container(
    decoration: adminListSurface(),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (busy) const LinearProgressIndicator(minHeight: 2),
        LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: constraints.maxWidth < 1000 ? 1000 : constraints.maxWidth,
              child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(1.3),
                  1: FlexColumnWidth(1.5),
                  2: FlexColumnWidth(1.8),
                  3: FlexColumnWidth(1.4),
                  4: FlexColumnWidth(1.3),
                  5: FixedColumnWidth(168),
                },
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                border: const TableBorder(
                  horizontalInside: BorderSide(color: adminListBorder),
                ),
                children: [
                  TableRow(
                    decoration: const BoxDecoration(color: Color(0xFFF9FAFB)),
                    children: [
                      for (final title in [
                        'MÃ GIẢM GIÁ',
                        'MỨC GIẢM',
                        'THỜI GIAN ÁP DỤNG',
                        'LƯỢT SỬ DỤNG',
                        'TRẠNG THÁI',
                        'THAO TÁC',
                      ])
                        adminTableHeading(title, centered: title == 'THAO TÁC'),
                    ],
                  ),
                  for (final record in records) voucherRow(record),
                ],
              ),
            ),
          ),
        ),
        if (!busy && records.isEmpty)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(
              child: Text(
                'Không có voucher phù hợp',
                style: TextStyle(color: adminListMuted),
              ),
            ),
          ),
        pagination,
      ],
    ),
  );

  TableRow voucherRow(AdminVoucherRecord record) {
    final f = record.fields;
    final published = record.publication == AdminVoucherPublication.published;
    final draft = record.publication == AdminVoucherPublication.draft;
    final status = draft
        ? 'Bản nháp'
        : published
        ? 'Đã công bố'
        : 'Ngừng công bố';
    final discount = f is AdminFixedCoupon
        ? 'Giảm ${couponNumber(f.amount)}đ'
        : 'Giảm ${(f as AdminPercentageCoupon).percentage}%';
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: child,
    );
    Widget lines(String main, String sub, {bool bold = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          main,
          style: TextStyle(
            fontSize: 14,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            color: adminListInk,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          sub,
          style: const TextStyle(
            fontSize: 12,
            color: adminListMuted,
            height: 1.5,
          ),
        ),
      ],
    );
    return TableRow(
      key: ValueKey('saved-voucher-${record.id}'),
      children: [
        cell(
          lines(
            f.code ?? 'Chưa có mã',
            f is AdminFixedCoupon ? 'Giảm tiền cố định' : 'Theo phần trăm',
            bold: true,
          ),
        ),
        cell(
          lines(
            discount,
            'Đơn tối thiểu ${couponNumber(f.minimumOrder ?? 0)}đ',
            bold: true,
          ),
        ),
        cell(
          Text(
            switch ((f.startDateLabel, f.expiryDateLabel)) {
              (final start?, final end?) => 'Hiệu lực $start – $end',
              (_, final end?) => 'Hạn dùng $end',
              (final start?, _) => 'Bắt đầu $start',
              _ => 'Chưa có thời hạn',
            },
            style: const TextStyle(
              fontSize: 13,
              height: 1.6,
              color: adminListMuted,
            ),
          ),
        ),
        cell(
          Text(
            record.usedCount == null
                ? 'Chưa có số liệu lượt dùng'
                : f.quantityLimit == null
                ? 'Đã dùng ${couponNumber(record.usedCount)} lượt'
                : 'Đã dùng ${couponNumber(record.usedCount)}/${couponNumber(f.quantityLimit)} lượt',
            style: const TextStyle(fontSize: 13, color: adminListInk),
          ),
        ),
        cell(
          Align(
            alignment: Alignment.centerLeft,
            child: adminStatusBadge(
              status,
              background: published
                  ? const Color(0xFFDCFCE7)
                  : const Color(0xFFF3F4F6),
              foreground: published ? const Color(0xFF15803D) : adminListMuted,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              adminTableAction(
                tooltip: draft ? 'Sửa nháp' : 'Ngừng công bố trước khi sửa',
                icon: Icons.edit_outlined,
                onPressed: !busy && draft ? () => openVoucher(record) : null,
              ),
              adminTableAction(
                tooltip: published ? 'Ngừng công bố' : 'Công bố',
                icon: published
                    ? Icons.visibility_off_outlined
                    : Icons.publish_outlined,
                onPressed: busy ? null : () => publish(record),
              ),
              IconButton(
                key: ValueKey('delete-voucher-${record.id}'),
                tooltip: 'Xóa voucher',
                onPressed: busy ? null : () => delete(record),
                color: Theme.of(context).colorScheme.error,
                icon: const Icon(Icons.delete_outline, size: 20),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
