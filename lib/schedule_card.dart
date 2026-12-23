import 'package:flutter/material.dart';

import 'app_ui.dart';

class PklSchedule {
  PklSchedule(this.placement, List<Map<String, dynamic>> calendar, String today)
    : today = DateTime.parse(today),
      start = DateTime.parse(placement['start_date']),
      end = DateTime.parse(placement['end_date']),
      days = '${placement['work_days']}'.split(',').toSet(),
      holidays = '${placement['holidays'] ?? ''}'
          .split(RegExp(r'[\s,]+'))
          .toSet(),
      records = {
        for (final row in calendar) '${row['tanggal']}': '${row['status']}',
      };

  final Map<String, dynamic> placement;
  final DateTime today, start, end;
  final Set<String> days, holidays;
  final Map<String, String> records;

  static const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  static const weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  String key(DateTime d) => d.toIso8601String().substring(0, 10);
  String label(DateTime d) => '${d.day} ${months[d.month - 1]}';
  String get hours => '${placement['start_time']}–${placement['end_time']}';
  bool inPeriod(DateTime d) => !d.isBefore(start) && !d.isAfter(end);
  bool working(DateTime d) =>
      inPeriod(d) &&
      days.contains('${d.weekday}') &&
      !holidays.contains(key(d));

  String status(DateTime d) {
    if (!inPeriod(d)) return 'Di luar periode';
    if (holidays.contains(key(d))) return 'Hari libur';
    if (!working(d)) return 'Tidak dijadwalkan';
    final record = records[key(d)];
    if (record != null && record.isNotEmpty) {
      return record[0].toUpperCase() + record.substring(1);
    }
    return d.isBefore(today) ? 'Belum ada data' : hours;
  }

  String get headline {
    if (today.isBefore(start)) return 'PKL belum dimulai';
    if (today.isAfter(end)) return 'PKL sudah selesai';
    return 'Hari ini • ${status(today)}';
  }

  String get nextShift {
    var d = today.isBefore(start) ? start : DateUtils.addDaysToDate(today, 1);
    while (!d.isAfter(end)) {
      if (working(d)) {
        return 'Masuk berikutnya ${weekdays[d.weekday - 1]}, ${label(d)} • $hours';
      }
      d = DateUtils.addDaysToDate(d, 1);
    }
    return 'Tidak ada jadwal masuk berikutnya dalam periode ini.';
  }
}

class ScheduleCard extends StatefulWidget {
  const ScheduleCard(this.schedule, {super.key});
  final PklSchedule schedule;

  @override
  State<ScheduleCard> createState() => _ScheduleCardState();
}

class _ScheduleCardState extends State<ScheduleCard> {
  int offset = 0;
  bool expanded = false;

  @override
  void didUpdateWidget(ScheduleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.schedule, current = widget.schedule;
    if (old.start != current.start ||
        old.end != current.end ||
        old.today != current.today) {
      offset = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.schedule;
    final anchor = s.today.isBefore(s.start)
        ? s.start
        : s.today.isAfter(s.end)
        ? s.end
        : s.today;
    final monday = DateUtils.addDaysToDate(
      anchor,
      1 - anchor.weekday + offset * 7,
    );
    final sunday = DateUtils.addDaysToDate(monday, 6);
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_month_outlined, color: brandTeal),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(s.headline, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(s.working(s.today) ? 'Jam kerja ${s.hours}' : s.nextShift),
            const SizedBox(height: 4),
            Text(
              '${s.label(s.start)} ${s.start.year} – ${s.label(s.end)} ${s.end.year}\n'
              '${workDays(s.placement['work_days'])} • Radius ${s.placement['radius']} m',
              style: const TextStyle(color: mutedInk),
            ),
            TextButton.icon(
              onPressed: () => setState(() => expanded = !expanded),
              icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(expanded ? 'Tutup jadwal' : 'Lihat jadwal mingguan'),
            ),
            if (expanded) ...[
              const Divider(),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Minggu sebelumnya',
                    onPressed: monday.isAfter(s.start)
                        ? () => setState(() => offset--)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '${s.label(monday)} – ${s.label(sunday)} ${sunday.year}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Minggu berikutnya',
                    onPressed: sunday.isBefore(s.end)
                        ? () => setState(() => offset++)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              for (int i = 0; i < 7; i++)
                _row(s, DateUtils.addDaysToDate(monday, i)),
              if (offset != 0)
                TextButton(
                  onPressed: () => setState(() => offset = 0),
                  child: Text(
                    s.inPeriod(s.today)
                        ? 'Kembali ke minggu ini'
                        : 'Kembali ke jadwal awal',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(PklSchedule s, DateTime d) {
    final today = d == s.today;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
      decoration: BoxDecoration(
        color: today ? softSurface : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${PklSchedule.weekdays[d.weekday - 1]}, ${s.label(d)}',
              style: today
                  ? const TextStyle(
                      color: brandBlue,
                      fontWeight: FontWeight.bold,
                    )
                  : null,
            ),
          ),
          Expanded(
            child: Text(
              s.status(d),
              textAlign: TextAlign.end,
              style: TextStyle(color: s.working(d) ? brandTeal : mutedInk),
            ),
          ),
        ],
      ),
    );
  }
}
