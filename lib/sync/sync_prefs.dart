import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// What sync remembers on this device, in `shared_preferences` (localStorage on the web,
/// so per origin, like the tasks): who it's signed in as, the merge baseline, and whether
/// the home screen's hint was seen.
class SyncPrefs {
  SyncPrefs({Future<SharedPreferences> Function()? open})
    : _open = open ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _open;

  static const _uidKey = 'sync.uid';
  static const _emailKey = 'sync.email';
  static const _baselineUidKey = 'sync.baselineUid';
  static const _baselineKey = 'sync.baseline';
  static const _mergeKey = 'sync.mergePending';
  static const _hintKey = 'sync.hintDone';

  /// The account this device is signed in to, or null while signed out.
  String? uid;

  /// Its email, to show while the account can't be reached.
  String email = '';

  /// The record ids last settled with an account (see `planMerge`), and which account:
  /// another account starts from an empty baseline.
  Set<String> baseline = {};
  String? baselineUid;

  /// This device's store has changes the account doesn't have yet: sync was paused, so
  /// the next connection merges them in.
  bool mergePending = false;

  /// The home screen's "Sync with Google" hint was dismissed (or used).
  bool hintDone = false;

  Future<void> load() async {
    try {
      final prefs = await _open();
      uid = prefs.getString(_uidKey);
      email = prefs.getString(_emailKey) ?? '';
      baselineUid = prefs.getString(_baselineUidKey);
      final ids = prefs.getString(_baselineKey);
      baseline = ids == null
          ? {}
          : {for (final id in jsonDecode(ids) as List<Object?>) '$id'};
      mergePending = prefs.getBool(_mergeKey) ?? false;
      hintDone = prefs.getBool(_hintKey) ?? false;
    } catch (_) {
      // Unreadable: start as signed out, which loses nothing (the tasks are elsewhere).
    }
  }

  Future<void> save() async {
    final prefs = await _open();
    final id = uid;
    if (id == null) {
      await prefs.remove(_uidKey);
    } else {
      await prefs.setString(_uidKey, id);
    }
    await prefs.setString(_emailKey, email);
    final owner = baselineUid;
    if (owner == null) {
      await prefs.remove(_baselineUidKey);
    } else {
      await prefs.setString(_baselineUidKey, owner);
    }
    await prefs.setString(_baselineKey, jsonEncode(baseline.toList()..sort()));
    await prefs.setBool(_mergeKey, mergePending);
    await prefs.setBool(_hintKey, hintDone);
  }
}
