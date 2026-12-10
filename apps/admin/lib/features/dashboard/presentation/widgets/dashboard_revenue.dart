import '../../../../shared/widgets/admin_list_styles.dart';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../shared/layout/admin_styles.dart';
import '../../data/api_dashboard_source.dart';
import 'dashboard_metrics.dart';

class DashboardRevenue extends StatefulWidget {
  const DashboardRevenue({
    super.key,
    required this.source,
    this.refreshVersion = 0,
  });
  final ApiDashboardSource source;
  final int refreshVersion;

  @override
  State<DashboardRevenue> createState() => _DashboardRevenueState();
}

class _DashboardRevenueState extends State<DashboardRevenue> {
  late DateTimeRange range;
  int? preset = 7;
  late Future<List<({String date, num revenue})>> request;

  DateTime today() =>
      DateUtils.dateOnly(DateTime.now().toUtc().add(const Duration(hours: 7)));

  @override
  void initState() {
    super.initState();
    setPreset(7);
  }

  @override
  void didUpdateWidget(covariant DashboardRevenue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) {
      request = widget.source.loadRevenue(range.start, range.end);
    }
  }

  void setPreset(int days) {
    final end = today();
    update(
      DateTimeRange(
        start: DateTime(end.year, end.month, end.day - days + 1),
        end: end,
      ),
      days,
    );
  }

  void update(DateTimeRange selected, int? days) {
    setState(() {
      range = selected;
      preset = days;
      request = widget.source.loadRevenue(range.start, range.end);
    });
  }

  Future<void> pickRange() async {
    final selected = await showDialog<DateTimeRange>(
      context: context,
      builder: (_) => _RevenuePeriodDialog(initial: range, today: today()),
    );
    if (!mounted || selected == null) return;
    update(selected, null);
  }

  @override
  Widget build(BuildContext context) => DashboardCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Doanh thu trong kỳ',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: adminHeading,
          ),
        ),
        const SizedBox(height: 8),
        const Text('Theo ngày đặt đơn · Giờ Việt Nam'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final days in [7, 30])
              ChoiceChip(
                label: Text('$days ngày'),
                selected: preset == days,
                onSelected: (_) => setPreset(days),
              ),
            OutlinedButton.icon(
              onPressed: pickRange,
              icon: const Icon(Icons.date_range_outlined),
              label: const Text('Chọn thời gian'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('${formatDay(range.start)} – ${formatDay(range.end)}'),
        const SizedBox(height: 12),
        FutureBuilder(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Đang tải doanh thu theo ngày',
              );
            }
            if (snapshot.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Không tải được doanh thu trong kỳ.'),
                  TextButton(
                    onPressed: () => update(range, preset),
                    child: const Text('Thử lại'),
                  ),
                ],
              );
            }
            final days = snapshot.requireData;
            final byMonth = days.length > 60;
            final amounts = <String, num>{};
            for (final day in days) {
              final key = byMonth ? day.date.substring(0, 7) : day.date;
              amounts.update(
                key,
                (value) => value + day.revenue,
                ifAbsent: () => day.revenue,
              );
            }
            num total = 0;
            num peak = 0;
            for (final revenue in amounts.values) {
              total += revenue;
              if (revenue > peak) peak = revenue;
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  money(total),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (peak == 0)
                  const Text('Chưa ghi nhận doanh thu trong khoảng ngày này.'),
                if (byMonth) const Text('Biểu đồ gộp theo tháng'),
                const SizedBox(height: 12),
                if (amounts.isNotEmpty)
                  _RevenueChart(amounts: amounts, peak: peak, byMonth: byMonth),
              ],
            );
          },
        ),
      ],
    ),
  );

  String formatDay(DateTime date) =>
      date.toIso8601String().split('T').first.split('-').reversed.join('/');
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart({
    required this.amounts,
    required this.peak,
    required this.byMonth,
  });
  final Map<String, num> amounts;
  final num peak;
  final bool byMonth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final bars = amounts.entries.toList();
      final width = constraints.maxWidth;
      final labelWidth = MediaQuery.textScalerOf(context)
          .scale(byMonth ? 68 : 48)
          .clamp(0.0, width / 2)
          .toDouble();
      final slotWidth = (width - labelWidth) / bars.length;
      final step = slotWidth == 0
          ? bars.length
          : (labelWidth / slotWidth).ceil();
      final last = bars.length - 1;
      final ticks = [
        0,
        for (var i = step; i > 0 && i <= last - step; i += step) i,
        if (last > 0) last,
      ];
      return Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: labelWidth / 2),
            child: Row(
              children: [
                for (final bar in bars)
                  Expanded(
                    child: Tooltip(
                      message:
                          '${bar.key.split('-').reversed.join('/')} · ${money(bar.value)}',
                      child: SizedBox(
                        height: 120,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: (slotWidth * .65)
                                .clamp(1.0, 24.0)
                                .toDouble(),
                            height: peak == 0 || bar.value <= 0
                                ? 2
                                : 120 * bar.value / peak,
                            color: bar.value <= 0
                                ? Colors.grey.shade400
                                : adminActive,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(20),
            child: Stack(
              children: [
                for (final index in ticks)
                  Positioned(
                    left: slotWidth * (index + .5),
                    width: labelWidth,
                    child: Text(
                      (byMonth ? bars[index].key : bars[index].key.substring(5))
                          .split('-')
                          .reversed
                          .join('/'),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

enum _RevenuePeriod {
  dates('Khoảng ngày'),
  month('Theo tháng'),
  year('Theo năm');

  const _RevenuePeriod(this.label);
  final String label;
}

class _RevenuePeriodDialog extends StatefulWidget {
  const _RevenuePeriodDialog({required this.initial, required this.today});
  final DateTimeRange initial;
  final DateTime today;

  @override
  State<_RevenuePeriodDialog> createState() => _RevenuePeriodDialogState();
}

class _RevenuePeriodDialogState extends State<_RevenuePeriodDialog> {
  static const firstYear = 2020;
  _RevenuePeriod period = _RevenuePeriod.dates;
  late DateTime start = widget.initial.start;
  late DateTime end = widget.initial.end;
  late int year = end.year;
  late int month = end.month;

  DateTimeRange? get selection {
    if (period == _RevenuePeriod.dates) {
      if (end.isBefore(start) ||
          DateTime.utc(end.year, end.month, end.day)
                  .difference(DateTime.utc(start.year, start.month, start.day))
                  .inDays >=
              366) {
        return null;
      }
      return DateTimeRange(start: start, end: end);
    }
    final firstMonth = period == _RevenuePeriod.month ? month : 1;
    final lastMonth = period == _RevenuePeriod.month ? month : 12;
    final lastDay = DateTime(year, lastMonth + 1, 0);
    return DateTimeRange(
      start: DateTime(year, firstMonth),
      end: lastDay.isAfter(widget.today) ? widget.today : lastDay,
    );
  }

  Future<void> pickDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? start : end,
      firstDate: DateTime(firstYear),
      lastDate: widget.today,
      currentDate: widget.today,
      helpText: isStart ? 'Chọn ngày bắt đầu' : 'Chọn ngày kết thúc',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (isStart) {
        start = picked;
        if (end.isBefore(start)) end = start;
      } else {
        end = picked;
        if (start.isAfter(end)) start = end;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = selection;
    final lastMonth = year == widget.today.year ? widget.today.month : 12;
    return AlertDialog(
      titlePadding: adminDialogTitlePadding,
      contentPadding: adminDialogContentPadding,
      actionsPadding: adminDialogActionsPadding,
      title: const Text('Chọn thời gian'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final option in _RevenuePeriod.values)
                  ChoiceChip(
                    label: Text(option.label),
                    selected: option == period,
                    onSelected: (_) => setState(() => period = option),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (period == _RevenuePeriod.dates) ...[
              dateButton('Từ ngày', start, isStart: true),
              const SizedBox(height: 8),
              dateButton('Đến ngày', end, isStart: false),
              if (selected == null) const Text('Chọn tối đa 366 ngày.'),
            ] else ...[
              styledDropdownFormField<int>(
                admin: true,
                initialValue: year,
                decoration: const InputDecoration(labelText: 'Năm'),
                items: [
                  for (
                    var value = widget.today.year;
                    value >= firstYear;
                    value--
                  )
                    DropdownMenuItem(value: value, child: Text('$value')),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    year = value;
                    if (year == widget.today.year &&
                        month > widget.today.month) {
                      month = widget.today.month;
                    }
                  });
                },
              ),
              if (period == _RevenuePeriod.month) ...[
                const SizedBox(height: 12),
                styledDropdownFormField<int>(
                  admin: true,
                  key: ValueKey(year),
                  initialValue: month,
                  decoration: const InputDecoration(labelText: 'Tháng'),
                  items: [
                    for (var value = 1; value <= lastMonth; value++)
                      DropdownMenuItem(
                        value: value,
                        child: Text('Tháng $value'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => month = value);
                  },
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: selected == null
              ? null
              : () => Navigator.pop(context, selected),
          child: const Text('Áp dụng'),
        ),
      ],
    );
  }

  Widget dateButton(String label, DateTime date, {required bool isStart}) =>
      OutlinedButton.icon(
        onPressed: () => pickDate(isStart: isStart),
        icon: const Icon(Icons.calendar_today_outlined),
        label: Text('$label ${date.day}/${date.month}/${date.year}'),
      );
}
