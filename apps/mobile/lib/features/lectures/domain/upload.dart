import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/api_client.dart';

const formats = {
  'pdf': 'application/pdf',
  'aac': 'audio/aac',
  'flac': 'audio/flac',
  'm4a': 'audio/mp4',
  'mp3': 'audio/mpeg',
  'wav': 'audio/wav',
};
final pickerProvider = Provider<Future<XFile?> Function()>(
  (ref) =>
      () => openFile(
        acceptedTypeGroups: [
          XTypeGroup(
            extensions: formats.keys.toList(),
            mimeTypes: formats.values.toList(),
            uniformTypeIdentifiers: const ['com.adobe.pdf', 'public.audio'],
          ),
        ],
      ),
);

enum UploadError { size, unsupported, unreadable, offline, failed, access }

class UploadController extends ChangeNotifier {
  new(this._api, this._pick);
  final ApiClient _api;
  final Future<XFile?> Function() _pick;
  UploadError? error;
  XFile? file;
  String? mime;
  int length = 0;
  double? progress;
  CancelToken? _token;
  bool picking = false;
  bool _alive = true;
  bool get busy => _token != null;

  Future<String?> choose() async {
    if (picking || busy) return null;
    picking = true;
    error = null;
    notifyListeners();
    try {
      final next = await _pick();
      if (next == null || !_alive) return null;
      file = null;
      final size = await next.length();
      final ext = next.name.split('.').last.toLowerCase();
      final type = formats[ext];
      if (type == null) {
        error = UploadError.unsupported;
        return null;
      }
      if (size > 50000000) {
        error = UploadError.size;
        return null;
      }
      if (size <= 0) {
        error = UploadError.unreadable;
        return null;
      }
      file = next;
      mime = type;
      length = size;
      return next.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    } on Object {
      error = UploadError.unreadable;
      return null;
    } finally {
      picking = false;
      if (_alive) notifyListeners();
    }
  }

  Future<int?> upload(int course, String title) async {
    if (file == null || busy || picking) return null;
    error = null;
    progress = 0;
    final cancel = _token = CancelToken();
    notifyListeners();
    try {
      final id = await _api.upload(
        bytes: file!.openRead(),
        length: length,
        mime: mime!,
        query: {
          'course_id': course,
          'title': title.trim(),
          'source_type': mime == 'application/pdf' ? 'pdf' : 'audio',
        },
        cancel: cancel,
        progress: (sent, total) {
          if (_alive && !cancel.isCancelled && total > 0) {
            final fraction = sent / total;
            if (fraction == 1 || fraction - (progress ?? 0) >= .01) {
              progress = fraction;
              notifyListeners();
            }
          }
        },
      );
      return cancel.isCancelled ? null : id;
    } on ApiException catch (e) {
      if (!cancel.isCancelled) {
        error = switch (e.statusCode) {
          413 => UploadError.size,
          415 => UploadError.unsupported,
          403 => UploadError.access,
          _ => e.network ? UploadError.offline : UploadError.failed,
        };
      }
      return null;
    } on Object {
      error = UploadError.failed;
      return null;
    } finally {
      _token = null;
      if (_alive) notifyListeners();
    }
  }

  void cancel() => _token?.cancel();
  @override
  void dispose() {
    _alive = false;
    cancel();
    super.dispose();
  }
}
