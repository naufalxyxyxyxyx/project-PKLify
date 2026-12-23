import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pklify/api.dart';
import 'package:pklify/app_ui.dart';
import 'package:pklify/local_backend.dart';

import 'temporary_backend.dart';

import 'package:pklify/main.dart';
import 'package:sembast/sembast_memory.dart';

// Read a real local snapshot before entering the simulated widget clock.
class _WidgetBackend extends LocalBackend {
  _WidgetBackend(this.snapshot);
  final LocalJson snapshot;
  @override
  Future<LocalJson> call(
    String action,
    LocalJson d,
    String? token, [
    Uint8List? bytes,
    String? filename,
  ]) async => action == 'overview'
      ? snapshot
      : throw StateError('Unexpected action $action');
}

void main() {
  test('presentation labels do not replace real names', () {
    expect(accountLabel('Siswa Demo'), 'Siswa');
    expect(accountLabel('Guru Demo'), 'Guru Pembimbing');
    expect(accountLabel('Siswa Percobaan'), 'Siswa Percobaan');
    expect(workDays('1,2,3,4,5'), 'Senin–Jumat');
  });

  testWidgets('login is usable with keyboard and large text on small screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.5),
            viewInsets: EdgeInsets.only(bottom: 250),
          ),
          child: Login(onLogin: (_) {}),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Masuk ke PKLify'));
    await tester.tap(find.text('Masuk ke PKLify'));
    await tester.pumpAndSettle();
    expect(
      find.text('Isi identitas dan kata sandi untuk masuk.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final role in ['siswa', 'guru', 'admin']) {
    testWidgets('$role navigation preserves empty data and hides demo labels', (
      tester,
    ) async {
      final db = (await tester.runAsync(
        () => databaseFactoryMemory.openDatabase('ui-$role'),
      ))!;
      final previous = Api.local;
      final wasLocal = Api.localMode;
      Api.localMode = true;
      final backend = TemporaryBackend(open: () async => db);
      Api.local = backend;
      addTearDown(() async {
        Api.token = null;
        Api.localMode = wasLocal;
        Api.local = previous;
        await db.close();
      });
      final credentials = switch (role) {
        'siswa' => ('2026101301', TemporaryBackend.passwordFor('siswa')),
        'guru' => ('198701012026101301', TemporaryBackend.passwordFor('guru')),
        _ => ('admin', TemporaryBackend.passwordFor('admin')),
      };
      final result = (await tester.runAsync(
        () => Api.call('login', {
          'role': role,
          'identity': credentials.$1,
          'password': credentials.$2,
        }),
      ))!;
      Api.token = result['token'];
      Api.local = _WidgetBackend(
        (await tester.runAsync(() => Api.call('overview')))!,
      );
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Home(
            user: Map<String, dynamic>.from(result['user']),
            logout: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Demo'), findsNothing);
      expect(find.byType(MetricStrip), findsOneWidget);
      if (role == 'siswa') {
        await tester.scrollUntilVisible(
          find.text('Jurnal kegiatan').hitTestable(),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Jurnal kegiatan'));
        await tester.pumpAndSettle();
        expect(find.byType(ActivityForm), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      for (final label in [
        role == 'siswa' ? 'Riwayat' : 'Monitoring',
        role == 'admin'
            ? 'Kelola'
            : role == 'guru'
            ? 'Penilaian'
            : 'Nilai',
        'Profil',
      ]) {
        await tester.tap(find.widgetWithText(NavigationDestination, label));
        await tester.pumpAndSettle();
        expect(find.textContaining('Demo'), findsNothing);
        expect(tester.takeException(), isNull);
      }
      final overview = (await tester.runAsync(
        () => backend.call('overview', {}, Api.token),
      ))!;
      expect(overview['students'][0]['activities'], isEmpty);
      expect(overview['students'][0]['grade'], isNull);
    });
  }
}
