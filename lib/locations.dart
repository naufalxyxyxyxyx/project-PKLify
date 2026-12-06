import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'map_picker.dart';
import 'app_ui.dart';

typedef LocationJson = Map<String, dynamic>;
List<LocationJson> locationRows(dynamic value) => (value as List? ?? [])
    .map((e) => Map<String, dynamic>.from(e as Map))
    .toList();

class LocationPage extends StatefulWidget {
  const LocationPage({super.key, required this.student, required this.role});
  final LocationJson student;
  final String role;
  @override
  State<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends State<LocationPage> {
  late LocationJson student = widget.student;
  bool busy = false;
  String? error;
  List<LocationJson> get history => locationRows(student['locations']);
  LocationJson? get active {
    for (final r in history) {
      if (r['status'] == 'disetujui') return r;
    }
    return null;
  }

  LocationJson? get latest => history.isEmpty ? null : history.first;

  Future<void> reload() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await Api.call('overview');
      final matches = locationRows(
        result['students'],
      ).where((s) => '${s['user']['id']}' == '${widget.student['user']['id']}');
      if (matches.isEmpty) {
        throw ApiError('Akses siswa berubah. Kembali ke beranda.');
      }
      if (mounted) setState(() => student = matches.first);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editLocation() async {
    final p = Map<String, dynamic>.from(student['placement'] as Map);
    final last = latest;
    final draft =
        last != null && ['perlu_revisi', 'ditolak'].contains(last['status'])
        ? last
        : p;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationForm(
          studentId: student['user']['id'],
          role: widget.role,
          initial: {
            ...draft,
            'alamat': draft['alamat'] ?? active?['alamat'] ?? '',
          },
          version: active?['id'] ?? 0,
        ),
      ),
    );
    if (changed == true && mounted) await reload();
  }

  Future<void> review(LocationJson r, String status) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ReviewDialog(status: status),
    );
    if (note == null || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Api.call('location_review', {
        'id': r['id'],
        'status': status,
        'feedback': note.isEmpty ? 'Disetujui guru pembimbing.' : note,
      });
      if (mounted) await reload();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> map(dynamic lat, dynamic lng) async {
    try {
      if (!await launchUrl(
        Uri.https('www.google.com', '/maps/search/', {
          'api': '1',
          'query': '$lat,$lng',
        }),
        webOnlyWindowName: '_blank',
      )) {
        throw ApiError('Peta tidak dapat dibuka.');
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = student['placement'];
    final pending = history.any((r) => r['status'] == 'menunggu');
    final buttonLabel = widget.role != 'siswa'
        ? 'Tetapkan atau koreksi lokasi'
        : latest?['status'] == 'ditolak'
        ? 'Ajukan ulang tempat PKL'
        : p?['latitude'] == null
        ? 'Ajukan tempat PKL'
        : 'Ajukan perubahan tempat PKL';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lokasi PKL'),
        actions: [
          IconButton(
            onPressed: busy ? null : reload,
            tooltip: 'Muat ulang lokasi',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: history.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(
                    error!,
                    style: const TextStyle(color: Color(0xFFF09A9A)),
                  ),
                Text(
                  accountLabel(student['user']['nama']),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Lokasi aktif',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  p?['latitude'] == null
                      ? 'Belum ada titik presensi aktif.'
                      : '${p['tempat']}\n${active?['alamat'] ?? ''}\n${p['kontak_nama'] ?? ''} • ${p['kontak_telepon'] ?? ''}\n${workDays(p['work_days'] ?? '1,2,3,4,5')} • ${'${p['start_time'] ?? '08:00'}'.substring(0, 5)}–${'${p['end_time'] ?? '16:00'}'.substring(0, 5)}\n${p['latitude']}, ${p['longitude']}\nRadius ${p['radius']} meter',
                ),
                if (p?['latitude'] != null)
                  TextButton.icon(
                    onPressed: () => map(p['latitude'], p['longitude']),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Lihat lokasi aktif di peta'),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Pengajuan berisi lokasi dan jadwal kerja usulan. Guru pembimbing memeriksa keduanya; lokasi aktif baru berubah setelah disetujui. Radius presensi 40 meter.',
                ),
                if (p == null)
                  const Text(
                    'Pengajuan tersedia setelah admin menetapkan guru pembimbing dan periode PKL.',
                  ),
                if (pending)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Pengajuan sedang diperiksa guru pembimbing. Kamu bisa mengubahnya lagi setelah guru memberi keputusan.',
                    ),
                  ),
                FilledButton.icon(
                  onPressed:
                      busy || p == null || (widget.role == 'siswa' && pending)
                      ? null
                      : editLocation,
                  icon: const Icon(Icons.edit_location_alt),
                  label: Text(buttonLabel),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Riwayat pengajuan dan perubahan',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                if (history.isEmpty) const Text('Belum ada pengajuan lokasi.'),
              ],
            );
          }
          final r = history[i - 1];
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r['tempat']} • ${r['status']}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${r['alamat']}\n${r['latitude']}, ${r['longitude']}\nAlasan: ${r['reason']}\nPengaju: ${r['pengaju']} • ${r['created_at']}',
                  ),
                  if ('${r['kontak_nama'] ?? ''}'.isNotEmpty ||
                      '${r['kontak_telepon'] ?? ''}'.isNotEmpty)
                    Text(
                      'Kontak tempat PKL: ${r['kontak_nama'] ?? '-'} • ${r['kontak_telepon'] ?? '-'}',
                    ),
                  Text(
                    'Jadwal usulan: ${workDays(r['work_days'] ?? '1,2,3,4,5')} • ${'${r['start_time'] ?? '08:00'}'.substring(0, 5)}–${'${r['end_time'] ?? '16:00'}'.substring(0, 5)}',
                  ),
                  const SizedBox(height: 8),
                  StatusLabel('${r['status']}'),
                  if ('${r['feedback'] ?? ''}'.isNotEmpty)
                    Text(
                      'Catatan: ${r['feedback']}\nPemeriksa: ${r['pemeriksa']} • ${r['reviewed_at']}',
                    ),
                  TextButton(
                    onPressed: () => map(r['latitude'], r['longitude']),
                    child: const Text('Periksa titik di peta'),
                  ),
                  if (widget.role == 'guru' && r['status'] == 'menunggu')
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: busy ? null : () => review(r, 'disetujui'),
                          child: const Text('Setujui lokasi'),
                        ),
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => review(r, 'perlu_revisi'),
                          child: const Text('Minta perbaikan'),
                        ),
                        TextButton(
                          onPressed: busy ? null : () => review(r, 'ditolak'),
                          child: const Text('Tolak pengajuan'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({required this.status});
  final String status;
  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final note = TextEditingController();
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(switch (widget.status) {
      'disetujui' => 'Setujui pengajuan PKL?',
      'perlu_revisi' => 'Minta siswa memperbaiki?',
      _ => 'Tolak pengajuan PKL?',
    }),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.status == 'disetujui'
              ? 'Pastikan nama instansi, kontak, titik peta, dan jadwal kerja sudah sesuai. Pengajuan ini menjadi acuan presensi setelah disetujui.'
              : widget.status == 'perlu_revisi'
              ? 'Jelaskan informasi yang perlu diperbaiki. Lokasi dan jadwal aktif tidak akan berubah.'
              : 'Pengajuan ini tidak akan diaktifkan. Jelaskan alasan penolakan agar siswa tahu tindak lanjutnya.',
        ),
        TextField(
          controller: note,
          maxLength: 2000,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: widget.status == 'disetujui'
                ? 'Catatan untuk siswa (opsional)'
                : 'Alasan (wajib)',
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: widget.status != 'disetujui' && note.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, note.text.trim()),
        child: Text(
          widget.status == 'disetujui' ? 'Setujui' : 'Kirim keputusan',
        ),
      ),
    ],
  );
}

