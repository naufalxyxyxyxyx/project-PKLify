import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'capture.dart';
import 'lazy_sections.dart';
import 'uploads.dart';
import 'locations.dart';
import 'app_ui.dart';
import 'schedule_card.dart';

typedef Json = Map<String, dynamic>;
List<Json> rows(dynamic v) => (v as List? ?? [])
    .map((e) => e is Json ? e : Map<String, dynamic>.from(e))
    .toList();
String day([DateTime? d]) =>
    (d ?? DateTime.now()).toIso8601String().substring(0, 10);
void main() {
  Api.localMode = const bool.fromEnvironment('LOCAL_DEMO');
  Api.supabaseMode = !Api.localMode && !const bool.hasEnvironment('API_BASE_URL');
  runApp(const PklifyApp());
}

const blue = brandBlue;

class PklifyApp extends StatefulWidget {
  const PklifyApp({super.key});
  @override
  State<PklifyApp> createState() => _AppState();
}

class _AppState extends State<PklifyApp> {
  Json? user;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PKLify',
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    home: user == null
        ? Login(onLogin: (u) => setState(() => user = u))
        : Home(
            user: user!,
            logout: () {
              Api.token = null;
              setState(() => user = null);
            },
          ),
  );
}

class Login extends StatefulWidget {
  const Login({super.key, required this.onLogin});
  final ValueChanged<Json> onLogin;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final id = TextEditingController(), pw = TextEditingController();
  String role = 'siswa';
  String? error;
  bool busy = false;
  bool showPassword = false;
  @override
  void dispose() {
    id.dispose();
    pw.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (id.text.trim().isEmpty || pw.text.isEmpty) {
      setState(() => error = 'Isi identitas dan kata sandi untuk masuk.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await Api.call('login', {
        'identity': id.text.trim(),
        'password': pw.text,
        'role': role,
      });
      if (mounted) {
        Api.token = r['token'];
        widget.onLogin(Map<String, dynamic>.from(r['user']));
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [brandBlue, brandTeal],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: brandBlue.withValues(alpha: .18),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.school_rounded,
                        size: 40,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'PKLify',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800),
                  ),
                  const Text(
                    'Teman perjalanan PKL kamu.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: mutedInk, height: 1.6),
                  ),
                  const SizedBox(height: 30),
                  const Text(
                    'Selamat datang kembali',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Pilih peran dan masuk untuk melanjutkan kegiatan.',
                    style: TextStyle(color: mutedInk, height: 1.5),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children:
                        const {
                              'siswa': 'Siswa',
                              'guru': 'Guru',
                              'admin': 'Admin',
                            }.entries
                            .map(
                              (entry) => ChoiceChip(
                                label: Text(entry.value),
                                selected: role == entry.key,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                onSelected: busy
                                    ? null
                                    : (_) => setState(() {
                                        role = entry.key;
                                        error = null;
                                      }),
                              ),
                            )
                            .toList(),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: id,
                    enabled: !busy,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.badge_outlined),
                      labelText: role == 'siswa'
                          ? 'NIS'
                          : role == 'guru'
                          ? 'NIP'
                          : 'Username admin',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: pw,
                    enabled: !busy,
                    obscureText: !showPassword,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      labelText: 'Kata sandi',
                      suffixIcon: IconButton(
                        tooltip: showPassword
                            ? 'Sembunyikan kata sandi'
                            : 'Lihat kata sandi',
                        icon: Icon(
                          showPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () =>
                            setState(() => showPassword = !showPassword),
                      ),
                    ),
                    onSubmitted: (_) {
                      if (!busy) login();
                    },
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error!,
                          style: const TextStyle(color: Color(0xFFF09A9A)),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: busy ? null : login,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (busy) ...[
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Flexible(
                          child: Text(
                            busy ? 'Memeriksa akun…' : 'Masuk ke PKLify',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (!busy) ...[
                          const SizedBox(width: 10),
                          const Icon(Icons.arrow_forward_rounded, size: 18),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Gunakan akun yang dibuat admin sekolah.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: mutedInk),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class Field {
  const Field(
    this.key,
    this.label, {
    this.value = '',
    this.lines = 1,
    this.optional = false,
    this.secret = false,
  });
  final String key, label, value;
  final int lines;
  final bool optional, secret;
}

class DataForm extends StatefulWidget {
  const DataForm({
    super.key,
    required this.title,
    required this.fields,
    required this.submit,
    this.description = '',
  });
  final String title, description;
  final List<Field> fields;
  final Future<void> Function(Json) submit;
  @override
  State<DataForm> createState() => _DataFormState();
}

class _DataFormState extends State<DataForm> {
  late final c = {
    for (final f in widget.fields) f.key: TextEditingController(text: f.value),
  };
  late final secretVisibility = {
    for (final f in widget.fields.where((f) => f.secret)) f.key: false,
  };
  bool busy = false;
  String? error;
  @override
  void dispose() {
    for (final v in c.values) {
      v.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (widget.fields.any(
      (f) => !f.optional && c[f.key]!.text.trim().isEmpty,
    )) {
      setState(() => error = 'Lengkapi kolom wajib.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.submit(c.map((k, v) => MapEntry(k, v.text)));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(widget.description),
          ),
        ...widget.fields.map(
          (f) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: TextField(
              controller: c[f.key],
              enabled: !busy,
              maxLines: f.lines,
              obscureText: f.secret && !(secretVisibility[f.key] ?? false),
              decoration: InputDecoration(
                labelText: f.label,
                suffixIcon: f.secret
                    ? IconButton(
                        tooltip: secretVisibility[f.key] == true
                            ? 'Sembunyikan kata sandi'
                            : 'Lihat kata sandi',
                        icon: Icon(
                          secretVisibility[f.key] == true
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () => setState(
                          () => secretVisibility[f.key] =
                              !(secretVisibility[f.key] ?? false),
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ),
        if (error != null)
          Text(error!, style: const TextStyle(color: Color(0xFFF09A9A))),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Menyimpan…' : 'Simpan'),
        ),
      ],
    ),
  );
}

class Home extends StatefulWidget {
  const Home({super.key, required this.user, required this.logout});
  final Json user;
  final VoidCallback logout;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Json? data;
  String? error;
  bool loading = true;
  bool backupBusy = false;
  int index = 0;
  Future<void>? _refreshInFlight;
  DateTime? _lastRefresh;
  List<Json> _students = [];
  List<Json> _activities = [];
  bool get student => widget.user['role'] == 'siswa';
  bool get admin => widget.user['role'] == 'admin';
  List<Json> get students => _students;
  List<Json> get acts => _activities;
  String get scheduleDate => Api.localMode
      ? day()
      : (data?['server_time'] as String? ?? day()).substring(0, 10);
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh({bool force = true}) {
    if (_refreshInFlight != null) return _refreshInFlight!;
    if (!force &&
        _lastRefresh != null &&
        DateTime.now().difference(_lastRefresh!) <
            const Duration(seconds: 30)) {
      return Future.value();
    }
    return _refreshInFlight = _loadOverview().whenComplete(
      () => _refreshInFlight = null,
    );
  }

  Future<void> _loadOverview() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await Api.call('overview');
      if (!mounted) return;
      final nextStudents = rows(r['students']);
      final nextActivities =
          nextStudents
              .expand(
                (s) => rows(s['activities']).map(
                  (a) => {
                    ...a,
                    'student_name': accountLabel(s['user']['nama']),
                  },
                ),
              )
              .toList()
            ..sort(
              (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
            );
      setState(() {
        data = r;
        _students = nextStudents;
        _activities = nextActivities;
        _lastRefresh = DateTime.now();
      });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit(Widget page) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (changed == true && mounted) {
      // A request started before editing must not hide the newly saved data.
      await _refreshInFlight;
      if (mounted) await refresh();
    }
  }

  Future<void> logout() async {
    try {
      await Api.call('logout');
    } catch (_) {}
    if (mounted) widget.logout();
  }

  Future<void> exportLocalBackup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Simpan salinan data?'),
        content: const Text(
          'Berkas cadangan berisi akun, aktivitas, nilai, dan lampiran. '
          'Simpan di tempat aman dan jangan bagikan kepada orang lain.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await Api.call('backup_export');
      final bytes = result['bytes'] as Uint8List;
      final saved = await FilePicker.saveFile(
        fileName: 'pklify-cadangan-${day()}.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (!mounted || saved == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadangan PKLify berhasil disimpan.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> restoreLocalBackup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pulihkan cadangan?'),
        content: const Text(
          'Data lokal saat ini akan diganti oleh isi berkas cadangan. '
          'Pastikan kamu sudah mengekspor cadangan terbaru sebelum melanjutkan. '
          'Setelah berhasil, kamu akan diminta masuk kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Pilih berkas'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => backupBusy = true);
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Pilih cadangan PKLify',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (!mounted || picked.isEmpty) return;
      final file = picked.first;
      final fileSize = await file.length();
      if (fileSize == null || fileSize > 60 * 1024 * 1024) {
        throw ApiError(
          'Berkas tidak dapat dibaca atau ukurannya terlalu besar.',
        );
      }
      final bytes = await file.readAsBytes();
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw ApiError('Format berkas cadangan tidak valid.');
      }
      await Api.call('backup_restore', {'backup': decoded});
      if (mounted) widget.logout();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => backupBusy = false);
    }
  }

  Future<void> openNotifications() async {
    final notifications = rows(data?['notifications']);
    final unread = (data?['unread_notifications'] as num?)?.toInt() ?? 0;
    String title(Json item) => switch (item['action']) {
      'pemeriksaan' => 'Aktivitas diperiksa guru',
      'location_review' => 'Pengajuan tempat PKL diperiksa',
      'penempatan_diubah' => 'Penempatan PKL diperbarui',
      'nilai_diterbitkan' => 'Nilai akhir diterbitkan',
      'activity' => 'Aktivitas siswa baru',
      'location_request' => 'Pengajuan tempat PKL baru',
      'location_set' => 'Titik tempat PKL diperbarui',
      'akun_dibuat' => 'Akun baru dibuat',
      _ => 'Pembaruan PKLify',
    };
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .68,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text(
                  'Pemberitahuan',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
              Expanded(
                child: notifications.isEmpty
                    ? const Center(
                        child: EmptyState(
                          'Belum ada pemberitahuan',
                          'Pembaruan kegiatan PKL akan muncul di sini.',
                        ),
                      )
                    : ListView.separated(
                        itemCount: notifications.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final item = notifications[i];
                          final studentName = item['student_name'];
                          final actor = accountLabel(item['nama']);
                          return ListTile(
                            leading: Icon(
                              item['unread'] == true
                                  ? Icons.notifications_active_outlined
                                  : Icons.notifications_none_rounded,
                              color: item['unread'] == true
                                  ? brandBlue
                                  : mutedInk,
                            ),
                            title: Text(title(item)),
                            subtitle: Text(
                              [
                                if (studentName != null)
                                  accountLabel(studentName),
                                if (actor.isNotEmpty) actor,
                                '${item['detail'] ?? ''}',
                                '${item['created_at'] ?? ''}',
                              ].join(' • '),
                            ),
                            isThreeLine: true,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || unread == 0 || !(Api.localMode || Api.supabaseMode)) return;
    try {
      await Api.call('mark_notifications_read', {
        if (Api.supabaseMode && notifications.isNotEmpty)
          'through': notifications.first['id'],
      });
      await refresh();
    } catch (_) {
      // Keep the badge visible if marking the notices as read fails.
    }
  }

  Future<void> confirmLogout() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Kamu bisa masuk kembali untuk melanjutkan kegiatan PKL.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) await logout();
  }

  Future<void> openLocation(Json s) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPage(student: s, role: widget.user['role']),
      ),
    );
    if (mounted) await refresh();
  }

  Widget tile(String title, String text, {VoidCallback? tap}) => Card(
    child: ListTile(
      title: Text(title),
      subtitle: Text(text),
      trailing: tap == null ? null : const Icon(Icons.chevron_right),
      onTap: tap,
    ),
  );
  Widget heading(String s) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      s,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
    ),
  );
  Widget banner(String title, String text) => WelcomeCard(title, text);
  Widget activityTile(Json a) => Card(
    child: InkWell(
      onTap: () => edit(
        ActivityDetail(
          activity: a,
          teacher: !student && !admin,
          canRevise: student,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${a['title']}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              '${a['student_name'] ?? ''} • ${a['tanggal']} • ${a['kind']}',
              style: const TextStyle(fontSize: 12, color: mutedInk),
            ),
            const SizedBox(height: 10),
            StatusLabel('${a['status']}'),
          ],
        ),
      ),
    ),
  );
  List<Widget> dashboard() {
    final a = acts;
    if (student) {
      if (students.isEmpty) {
        return [
          const EmptyState(
            'Data siswa belum tersedia',
            'Muat ulang atau hubungi admin untuk memeriksa akun.',
          ),
        ];
      }
      final s = students.first;
      final p = s['placement'];
      final schedule = p == null ? null : PklSchedule(p, rows(s['calendar']), scheduleDate);
      return [
        banner(
          'Halo, ${accountLabel(widget.user['nama'])} 👋',
          p == null
              ? 'Penempatan belum diatur admin.'
              : '${p['tempat']}\nPembimbing: ${accountLabel(p['guru'])}',
        ),
        MetricStrip([
          (
            '${rows(s['calendar']).where((r) => r['status'] == 'hadir').length}',
            'Hari hadir',
          ),
          ('${a.where((r) => r['kind'] == 'jurnal').length}', 'Jurnal'),
          ('${a.where((r) => r['kind'] == 'izin').length}', 'Izin'),
        ]),
        if (schedule != null) ScheduleCard(schedule),
        if (p?['latitude'] == null)
          tile(
            'Lokasi belum ditentukan',
            'Ajukan tempat PKL melalui halaman Profil. Sebelum disetujui, presensi diajukan sebagai kendala.',
            tap: () => openLocation(s),
          ),
        heading('Aktivitas'),
        LayoutBuilder(
          builder: (context, bounds) {
            final single =
                bounds.maxWidth < 330 ||
                MediaQuery.textScalerOf(context).scale(14) > 22;
            const actions = [
              (
                'masuk',
                'Presensi masuk',
                'Mulai hari dengan foto dan lokasi',
                Icons.login_rounded,
              ),
              (
                'pulang',
                'Presensi pulang',
                'Catat waktu selesai kegiatan',
                Icons.logout_rounded,
              ),
              (
                'jurnal',
                'Jurnal kegiatan',
                'Ceritakan yang kamu pelajari',
                Icons.edit_note_rounded,
              ),
              (
                'izin',
                'Pengajuan izin',
                'Kirim alasan dan foto bukti',
                Icons.event_note_rounded,
              ),
              (
                'dokumentasi',
                'Dokumentasi kegiatan',
                'Abadikan kegiatan lewat kamera',
                Icons.camera_alt_outlined,
              ),
            ];
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: actions
                  .map(
                    (action) => SizedBox(
                      width: single
                          ? bounds.maxWidth
                          : (bounds.maxWidth - 12) / 2,
                      child: ActionCard(
                        title: action.$2,
                        subtitle: action.$3,
                        icon: action.$4,
                        color: ['pulang', 'izin'].contains(action.$1)
                            ? brandTeal
                            : blue,
                        onTap: () {
                          if (action.$1 == 'masuk' || action.$1 == 'pulang') {
                            if (schedule != null && scheduleDate != day(schedule.today)) {
                              refresh();
                              return;
                            }
                            if (schedule == null || !schedule.working(schedule.today)) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text(schedule == null
                                    ? 'Hubungi admin untuk mengatur penempatan PKL.'
                                    : '${schedule.headline}. ${schedule.nextShift}'),
                              ));
                              return;
                            }
                          }
                          edit(ActivityForm(kind: action.$1, placement: p));
                        },
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
        heading('Aktivitas terbaru'),
        if (a.isEmpty)
          const EmptyState(
            'Belum ada kegiatan',
            'Mulai dengan presensi atau tulis jurnal pertamamu.',
          ),
        ...a.take(3).map(activityTile),
      ];
    }
    return [
      banner(
        'Halo, ${accountLabel(widget.user['nama'])} 👋',
        admin
            ? 'Kelola akun dan penempatan PKL.'
            : 'Dashboard guru • siswa bimbingan Anda',
      ),
      MetricStrip([
        ('${students.length}', admin ? 'Siswa terdaftar' : 'Siswa bimbingan'),
        ('${a.length}', 'Aktivitas'),
        ('${a.where((r) => r['status'] == 'menunggu').length}', 'Menunggu'),
      ]),
      heading('Perlu perhatian'),
      tile(
        '${a.where((r) => r['kind'] == 'jurnal' && r['status'] == 'menunggu').length} jurnal menunggu',
        'Periksa dan berikan umpan balik',
        tap: () => setState(() => index = 1),
      ),
      tile(
        '${a.where((r) => r['kind'] == 'izin' && r['status'] == 'menunggu').length} izin menunggu',
        'Periksa foto bukti pengajuan',
        tap: () => setState(() => index = 1),
      ),
      tile(
        '${a.where((r) => ['masuk', 'pulang'].contains(r['kind']) && r['status'] == 'menunggu').length} kendala presensi',
        'Periksa lokasi, foto, dan alasan siswa',
        tap: () => setState(() => index = 1),
      ),
      heading('Lokasi PKL siswa'),
      ...students.map(
        (s) => tile(
          accountLabel(s['user']['nama']),
          '${rows(s['locations']).where((r) => r['status'] == 'menunggu').length} pengajuan menunggu • ${s['placement']?['tempat'] ?? 'Belum diatur'}',
          tap: () => openLocation(s),
        ),
      ),
      heading('Aktivitas terbaru'),
      if (a.isEmpty)
        const EmptyState(
          'Belum ada aktivitas siswa.',
          'Kegiatan siswa akan muncul di sini setelah dikirim.',
        ),
      ...a.take(5).map(activityTile),
    ];
  }

  Widget history() {
    final calendar = student && students.isNotEmpty
        ? rows(students.first['calendar'])
        : <Json>[];
    final audit = student && students.isNotEmpty
        ? rows(students.first['audit'])
        : <Json>[];
    return LazySections(
      storageKey: 'history',
      sections: [
        if (!student)
          LazySection(students.length, (_, i) {
            final s = students[i];
            return tile(
              '${accountLabel(s['user']['nama'])} • ${s['user']['identity']}',
              '${s['placement']?['tempat'] ?? 'Belum ada penempatan'}\n${(s['activities'] as List).length} aktivitas',
              tap: () => edit(StudentDetail(student: s, teacher: !admin, today: scheduleDate)),
            );
          }),
        LazySection.single(
          heading(student ? 'Riwayat aktivitas saya' : 'Aktivitas siswa'),
        ),
        if (acts.isEmpty)
          LazySection.single(
            const EmptyState(
              'Belum ada aktivitas tersimpan.',
              'Riwayat dan hasil pemeriksaan akan tampil di sini.',
            ),
          ),
        LazySection(acts.length, (_, i) => activityTile(acts[i])),
        if (student) ...[
          LazySection.single(heading('Rekap hari kerja')),
          if (calendar.isEmpty)
            LazySection.single(const Text('Belum ada hari PKL yang berjalan.')),
          LazySection(
            calendar.length,
            (_, i) => tile(calendar[i]['tanggal'], calendar[i]['status']),
          ),
          LazySection.single(heading('Catatan perubahan')),
          LazySection(audit.length, (_, i) {
            final r = audit[i];
            return tile(
              r['action'],
              '${r['created_at']} • ${accountLabel(r['nama'])}\n${r['detail']}',
            );
          }),
        ],
      ],
    );
  }

  List<Widget> grades() {
    if (student) {
      if (students.isEmpty) {
        return [
          const EmptyState(
            'Data siswa belum tersedia',
            'Muat ulang untuk melihat penilaian.',
          ),
        ];
      }
      final g = students.first['grade'];
      return g == null
          ? [
              banner(
                'Belum ada nilai akhir',
                'Guru belum menerbitkan nilai Anda.',
              ),
            ]
          : [
              banner(
                'Nilai akhir: ${g['final_score']}',
                'Diterbitkan ${g['published_at']}',
              ),
              tile('Kehadiran • 20%', '${g['attendance_score']}'),
              tile('Kualitas jurnal • 30%', '${g['journal_score']}'),
              tile('Kinerja dan sikap • 50%', '${g['performance_score']}'),
              tile('Catatan guru', '${g['note']}'),
            ];
    }
    return [
      banner(
        'Penilaian akhir PKL',
        'Guru memberi nilai, sistem menghitung. Terbitkan setelah periode PKL selesai.',
      ),
      const Text(
        'Bobot: kehadiran 20%, jurnal 30%, kinerja dan sikap 50%. Izin disetujui dikeluarkan dari pembagi kehadiran. Hari kerja yang belum selesai belum dihitung.',
      ),
      if (students.isEmpty) const Text('Belum ada siswa bimbingan.'),
      ...students.map(
        (s) => tile(
          accountLabel(s['user']['nama']),
          s['grade'] == null
              ? 'Belum dinilai'
              : s['grade']['published_at'] == null
              ? 'Draf • belum diterbitkan'
              : 'Diterbitkan • ${s['grade']['final_score']}',
          tap: () => edit(GradeForm(student: s)),
        ),
      ),
    ];
  }

  List<Widget> manage() => [
    FilledButton.icon(
      onPressed: () => edit(
        DataForm(
          title: 'Buat akun',
          description: 'Peran siswa memakai NIS; guru memakai NIP. Setelah membuat siswa, atur penempatannya.',
          fields: const [
            Field('role', 'Peran: siswa / guru', value: 'siswa'),
            Field('nama', 'Nama lengkap'),
            Field('identity', 'NIS / NIP'),
            Field('password', 'Kata sandi minimal 8 karakter', secret: true),
          ],
          submit: (d) async {
            await Api.call('create_user', d);
          },
        ),
      ),
      icon: const Icon(Icons.person_add),
      label: const Text('Buat akun siswa / guru'),
    ),
    heading('Penempatan siswa'),
    ...students.map(
      (s) => tile(
        '${accountLabel(s['user']['nama'])} • ${s['user']['identity']}',
        '${s['placement']?['tempat'] ?? 'Belum diatur'}',
        tap: () =>
            edit(PlacementForm(student: s, teachers: rows(data?['teachers']))),
      ),
    ),
    heading('Guru terdaftar'),
    ...rows(data?['teachers'])
        .map((t) => tile(accountLabel(t['nama']), t['identity'])),
  ];
  List<Widget> profile() {
    final s = student && students.isNotEmpty ? students.first : null;
    final p = s?['placement'];
    final requests = rows(s?['locations']);
    final latest = requests.isEmpty ? null : requests.first;
    final latestRequest = latest ?? <String, dynamic>{};
    final proposed = [
      'menunggu',
      'perlu_revisi',
    ].contains(latestRequest['status']);
    final rejected = latestRequest['status'] == 'ditolak';
    final hasActive = p?['latitude'] != null && p?['longitude'] != null;
    final place = proposed
        ? latestRequest['tempat']
        : rejected
        ? 'Pengajuan ditolak'
        : hasActive
        ? p['tempat']
        : null;
    final status = proposed
        ? latestRequest['status'] == 'menunggu'
              ? 'Menunggu persetujuan guru'
              : 'Perlu perbaikan'
        : rejected
        ? 'Pengajuan ditolak'
        : hasActive
        ? 'Disetujui'
        : 'Belum mengajukan';
    return [
      ProfileIdentityCard(
        name: accountLabel(widget.user['nama']),
        role: student
            ? 'Siswa'
            : admin
            ? 'Admin Sekolah'
            : 'Guru Pembimbing',
        identity:
            '${student
                ? 'NIS'
                : admin
                ? 'Username'
                : 'NIP'}: ${widget.user['identity']}',
        icon: student
            ? Icons.school_rounded
            : admin
            ? Icons.admin_panel_settings_rounded
            : Icons.supervisor_account_rounded,
      ),
      if (admin && Api.localMode) ...[
        heading('Cadangan data'),
        const Text(
          'Simpan salinan data PKLify beserta lampiran ke berkas JSON.',
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: loading || backupBusy ? null : exportLocalBackup,
          icon: const Icon(Icons.download_rounded),
          label: const Text('Ekspor cadangan lokal'),
        ),
        OutlinedButton.icon(
          onPressed: loading || backupBusy ? null : restoreLocalBackup,
          icon: const Icon(Icons.restore_rounded),
          label: Text(backupBusy ? 'Memulihkan…' : 'Pulihkan dari cadangan'),
        ),
      ],
      if (student) ...[
        heading('Tempat PKL'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.business_rounded, color: brandTeal, size: 30),
                const SizedBox(height: 12),
                Text(
                  s == null
                      ? 'Data tempat PKL belum dimuat'
                      : place == null
                      ? 'Tempat PKL belum diisi'
                      : 'Tempat PKL: $place',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Status: $status',
                  style: const TextStyle(
                    color: brandTeal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (p != null) ...[
                  const Divider(height: 28),
                  Text(
                    'Pembimbing: ${accountLabel(p['guru'])}',
                    style: const TextStyle(height: 1.5),
                  ),
                  Text(
                    '${workDays(p['work_days'])} • ${p['start_time']}–${p['end_time']}',
                    style: const TextStyle(color: mutedInk, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
      if (student && s != null) ...[
        if (proposed && '${latestRequest['alamat'] ?? ''}'.isNotEmpty)
          Text('Alamat pengajuan: ${latestRequest['alamat']}'),
        if (rejected && '${latestRequest['feedback'] ?? ''}'.isNotEmpty)
          Text('Alasan penolakan: ${latestRequest['feedback']}'),
        if (proposed && latestRequest['status'] == 'perlu_revisi')
          Text('Catatan guru: ${latestRequest['feedback'] ?? ''}'),
        if (proposed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              hasActive
                  ? 'Lokasi presensi yang masih aktif: ${p['tempat']}. Pengajuan baru belum menggantikannya.'
                  : 'Tempat yang diajukan belum menjadi titik presensi aktif. Tunggu persetujuan guru.',
            ),
          ),
        FilledButton.icon(
          onPressed: loading ? null : () => openLocation(s),
          icon: const Icon(Icons.business_outlined),
          label: Text(
            latest?['status'] == 'menunggu'
                ? 'Lihat pengajuan tempat PKL'
                : latest?['status'] == 'perlu_revisi'
                ? 'Perbaiki pengajuan tempat PKL'
                : latest?['status'] == 'ditolak'
                ? 'Ajukan ulang tempat PKL'
                : hasActive
                ? 'Detail dan perubahan tempat PKL'
                : 'Ajukan tempat PKL',
          ),
        ),
        if (p == null)
          const Text(
            'Admin perlu menetapkan guru pembimbing dan jadwal agar pengajuan bisa dikirim.',
          ),
      ],
      heading('Ruang kerjamu'),
      ProfileMenuItem(
        icon: student ? Icons.history_rounded : Icons.groups_rounded,
        title: student ? 'Kegiatan saya' : 'Siswa dan kegiatan',
        subtitle: student
            ? 'Lihat riwayat dan catatan pembimbing'
            : 'Pantau perkembangan siswa bimbingan',
        onTap: () {
          setState(() => index = 1);
          refresh(force: false);
        },
      ),
      ProfileMenuItem(
        icon: admin
            ? Icons.manage_accounts_rounded
            : Icons.workspace_premium_rounded,
        title: admin
            ? 'Pengaturan akun dan penempatan'
            : student
            ? 'Hasil penilaian'
            : 'Penilaian siswa',
        subtitle: admin
            ? 'Kelola siswa, guru, dan jadwal PKL'
            : student
            ? 'Lihat nilai yang sudah diterbitkan'
            : 'Periksa dan terbitkan nilai akhir',
        onTap: () {
          setState(() => index = 2);
          refresh(force: false);
        },
      ),
      Card(
        child: ExpansionTile(
          key: const PageStorageKey<String>('profile-about-pklify'),
          leading: const Icon(Icons.info_outline_rounded, color: brandBlue),
          title: const Text(
            'Tentang PKLify',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          subtitle: const Text(
            'Informasi aplikasi dan penyimpanan',
            style: TextStyle(fontSize: 12),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              Api.localMode
                  ? 'PKLify membantu mencatat kegiatan, presensi, dan penilaian PKL. Data saat ini tersimpan di perangkat ini dan belum tersinkron ke perangkat lain. Jangan hapus data aplikasi atau situs jika riwayat masih dibutuhkan.'
                  : 'PKLify membantu mencatat kegiatan, presensi, dan penilaian PKL. Gunakan koneksi internet untuk mengirim dan melihat pembaruan kegiatan.',
              style: const TextStyle(height: 1.6),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: confirmLogout,
        icon: const Icon(Icons.logout_rounded),
        label: const Text('Keluar dari akun'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final labels = admin
        ? ['Beranda', 'Monitoring', 'Kelola', 'Profil']
        : student
        ? ['Beranda', 'Riwayat', 'Nilai', 'Profil']
        : ['Beranda', 'Monitoring', 'Penilaian', 'Profil'];
    final content = index == 3
        ? profile()
        : data == null
        ? <Widget>[]
        : index == 0
        ? dashboard()
        : index == 1
        ? <Widget>[]
        : admin
        ? manage()
        : grades();
    return Scaffold(
      appBar: AppBar(
        title: Text('PKLify • ${labels[index]}'),
        actions: [
          IconButton(
            onPressed: loading ? null : openNotifications,
            tooltip: 'Pemberitahuan',
            icon: Badge(
              isLabelVisible: (data?['unread_notifications'] ?? 0) > 0,
              label: Text('${data?['unread_notifications'] ?? 0}'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          IconButton(
            onPressed: loading ? null : refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang',
          ),
        ],
      ),
      body: Column(
        children: [
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            MaterialBanner(
              content: Text(error!),
              actions: [
                TextButton(onPressed: refresh, child: const Text('Coba lagi')),
                TextButton(onPressed: logout, child: const Text('Login ulang')),
              ],
            ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: RefreshIndicator(
                  onRefresh: refresh,
                  child: index == 1 && data != null
                      ? history()
                      : ListView(
                          key: PageStorageKey('home-$index'),
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(20),
                          children: content,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (v) {
          if (v == index) return;
          setState(() => index = v);
          if (v != 3 || student) refresh(force: false);
        },
        destinations: List.generate(
          4,
          (i) => NavigationDestination(
            icon: Icon(
              [
                Icons.home_outlined,
                Icons.history,
                Icons.assignment_outlined,
                Icons.person_outline,
              ][i],
            ),
            label: labels[i],
          ),
        ),
      ),
    );
  }
}

class PlacementForm extends StatefulWidget {
  const PlacementForm({super.key, required this.student, required this.teachers});
  final Json student;
  final List<Json> teachers;

  @override
  State<PlacementForm> createState() => _PlacementFormState();
}

class _PlacementFormState extends State<PlacementForm> {
  late final Json placement = widget.student['placement'] as Json? ?? {};
  late String? teacher = widget.teachers.any(
    (t) => '${t['id']}' == '${placement['guru_id']}',
  ) ? '${placement['guru_id']}' : null;
  late DateTime start = DateTime.tryParse('${placement['start_date']}') ??
      DateUtils.dateOnly(DateTime.now());
  late DateTime end = DateTime.tryParse('${placement['end_date']}') ??
      start.add(const Duration(days: 90));
  late final days = '${placement['work_days'] ?? '1,2,3,4,5'}'
      .split(',').map(int.tryParse).whereType<int>().toSet();
  late final holidays = '${placement['holidays'] ?? ''}'
      .split(RegExp(r'[\s,]+')).where((s) => s.isNotEmpty).toSet();
  late String arrival = '${placement['start_time'] ?? '08:00'}'.substring(0, 5);
  late String departure = '${placement['end_time'] ?? '16:00'}'.substring(0, 5);
  String reason = '';
  bool saving = false;
  String? error;

  String dateLabel(DateTime date) => day(date).split('-').reversed.join('/');

  Future<void> pickDate({required bool first}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: first ? start : end,
      firstDate: first ? DateTime(1900) : start,
      lastDate: DateTime(2200),
      helpText: first ? 'Tanggal mulai PKL' : 'Tanggal selesai PKL',
      cancelText: 'Batal', confirmText: 'Pilih',
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (first) {
        start = selected;
        if (end.isBefore(start)) end = start;
      } else {
        end = selected;
      }
    });
  }

  Future<void> addHoliday() async {
    final selected = await showDatePicker(
      context: context, firstDate: start, lastDate: end, initialDate: start,
      helpText: 'Pilih hari libur', cancelText: 'Batal', confirmText: 'Tambah',
    );
    if (mounted && selected != null) setState(() => holidays.add(day(selected)));
  }

  Future<void> pickTime(bool entering) async {
    final parts = (entering ? arrival : departure).split(':');
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts.first), minute: int.parse(parts.last)),
      helpText: entering ? 'Jam masuk' : 'Jam pulang',
      cancelText: 'Batal', confirmText: 'Pilih',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || selected == null) return;
    final value = '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (entering) {
        arrival = value;
      } else {
        departure = value;
      }
    });
  }

  String? get problem {
    if (teacher == null) return 'Pilih guru pembimbing.';
    if (end.difference(start).inDays > 732) return 'Periode PKL maksimal dua tahun.';
    if (days.isEmpty) return 'Pilih minimal satu hari kerja.';
    if (arrival.compareTo(departure) >= 0) return 'Jam pulang harus setelah jam masuk.';
    if (holidays.any((h) => h.compareTo(day(start)) < 0 || h.compareTo(day(end)) > 0)) {
      return 'Hapus tanggal libur di luar periode PKL atau ubah periode.';
    }
    if (reason.trim().isEmpty) return 'Isi alasan penempatan atau perubahan.';
    return null;
  }

  Future<void> save() async {
    if (saving) return;
    final message = problem;
    if (message != null) {
      setState(() => error = message);
      return;
    }
    final changedTeacher = placement.isNotEmpty && '${placement['guru_id']}' != teacher;
    if (placement.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Simpan perubahan penempatan?'),
          content: Text(
            '${changedTeacher ? "Pergantian guru membatalkan pengajuan lokasi yang masih menunggu. " : ""}'
            'Nilai yang sudah terbit akan kembali ke draf.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await Api.call('placement', {
        'siswa_id': widget.student['user']['id'],
        'guru_id': teacher,
        'start_date': day(start), 'end_date': day(end),
        'work_days': (days.toList()..sort()).join(','),
        'start_time': arrival, 'end_time': departure,
        'holidays': (holidays.toList()..sort()).join(','),
        'reason': reason.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = '$e';
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const names = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    final user = widget.student['user'];
    return Scaffold(
      appBar: AppBar(title: const Text('Penempatan PKL')),
      body: AbsorbPointer(
        absorbing: saving,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(accountLabel(user['nama']), style: Theme.of(context).textTheme.titleLarge),
            Text('NIS ${user['identity']}'),
            const SizedBox(height: 20),
            if (widget.teachers.isEmpty)
              const Text('Buat akun guru terlebih dahulu untuk mengatur penempatan.')
            else
              DropdownButtonFormField<String>(
                initialValue: teacher,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Guru pembimbing'),
                items: [
                  for (final t in widget.teachers)
                    DropdownMenuItem(
                      value: '${t['id']}',
                      child: Text('${accountLabel(t['nama'])} • ${t['identity']}',
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setState(() => teacher = value),
              ),
            const SizedBox(height: 16),
            Card(child: Column(children: [
              for (final first in [true, false])
                ListTile(
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: Text(first ? 'Mulai PKL' : 'Selesai PKL'),
                  trailing: Text(dateLabel(first ? start : end)),
                  onTap: () => pickDate(first: first),
                ),
            ])),
            Text('Hari kerja', style: Theme.of(context).textTheme.titleMedium),
            Wrap(spacing: 6, children: [
              for (int i = 1; i <= 7; i++)
                FilterChip(
                  label: Text(names[i - 1]),
                  selected: days.contains(i),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      days.add(i);
                    } else {
                      days.remove(i);
                    }
                  }),
                ),
            ]),
            const SizedBox(height: 12),
            Card(child: Column(children: [
              for (final entering in [true, false])
                ListTile(
                  leading: const Icon(Icons.schedule),
                  title: Text(entering ? 'Jam masuk' : 'Jam pulang'),
                  trailing: Text(entering ? arrival : departure),
                  onTap: () => pickTime(entering),
                ),
            ])),
            const Text('Tanggal libur tidak dihitung sebagai hari kerja.'),
            Wrap(spacing: 8, children: [
              for (final h in (holidays.toList()..sort()))
                InputChip(
                  label: Text(h.split('-').reversed.join('/')),
                  onDeleted: () => setState(() => holidays.remove(h)),
                ),
              ActionChip(
                avatar: const Icon(Icons.add),
                label: const Text('Tambah hari libur'),
                onPressed: addHoliday,
              ),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              initialValue: reason,
              onChanged: (value) => reason = value,
              decoration: const InputDecoration(labelText: 'Alasan penempatan atau perubahan'),
              maxLines: 2,
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: saving || widget.teachers.isEmpty ? null : save,
              child: Text(saving ? 'Menyimpan…' : 'Simpan penempatan'),
            ),
          ],
        ),
      ),
    );
  }
}

class ActivityForm extends StatefulWidget {
  const ActivityForm({
    super.key,
    required this.kind,
    this.placement,
    this.existing,
  });
  final String kind;
  final Json? placement, existing;
  @override
  State<ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<ActivityForm> {
  bool get attendance => ['masuk', 'pulang'].contains(widget.kind);
  late final title = TextEditingController(
    text:
        widget.existing?['title'] ??
        (attendance ? 'Presensi ${widget.kind}' : ''),
  );
  late final body = TextEditingController(text: widget.existing?['body'] ?? '');
  late final learned = TextEditingController(
    text: widget.existing?['learned'] ?? '',
  );
  late final obstacles = TextEditingController(
    text: widget.existing?['obstacles'] ?? '',
  );
  late final date = TextEditingController(
    text: widget.existing?['tanggal'] ?? day(),
  );
  final end = TextEditingController(text: day());
  Uint8List? bytes;
  String? filename, error;
  CaptureResult? capture;
  bool busy = false, exception = false;
  @override
  void dispose() {
    for (final c in [title, body, learned, obstacles, date, end]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pick() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: widget.kind == 'izin'
            ? ['jpg', 'jpeg', 'png', 'webp']
            : ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png', 'webp'],
      );
      if (files.isEmpty) return;
      final length = files.first.lengthSync();
      if (length != null && length > maxUploadBytes) {
        throw ApiError('Maksimal ukuran file 5 MB.');
      }
      if (!mounted) return;
      final content = await readUpload(files.first.readAsByteStream());
      if (mounted) {
        setState(() {
          bytes = content;
          filename = files.first.name;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> camera() async {
    final result = await Navigator.push<CaptureResult>(
      context,
      MaterialPageRoute(
        builder: (_) => CapturePage(
          placement: widget.placement,
          locationRequired: attendance,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        capture = result;
        bytes = result.bytes;
        filename = 'foto.jpg';
        error = null;
      });
    }
  }

  Future<void> send() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (title.text.trim().isEmpty) throw ApiError('Judul wajib diisi.');
      if (attendance && capture == null) {
        throw ApiError('Ambil foto dan lokasi terlebih dahulu.');
      }
      if ((attendance ||
              widget.kind == 'izin' ||
              widget.kind == 'dokumentasi') &&
          bytes == null) {
        throw ApiError('Foto wajib dilampirkan.');
      }
      final p = capture?.position;
      await Api.call(
        widget.existing == null ? 'activity' : 'revise',
        {
          'kind': widget.kind,
          'title': title.text,
          'body': body.text,
          'tanggal': date.text,
          'end_date': end.text,
          'learned': learned.text,
          'obstacles': obstacles.text,
          if (widget.existing != null) 'id': widget.existing!['id'],
          if (p != null) ...{
            'latitude': p.latitude,
            'longitude': p.longitude,
            'accuracy': p.accuracy,
            'captured_at': p.timestamp.toUtc().toIso8601String(),
            'mocked': '${p.isMocked}',
          },
          if (exception) 'exception': '1',
        },
        bytes,
        filename,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Aktivitas tersimpan. Lihat status di riwayat.'),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(TextEditingController c, String text, [int lines = 1]) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c,
          enabled: !busy,
          maxLines: lines,
          decoration: InputDecoration(labelText: text),
        ),
      );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${widget.existing == null ? 'Kirim' : 'Revisi'} ${widget.kind}',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (attendance)
          const Text(
            'Foto langsung dari kamera. Waktu ditetapkan server. Radius dan akurasi diperiksa saat dikirim.',
          ),
        field(
          title,
          widget.kind == 'izin'
              ? 'Jenis izin: sakit / keperluan lain'
              : 'Judul',
        ),
        if (!attendance) field(date, 'Tanggal YYYY-MM-DD'),
        if (widget.kind == 'izin') field(end, 'Tanggal selesai YYYY-MM-DD'),
        field(
          body,
          attendance
              ? 'Alasan jika mengajukan kendala'
              : widget.kind == 'izin'
              ? 'Alasan izin'
              : 'Deskripsi kegiatan',
          3,
        ),
        if (widget.kind == 'jurnal') ...[
          field(learned, 'Hal yang dipelajari', 2),
          field(obstacles, 'Kendala dan solusi', 2),
        ],
        if (attendance)
          CheckboxListTile(
            value: exception,
            onChanged: busy ? null : (v) => setState(() => exception = v!),
            title: const Text('Ajukan kendala lokasi kepada guru'),
            subtitle: const Text(
              'Titik belum diatur, di luar radius, atau GPS kurang akurat. Tidak otomatis hadir.',
            ),
          ),
        if (attendance || widget.kind == 'dokumentasi')
          OutlinedButton.icon(
            onPressed: busy ? null : camera,
            icon: const Icon(Icons.camera_alt),
            label: const Text('Buka kamera'),
          )
        else
          OutlinedButton.icon(
            onPressed: busy ? null : pick,
            icon: const Icon(Icons.upload_file),
            label: Text(
              widget.kind == 'izin'
                  ? 'Unggah foto bukti (wajib)'
                  : 'Lampirkan file (opsional)',
            ),
          ),
        if (filename != null)
          Text('Lampiran: $filename • ${(bytes!.length / 1024).round()} KB'),
        if (capture != null) ...[
          Image.memory(capture!.bytes, height: 200, cacheWidth: 640),
          if (capture!.position != null)
            Text(
              'Lokasi ${capture!.position!.latitude}, ${capture!.position!.longitude}\nAkurasi ±${capture!.position!.accuracy.toStringAsFixed(1)} meter',
            ),
        ],
        if (widget.existing?['has_file'] == true && filename == null)
          const Text(
            'Lampiran lama dipertahankan jika tidak memilih file baru.',
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              error!,
              style: const TextStyle(color: Color(0xFFF09A9A)),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : send,
          child: Text(busy ? 'Mengirim…' : 'Kirim dan simpan'),
        ),
      ],
    ),
  );
}

class ActivityDetail extends StatefulWidget {
  const ActivityDetail({
    super.key,
    required this.activity,
    required this.teacher,
    this.canRevise = false,
  });
  final Json activity;
  final bool teacher, canRevise;
  @override
  State<ActivityDetail> createState() => _ActivityDetailState();
}

class _ActivityDetailState extends State<ActivityDetail> {
  String? error;
  bool busy = false;
  Future<void> attachment() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await Api.call('attachment', {'id': widget.activity['id']});
      final localBytes = r['bytes'] as Uint8List?;
      if (localBytes != null &&
          !'${widget.activity['mime']}'.startsWith('image/')) {
        await FilePicker.saveFile(
          fileName: widget.activity['original_name'] ?? 'lampiran',
          bytes: localBytes,
          mimeType: widget.activity['mime'] ?? 'application/octet-stream',
        );
        return;
      }
      final url = Uri.parse(
        '${Api.base}/v2.php?action=download&ticket=${r['ticket']}',
      );
      if (!mounted) return;
      if ('${widget.activity['mime']}'.startsWith('image/')) {
        final ImageProvider source = localBytes == null
            ? NetworkImage(url.toString())
            : MemoryImage(localBytes);
        final preview = ResizeImage(source, width: 1200);
        try {
          await showDialog<void>(
            context: context,
            builder: (ctx) => Dialog(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image(
                      image: preview,
                      errorBuilder: (_, e, s) =>
                          const Text('Foto gagal dimuat. Coba lagi.'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Tutup'),
                    ),
                  ],
                ),
              ),
            ),
          );
        } finally {
          // Download tickets have unique URLs; don't retain each photo in RAM.
          await preview.evict();
        }
      } else if (!await launchUrl(url, webOnlyWindowName: '_blank')) {
        throw ApiError('Tidak dapat membuka lampiran.');
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> review(String status) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DataForm(
          title: 'Keputusan: $status',
          description: 'Alasan wajib diisi dan tersimpan dalam riwayat. Perubahan mengembalikan nilai terbit ke draf.',
          fields: const [Field('feedback', 'Alasan / umpan balik', lines: 3)],
          submit: (d) async {
            await Api.call('review', {
              ...d,
              'id': widget.activity['id'],
              'status': status,
            });
          },
        ),
      ),
    );
    if (changed == true && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.activity;
    return Scaffold(
      appBar: AppBar(title: Text(a['title'])),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            '${a['kind']} • ${a['status']}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            'Tanggal ${a['tanggal']}${a['end_date'] == null ? '' : ' sampai ${a['end_date']}'}\nTercatat ${a['created_at']} WIB',
          ),
          const SizedBox(height: 16),
          Text('${a['body']}'),
          if ('${a['learned']}'.isNotEmpty) Text('Dipelajari: ${a['learned']}'),
          if ('${a['obstacles']}'.isNotEmpty)
            Text('Kendala/solusi: ${a['obstacles']}'),
          if (a['latitude'] != null) ...[
            SelectableText(
              'Lokasi: ${a['latitude']}, ${a['longitude']}\nAkurasi: ±${a['accuracy']} m\nJarak: ${a['distance'] ?? 'belum ditentukan'} m',
            ),
            OutlinedButton(
              onPressed: () => launchUrl(
                Uri.parse(
                  'https://www.google.com/maps/search/?api=1&query=${a['latitude']},${a['longitude']}',
                ),
                webOnlyWindowName: '_blank',
              ),
              child: const Text('Lihat lokasi di peta'),
            ),
          ],
          if (a['has_file'] == true)
            OutlinedButton.icon(
              onPressed: busy ? null : attachment,
              icon: const Icon(Icons.attach_file),
              label: Text('Buka ${a['original_name']}'),
            ),
          if ('${a['feedback']}'.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Catatan guru: ${a['feedback']}'),
              ),
            ),
          if (error != null)
            Text(error!, style: const TextStyle(color: Color(0xFFF09A9A))),
          if (widget.teacher && a['kind'] != 'dokumentasi') ...[
            FilledButton(
              onPressed: () => review('disetujui'),
              child: const Text('Setujui'),
            ),
            OutlinedButton(
              onPressed: () =>
                  review(a['kind'] == 'jurnal' ? 'perlu_revisi' : 'ditolak'),
              child: Text(
                a['kind'] == 'jurnal' ? 'Minta revisi' : 'Tolak / koreksi',
              ),
            ),
          ],
          if (widget.canRevise &&
              a['kind'] == 'jurnal' &&
              a['status'] == 'perlu_revisi')
            FilledButton(
              onPressed: () async {
                final changed = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ActivityForm(kind: 'jurnal', existing: a),
                  ),
                );
                if (changed == true && context.mounted) {
                  Navigator.pop(context, true);
                }
              },
              child: const Text('Perbaiki jurnal'),
            ),
        ],
      ),
    );
  }
}

class StudentDetail extends StatelessWidget {
  const StudentDetail({
    super.key,
    required this.student,
    required this.teacher,
    required this.today,
  });
  final String today;
  final Json student;
  final bool teacher;
  @override
  Widget build(BuildContext context) {
    final calendar = rows(student['calendar']);
    final activities = rows(student['activities']);
    final audit = rows(student['audit']);
    const heading = TextStyle(fontSize: 20, fontWeight: FontWeight.bold);
    return Scaffold(
      appBar: AppBar(title: Text(accountLabel(student['user']['nama']))),
      body: LazySections(
        sections: [
          LazySection.single(
            Text(
              '${student['placement']?['tempat'] ?? 'Penempatan belum ditentukan'}',
            ),
          ),
          if (student['placement'] != null)
            LazySection.single(ScheduleCard(PklSchedule(student['placement'], calendar, today))),
          LazySection.single(const Text('Rekap hari kerja', style: heading)),
          if (calendar.isEmpty)
            LazySection.single(const Text('Belum ada hari PKL yang berjalan.')),
          LazySection(
            calendar.length,
            (_, i) => ListTile(
              title: Text(calendar[i]['tanggal']),
              trailing: Text(calendar[i]['status']),
            ),
          ),
          LazySection.single(const Text('Aktivitas', style: heading)),
          if (activities.isEmpty)
            LazySection.single(const Text('Belum ada aktivitas.')),
          LazySection(activities.length, (_, i) {
            final a = activities[i];
            return Card(
              child: ListTile(
                title: Text(a['title']),
                subtitle: Text('${a['tanggal']} • ${a['status']}'),
                onTap: () async {
                  final changed = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ActivityDetail(activity: a, teacher: teacher),
                    ),
                  );
                  if (changed == true && context.mounted) {
                    Navigator.pop(context, true);
                  }
                },
              ),
            );
          }),
          LazySection.single(const Text('Catatan perubahan', style: heading)),
          LazySection(audit.length, (_, i) {
            final a = audit[i];
            return ListTile(
              title: Text(a['action']),
              subtitle: Text(
                '${a['created_at']} • ${accountLabel(a['nama'])}\n${a['detail']}',
              ),
            );
          }),
        ],
      ),
    );
  }
}

class GradeForm extends StatelessWidget {
  const GradeForm({super.key, required this.student});
  final Json student;
  @override
  Widget build(BuildContext context) {
    final g = student['grade'];
    return DataForm(
      title: 'Nilai ${accountLabel(student['user']['nama'])}',
      description:
          'Kehadiran otomatis (20%): ${student['attendance_score'] ?? 'belum dapat dihitung'}.\nIsi kualitas jurnal (30%) dan kinerja/sikap (50%) berdasarkan pemeriksaan. Nilai diterbitkan setelah periode selesai dan semua aktivitas diperiksa.',
      fields: [
        Field(
          'journal_score',
          'Kualitas jurnal 0–100',
          value: '${g?['journal_score'] ?? ''}',
        ),
        Field(
          'performance_score',
          'Kinerja dan sikap 0–100',
          value: '${g?['performance_score'] ?? ''}',
        ),
        Field(
          'note',
          'Catatan penilaian',
          value: '${g?['note'] ?? ''}',
          lines: 3,
        ),
        const Field('publication', 'Ketik draf atau terbitkan', value: 'draf'),
      ],
      submit: (d) async {
        if (!['draf', 'terbitkan'].contains(d['publication'])) {
          throw ApiError('Pilih draf atau terbitkan.');
        }
        await Api.call('grade', {
          ...d,
          'siswa_id': student['user']['id'],
          'publish': d['publication'] == 'terbitkan',
        });
      },
    );
  }
}
