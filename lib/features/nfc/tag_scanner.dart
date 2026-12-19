import 'dart:io';

import 'package:flutter/services.dart';

import '../../config/app_config.dart';
import '../../core/problem.dart';
import '../../session/session_controller.dart';
import 'nfc_service.dart';

/// Whether this phone can scan: no reader, reader off (Android only), or on.
enum NfcState { none, off, on }

/// What one scan in New habit found.
enum TagScanKind {
  /// A LazyTax sticker this habit can use: blank (now written and locked) or
  /// one that is not linked to any of the user's habits.
  found,

  /// A LazyTax sticker that checks in another of the user's habits.
  used,

  /// Locked by another app, or not a sticker the app can write.
  locked,

  /// Holds other data; replacing it needs the user's yes and a second scan.
  data,

  /// Nothing read: moved too soon, timed out or cancelled.
  error,
}

class TagScan {
  final TagScanKind kind;
  final String? tagId;

  /// True when this scan wrote and locked a blank sticker.
  final bool written;

  /// The habit [used] stickers check in now.
  final String? usedBy;

  const TagScan(this.kind, {this.tagId, this.written = false, this.usedBy});
}

/// The NFC steps New habit needs, behind one class so tests can fake them.
/// The tag ID is made here ([NfcService.newTagId]); linking happens at Create.
class TagScanner {
  const TagScanner();

  static const _settings = MethodChannel('neon/settings');

  Future<NfcState> state() async {
    if (Platform.isAndroid) {
      try {
        final s = await _settings.invokeMethod<String>('nfcState');
        return NfcState.values.firstWhere(
          (v) => v.name == s,
          orElse: () => NfcState.none,
        );
      } on Exception {
        // Fall back to the plugin, which can't tell off from missing.
      }
    }
    return await NfcService().isAvailable() ? NfcState.on : NfcState.none;
  }

  /// Opens the system NFC settings (Android).
  Future<void> openSettings() async {
    try {
      await _settings.invokeMethod<void>('openNfcSettings');
    } on Exception {
      // No settings screen: the user can still skip.
    }
  }

  /// One tap: writes and locks a blank sticker with a new tag ID, or reads
  /// the ID a LazyTax sticker already carries. [overwrite] erases a sticker
  /// with other data (after the user said yes).
  Future<TagScan> scan(
    SessionController session, {
    bool overwrite = false,
  }) async {
    final res = await NfcService().scan(
      base: AppConfig.current.nfcTagBaseUrl,
      provision: true,
      candidateTagId: NfcService.newTagId(),
      overwriteForeign: overwrite,
    );
    final NfcScanResult scan;
    switch (res) {
      case Ok(:final value):
        scan = value;
      case Err():
        return const TagScan(TagScanKind.error);
    }
    final id = scan.tagId;
    switch (scan.kind) {
      case NfcTagKind.foreignWritable:
        return const TagScan(TagScanKind.data);
      case NfcTagKind.unusable:
        return const TagScan(TagScanKind.locked);
      case NfcTagKind.blank:
        return const TagScan(TagScanKind.error);
      case NfcTagKind.lazytax:
        if (id == null) return const TagScan(TagScanKind.error);
    }
    if (scan.provisioned) {
      return TagScan(TagScanKind.found, tagId: id, written: true);
    }
    final uid = session.userId;
    if (uid == null) return const TagScan(TagScanKind.error);
    // zinc answers 404 for an unused sticker and for another account's
    // (it never says who owns a tag); the link at Create tells them apart.
    return switch (await session.nfcTags.resolve(uid, id)) {
      Ok(:final value) => TagScan(
        TagScanKind.used,
        tagId: id,
        usedBy: value.habitVersion.task ?? 'another habit',
      ),
      Err(:final problem) when problem.status == 404 => TagScan(
        TagScanKind.found,
        tagId: id,
      ),
      Err() => const TagScan(TagScanKind.error),
    };
  }

  /// Reads a sticker without writing: its tag ID, or null.
  Future<String?> read() async {
    final res = await NfcService().scan(base: AppConfig.current.nfcTagBaseUrl);
    return switch (res) {
      Ok(:final value) => value.tagId,
      Err() => null,
    };
  }
}
