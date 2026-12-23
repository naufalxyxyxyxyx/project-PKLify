import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pklify/schedule_card.dart';
import 'package:pklify/main.dart';

void main() {
  const placement = {
    'start_date': '2026-10-01',
    'end_date': '2026-10-31',
    'work_days': '1,2,3,4,5',
    'holidays': '2026-10-19, 2026-10-20',
    'start_time': '08:00',
    'end_time': '16:00',
    'radius': 40,
    'guru_id': 2,
  };
  PklSchedule schedule(String today) => PklSchedule(placement, [
    {'tanggal': '2026-10-16', 'status': 'hadir'},
  ], today);
  test('Libur dan akhir pekan dilewati saat mencari jadwal masuk', () {
    final s = schedule('2026-10-17');
    expect(s.working(s.today), isFalse);
    expect(s.nextShift, contains('Rab, 21 Okt'));
    expect(s.status(DateTime(2026, 10, 19)), 'Hari libur');
    expect(s.status(DateTime(2026, 10, 16)), 'Hadir');
    expect(s.status(DateTime(2026, 10, 21)), '08:00–16:00');
  });
  test('Presensi hanya dalam periode termasuk hari kerja pertama', () {
    final s = schedule('2026-09-30');
    expect(s.working(s.today), isFalse);
    expect(s.working(s.start), isTrue);
    expect(s.working(DateTime(2026, 11, 2)), isFalse);
    expect(schedule('2026-11-02').headline, 'PKL sudah selesai');
  });
  testWidgets('Buka jadwal, pindah minggu, lalu kembali', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [ScheduleCard(schedule('2026-10-16'))]),
        ),
      ),
    );
    await t.tap(find.text('Lihat jadwal mingguan'));
    await t.pumpAndSettle();
    expect(find.text('Hadir'), findsOneWidget);
    await t.tap(find.byTooltip('Minggu berikutnya'));
    await t.pumpAndSettle();
    expect(find.text('Hari libur'), findsNWidgets(2));
    await t.ensureVisible(find.text('Kembali ke minggu ini'));
    await t.tap(find.text('Kembali ke minggu ini'));
    await t.pumpAndSettle();
    expect(find.text('Hadir'), findsOneWidget);
  });
  testWidgets(
    'Admin melihat jadwal lama dan tidak bisa mengosongkan hari kerja',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: PlacementForm(
            student: {
              'user': {'id': 3, 'nama': 'Siswa', 'identity': '123'},
              'placement': placement,
            },
            teachers: [
              {'id': 2, 'nama': 'Guru Uji', 'identity': '321'},
            ],
          ),
        ),
      );
      expect(find.textContaining('Guru Uji'), findsOneWidget);
      for (final label in ['Sen', 'Sel', 'Rab', 'Kam', 'Jum']) {
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }
      await t.scrollUntilVisible(
        find.text('Simpan penempatan'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('Simpan penempatan'));
      await t.pumpAndSettle();
      expect(find.text('Pilih minimal satu hari kerja.'), findsOneWidget);
    },
  );
}
