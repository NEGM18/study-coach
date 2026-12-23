import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// The last answer of each API read, kept on the phone so summaries,
/// lectures, quizzes and the plan still open without a connection.
abstract interface class OfflineCache {
  /// The saved JSON for [key], or null.
  Future<Object?> read(String key);

  Future<void> write(String key, Object? value);

  /// Saved keys that start with [prefix].
  Future<List<String>> keys(String prefix);

  /// Drops everything, e.g. on sign-out, so the next student sees none of it.
  Future<void> clear();
}

/// One JSON file per key in the app's support folder (not the temporary
/// folder, which the OS may clear).
class FileOfflineCache implements OfflineCache {
  Directory? _folder;

  Future<Directory> _dir() async {
    final cached = _folder;
    if (cached != null) {
      return cached;
    }
    final support = await getApplicationSupportDirectory();
    final folder = Directory('${support.path}/offline_cache');
    if (!folder.existsSync()) {
      await folder.create(recursive: true);
    }
    return _folder = folder;
  }

  /// Keys hold `:`, `?` and `/`; file names keep letters, digits, `_`, `-`
  /// and `.` and spell the rest as `%xx`.
  static String fileName(String key) {
    final out = StringBuffer();
    for (final unit in utf8.encode(key)) {
      final char = String.fromCharCode(unit);
      if (RegExp('[A-Za-z0-9_.-]').hasMatch(char)) {
        out.write(char);
      } else {
        out.write('%${unit.toRadixString(16).padLeft(2, '0')}');
      }
    }
    return '$out.json';
  }

  static String keyOf(String fileName) {
    final name = fileName.substring(0, fileName.length - '.json'.length);
    final bytes = <int>[];
    for (var i = 0; i < name.length; i++) {
      if (name[i] == '%' && i + 2 < name.length) {
        bytes.add(int.parse(name.substring(i + 1, i + 3), radix: 16));
        i += 2;
      } else {
        bytes.add(name.codeUnitAt(i));
      }
    }
    return utf8.decode(bytes);
  }

  @override
  Future<Object?> read(String key) async {
    final file = File('${(await _dir()).path}/${fileName(key)}');
    if (!file.existsSync()) {
      return null;
    }
    try {
      return jsonDecode(await file.readAsString());
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(String key, Object? value) async {
    final dir = await _dir();
    final file = File('${dir.path}/${fileName(key)}');
    // Written next to it, then renamed: a half-written file is never read.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(value), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<List<String>> keys(String prefix) async {
    final dir = await _dir();
    return <String>[
      for (final entity in dir.listSync())
        if (entity is File && entity.path.endsWith('.json'))
          if (keyOf(entity.uri.pathSegments.last) case final key
              when key.startsWith(prefix))
            key,
    ];
  }

  @override
  Future<void> clear() async {
    final dir = await _dir();
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
    _folder = null;
  }
}

final offlineCacheProvider = Provider<OfflineCache>(
  (ref) => FileOfflineCache(),
);
