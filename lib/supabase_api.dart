import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_error.dart';

typedef CloudJson = Map<String, dynamic>;

class SupabaseApi {
  SupabaseApi(this.url, this.key);
  final String url, key;
  String? _access, _refresh;
  Future<void>? _renewing;
  int _generation = 0;

  Future<CloudJson> _post(String action, CloudJson data, String? access) async {
    final base = Uri.tryParse(url);
    if (base == null ||
        base.scheme != 'https' ||
        !base.host.endsWith('.supabase.co') ||
        base.userInfo.isNotEmpty ||
        !key.startsWith('sb_publishable_')) {
      throw ApiError('Konfigurasi koneksi sekolah belum lengkap.');
    }
    try {
      final response = await http
          .post(
            base.resolve('/functions/v1/pklify'),
            headers: {
              'apikey': key,
              'Content-Type': 'application/json',
              if (access != null) 'Authorization': 'Bearer $access',
            },
            body: jsonEncode({'action': action, 'data': data}),
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 401 && action != 'login') throw _Expired();
      final result = jsonDecode(utf8.decode(response.bodyBytes)) as CloudJson;
      if (response.statusCode != 200 || result['success'] != true) {
        throw ApiError(result['message'] ?? 'Permintaan tidak berhasil.');
      }
      return result;
    } on _Expired {
      rethrow;
    } on ApiError {
      rethrow;
    } catch (_) {
      throw ApiError(
        'Tidak dapat menghubungi server. Periksa koneksi dan riwayat sebelum mengirim ulang.',
      );
    }
  }

  Future<void> _renew(int generation) async {
    try {
      final r = await _post('refresh', {'refresh_token': _refresh}, null);
      if (generation != _generation) throw _Expired();
      _access = r['token'];
      _refresh = r['refresh_token'];
    } on _Expired {
      throw ApiError('Sesi berakhir. Silakan masuk kembali.');
    }
  }

  Future<CloudJson> call(
    String action,
    CloudJson data,
    Uint8List? bytes,
    String? filename,
  ) async {
    if (action == 'login') {
      final result = await _post(action, data, null);
      _generation++;
      _access = result['token'];
      _refresh = result.remove('refresh_token');
      return result;
    }
    final access = _access;
    if (action == 'logout') {
      _generation++;
      _access = _refresh = null;
      _renewing = null;
      return _post(action, {}, access);
    }
    if (access == null) throw ApiError('Silakan masuk kembali.');
    final generation = _generation;
    final payload = {
      ...data,
      if (bytes != null) ...{
        'upload': base64Encode(bytes),
        'filename': filename,
      },
    };
    CloudJson result;
    try {
      result = await _post(action, payload, access);
    } on _Expired {
      if (generation != _generation) throw ApiError('Sesi sudah berubah.');
      if (access == _access) {
        await (_renewing ??= _renew(generation).whenComplete(() {
          if (generation == _generation) _renewing = null;
        }));
      }
      if (generation != _generation) throw ApiError('Sesi sudah berubah.');
      try {
        result = await _post(action, payload, _access);
      } on _Expired {
        throw ApiError('Silakan masuk kembali.');
      }
    }
    if (generation != _generation) throw ApiError('Sesi sudah berubah.');
    if (action == 'attachment') result['bytes'] = base64Decode(result['bytes']);
    return result;
  }
}

class _Expired implements Exception {}