class LocationForm extends StatefulWidget {
  const LocationForm({
    super.key,
    required this.studentId,
    required this.role,
    required this.initial,
    required this.version,
    this.pickLocation,
  });
  final dynamic studentId, version;
  final String role;
  final LocationJson initial;
  final Future<PickedPlace?> Function(BuildContext, LatLng?)? pickLocation;
  @override
  State<LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends State<LocationForm> {
  late final fields = {
    for (final k in [
      'tempat',
      'alamat',
      'kontak_nama',
      'kontak_telepon',
      'latitude',
      'longitude',
      'reason',
    ])
      k: TextEditingController(text: '${widget.initial[k] ?? ''}'),
  };
  static const weekdays = [
    (1, 'Sen'),
    (2, 'Sel'),
    (3, 'Rab'),
    (4, 'Kam'),
    (5, 'Jum'),
    (6, 'Sab'),
    (7, 'Min'),
  ];
  late final selectedDays = _initialDays(widget.initial['work_days']);
  late String startTime = _initialTime(widget.initial['start_time'], '08:00');
  late String endTime = _initialTime(widget.initial['end_time'], '16:00');
  bool busy = false, locating = false, confirmed = false;
  String? error;

  Set<int> _initialDays(dynamic value) {
    final values = value is List ? value : '$value'.split(',');
    final days = values.map((v) => int.tryParse('$v')).whereType<int>().toSet();
    return days.isEmpty ? {1, 2, 3, 4, 5} : days;
  }

  String _initialTime(dynamic value, String fallback) {
    final text = '$value';
    return text.length >= 5 ? text.substring(0, 5) : fallback;
  }

  Future<void> chooseTime({required bool start}) async {
    final current = (start ? startTime : endTime).split(':');
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(current.first) ?? (start ? 8 : 16),
        minute: int.tryParse(current.last) ?? 0,
      ),
    );
    if (selected == null || !mounted) return;
    final value =
        '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (start) {
        startTime = value;
      } else {
        endTime = value;
      }
    });
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  (double, double) point() {
    final lat = double.tryParse(fields['latitude']!.text.trim());
    final lng = double.tryParse(fields['longitude']!.text.trim());
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180) {
      throw ApiError('Pilih titik tempat PKL yang valid melalui peta.');
    }
    return (lat, lng);
  }

  Future<void> chooseMap() async {
    setState(() {
      locating = true;
      error = null;
    });
    try {
      LatLng? initial;
      try {
        final (lat, lng) = point();
        if (lat.abs() <= 85) initial = LatLng(lat, lng);
      } on ApiError {
        /* New requests start without a pin. */
      }
      final picked = widget.pickLocation != null
          ? await widget.pickLocation!(context, initial)
          : await Navigator.push<PickedPlace>(
              context,
              MaterialPageRoute(
                builder: (_) => MapPickerPage(initial: initial),
              ),
            );
      if (!mounted || picked == null) return;
      fields['latitude']!.text = '${picked.point.latitude}';
      fields['longitude']!.text = '${picked.point.longitude}';
      if ((fields['tempat']!.text.trim().isEmpty ||
              fields['tempat']!.text == 'Belum ditentukan') &&
          picked.name.isNotEmpty) {
        fields['tempat']!.text = picked.name;
      }
      if (fields['alamat']!.text.trim().isEmpty && picked.address.isNotEmpty) {
        fields['alamat']!.text = picked.address;
      }
      setState(() => confirmed = false);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> save() async {
    if (busy || locating || !confirmed) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if ([
        'tempat',
        'alamat',
        'kontak_nama',
        'kontak_telepon',
        'reason',
      ].any((k) => fields[k]!.text.trim().isEmpty)) {
        throw ApiError('Lengkapi nama tempat, alamat, kontak, dan alasan.');
      }
      if (fields['kontak_telepon']!.text.trim().length < 8 ||
          !RegExp(r'^[0-9+()\-\s]{8,20}$')
              .hasMatch(fields['kontak_telepon']!.text.trim())) {
        throw ApiError('Periksa kembali nomor kontak tempat PKL.');
      }
      if (selectedDays.isEmpty) {
        throw ApiError('Pilih minimal satu hari kerja.');
      }
      if (startTime.compareTo(endTime) >= 0) {
        throw ApiError('Jam pulang harus setelah jam masuk.');
      }
      final (lat, lng) = point();
      await Api.call(
        widget.role == 'siswa' ? 'location_request' : 'location_set',
        {
          for (final e in fields.entries) e.key: e.value.text.trim(),
          'latitude': lat,
          'longitude': lng,
          'work_days': (selectedDays.toList()..sort()).join(','),
          'start_time': startTime,
          'end_time': endTime,
          'siswa_id': widget.studentId,
          'base_version': widget.version,
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.role == 'siswa' ? 'Pengajuan tempat PKL' : 'Tetapkan lokasi PKL',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.role == 'siswa'
              ? 'Isi informasi tempat PKL dan jadwal yang diberikan instansi. Guru pembimbing akan memeriksa pengajuan ini.'
              : 'Penetapan oleh guru/admin langsung menjadi acuan presensi. Pengajuan siswa yang masih menunggu akan digantikan.',
        ),
        const Text(
          'Nama, alamat, dan titik peta harus sesuai lokasi kerja. Titik yang disetujui menjadi acuan radius presensi 40 meter.',
        ),
        for (final entry in {
          'tempat': 'Nama instansi',
          'alamat': 'Alamat lengkap',
          'kontak_nama': 'Nama kontak / pembimbing lapangan',
          'kontak_telepon': 'Nomor telepon kontak tempat PKL',
          'reason': widget.role == 'siswa'
              ? 'Alasan memilih tempat PKL'
              : 'Catatan penetapan atau perubahan',
        }.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextField(
              controller: fields[entry.key],
              enabled: !busy && !locating,
              keyboardType: entry.key == 'kontak_telepon'
                  ? TextInputType.phone
                  : TextInputType.text,
              maxLines: entry.key == 'alamat' || entry.key == 'reason' ? 3 : 1,
              onChanged: (_) => setState(() => confirmed = false),
              decoration: InputDecoration(
                labelText: entry.value,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'Jadwal kerja yang diusulkan',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Pilihan awal Senin–Jumat. Sesuaikan dengan jadwal dari tempat PKL.',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: weekdays
              .map(
                (day) => ChoiceChip(
                  label: Text(day.$2),
                  selected: selectedDays.contains(day.$1),
                  onSelected: busy || locating
                      ? null
                      : (selected) => setState(() {
                          if (selected) {
                            selectedDays.add(day.$1);
                          } else {
                            selectedDays.remove(day.$1);
                          }
                        }),
                ),
              )
              .toList(),
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy || locating
                    ? null
                    : () => chooseTime(start: true),
                icon: const Icon(Icons.login_rounded),
                label: Text('Masuk $startTime'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy || locating
                    ? null
                    : () => chooseTime(start: false),
                icon: const Icon(Icons.logout_rounded),
                label: Text('Pulang $endTime'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: busy || locating ? null : chooseMap,
          icon: const Icon(Icons.map_outlined),
          label: const Text('Pilih lokasi di peta'),
        ),
        Text(
          fields['latitude']!.text.isEmpty || fields['longitude']!.text.isEmpty
              ? 'Belum ada titik dipilih.'
              : 'Titik tersimpan: ${fields['latitude']!.text}, ${fields['longitude']!.text}. Buka peta untuk memeriksa atau mengubah.',
        ),
        CheckboxListTile(
          value: confirmed,
          onChanged: busy || locating
              ? null
              : (v) => setState(() => confirmed = v ?? false),
          title: const Text(
            'Saya telah memeriksa bahwa titik dan alamat sesuai tempat PKL.',
          ),
        ),
        if (error != null)
          Text(error!, style: const TextStyle(color: Color(0xFFF09A9A))),
        FilledButton(
          onPressed: busy || locating || !confirmed ? null : save,
          child: Text(
            busy
                ? 'Menyimpan…'
                : widget.role == 'siswa'
                ? 'Kirim pengajuan'
                : 'Aktifkan lokasi',
          ),
        ),
      ],
    ),
  );
}
