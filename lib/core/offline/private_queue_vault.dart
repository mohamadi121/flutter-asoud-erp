import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'local_record.dart';
import 'private_upload_policy.dart';
import 'queued_request_adapter.dart';

/// Retain legacy private payloads outside the general SQLite replay queue.
/// The caller must independently verify current user/server/office ownership.
class PrivateQueueVault {
  const PrivateQueueVault();
  static const _storage = FlutterSecureStorage();
  static const _chunkSize = 8192;

  String _key(LocalRecord row) {
    final parts = requestScopeParts(row);
    final scope = parts ?? [
      row.payload['_asoud_server'], row.payload['_asoud_owner'],
      row.payload[queuedOfficeKey] ?? row.payload['company'],
    ];
    return 'asoud-private-review-v1:${sha256.convert(utf8.encode(jsonEncode([...scope, row.id])))}';
  }

  Future<void> retain(LocalRecord row) async {
    final key = _key(row);
    if (await deletionPending(row)) throw StateError('حذف تأییدشده فایل در حال تکمیل است.');
    final content = base64Encode(utf8.encode(jsonEncode(row.toRow())));
    final digest = sha256.convert(utf8.encode(content)).toString();
    final count = (content.length + _chunkSize - 1) ~/ _chunkSize;
    for (var index = 0; index < count; index++) {
      final start = index * _chunkSize;
      final end = (start + _chunkSize).clamp(0, content.length).toInt();
      await _storage.write(key: '$key:$index', value: content.substring(start, end));
    }
    await _storage.write(key: key, value: jsonEncode({'count': count, 'digest': digest}));
    // Do not redact the source row before the encrypted copy is verified.
    final recovered = await _read(row);
    if (recovered != content) throw StateError('نسخه امن فایل تأیید نشد.');
  }

  Future<Map<String, dynamic>> review(LocalRecord row) async {
    final content = await _read(row);
    final original = LocalRecord.fromRow(Map<String, Object?>.from(jsonDecode(utf8.decode(base64Decode(content))) as Map));
    if (original.id != row.id || original.entityType != row.entityType ||
        _key(original) != _key(row)) throw StateError('محدوده فایل معتبر نیست.');
    return original.payload;
  }

  Future<String> _read(LocalRecord row) async {
    final key = _key(row);
    final raw = await _storage.read(key: key);
    if (raw == null) throw StateError('نسخه امن فایل در دسترس نیست.');
    final manifest = jsonDecode(raw) as Map;
    if (manifest['deleting'] == true) throw StateError('حذف تأییدشده فایل در حال تکمیل است.');
    final count = manifest['count'];
    if (count is! int || count <= 0) throw StateError('نسخه امن فایل معتبر نیست.');
    final buffer = StringBuffer();
    for (var index = 0; index < count; index++) {
      final part = await _storage.read(key: '$key:$index');
      if (part == null) throw StateError('نسخه امن فایل ناقص است.');
      buffer.write(part);
    }
    final content = buffer.toString();
    if (sha256.convert(utf8.encode(content)).toString() != manifest['digest']) {
      throw StateError('نسخه امن فایل آسیب دیده است.');
    }
    return content;
  }

  Future<bool> deletionPending(LocalRecord row) async {
    final raw = await _storage.read(key: _key(row));
    return raw != null && (jsonDecode(raw) as Map)['deleting'] == true;
  }

  Future<void> delete(LocalRecord row) async {
    final key = _key(row);
    final raw = await _storage.read(key: key);
    if (raw == null) throw StateError('نسخه امن فایل در دسترس نیست؛ اطلاعات صف حفظ شد.');
    final manifest = jsonDecode(raw) as Map;
    final count = manifest['count'];
    if (count is! int || count <= 0) throw StateError('نسخه امن فایل معتبر نیست.');
    // Journal the explicit discard before deleting any encrypted chunk.
    await _storage.write(key: key, value: jsonEncode({...manifest, 'deleting': true}));
    for (var index = 0; index < count; index++) {
      await _storage.delete(key: '$key:$index');
    }
  }

  Future<void> finishDeletion(LocalRecord row) async {
    if (await deletionPending(row)) await _storage.delete(key: _key(row));
  }

  Map<String, dynamic> marker(LocalRecord row) {
    final parts = requestScopeParts(row);
    return {
      privateQueueMarker: true,
      if (parts != null) ...{
        'scope': row.payload['scope'],
        'data': {'company': parts[2], 'subject': 'فایل خصوصی نیازمند بررسی'},
      } else ...{
        for (final key in ['operation', '_asoud_owner', '_asoud_server', queuedOfficeKey, 'company'])
          if (row.payload[key] != null) key: row.payload[key],
      },
    };
  }
}

/// Explicitly selected files can be saved by the user for re-entry in the
/// original form. Never return arbitrary Base64 strings as a filename.
List<({String filename, Uint8List bytes})> recoverPrivateQueueFiles(Map<String, dynamic> payload) {
  final files = <({String filename, Uint8List bytes})>[];
  void visit(Object? value) {
    if (value is List) {
      for (final item in value) { visit(item); }
      return;
    }
    if (value is! Map) {
      if (value is String && value.length < 45 * 1024 * 1024 &&
          (value.startsWith('{') || value.startsWith('['))) {
        try { visit(jsonDecode(value)); } on FormatException { /* Not JSON. */ }
      }
      return;
    }
    final name = value['filename'] ?? value['file_name'];
    final encoded = value['content_base64'] ?? value['file_base64'] ??
        value['file_content'] ?? value['base64'] ?? value['content'] ?? value['file'];
    if (name is String && name.isNotEmpty && encoded is String &&
        encoded.length <= 14 * 1024 * 1024) {
      try {
        final bytes = base64Decode(encoded);
        final safe = name.replaceAll(RegExp(r'[/\\:\x00-\x1f]'), '_');
        if (safe.isNotEmpty && safe != '.' && safe != '..' &&
            bytes.isNotEmpty && bytes.length <= 10 * 1024 * 1024) {
          files.add((filename: safe, bytes: bytes));
        }
      } on FormatException { /* Preserve original secure payload. */ }
    }
    for (final item in value.values) {
      if (!identical(item, encoded)) visit(item);
    }
  }
  visit(payload);
  return files;
}
