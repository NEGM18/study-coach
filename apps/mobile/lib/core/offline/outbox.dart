import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Things made offline that still have to reach the server (quiz answers)
/// or come back from it (the chat), kept on the phone across restarts.
/// The conversation with the coach, kept so it reads offline.
const String chatHistoryBox = 'chat_history';

abstract interface class OutboxStore {
  Future<List<Map<String, Object?>>> load(String box);
  Future<void> save(String box, List<Map<String, Object?>> items);
}

class PrefsOutboxStore implements OutboxStore {
  static String _key(String box) => 'offline_outbox:$box';

  @override
  Future<List<Map<String, Object?>>> load(String box) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(box));
    if (raw == null) {
      return <Map<String, Object?>>[];
    }
    try {
      return <Map<String, Object?>>[
        for (final item in jsonDecode(raw) as List<Object?>)
          Map<String, Object?>.from(item! as Map),
      ];
    } on Object {
      await prefs.remove(_key(box));
      return <Map<String, Object?>>[];
    }
  }

  @override
  Future<void> save(String box, List<Map<String, Object?>> items) async {
    final prefs = await SharedPreferences.getInstance();
    if (items.isEmpty) {
      await prefs.remove(_key(box));
    } else {
      await prefs.setString(_key(box), jsonEncode(items));
    }
  }
}

final outboxStoreProvider = Provider<OutboxStore>((ref) => PrefsOutboxStore());
