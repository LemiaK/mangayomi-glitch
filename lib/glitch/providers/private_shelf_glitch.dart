import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart';
import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:mangayomi/glitch/services/file_setting_glitch.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:path_provider/path_provider.dart';

export 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart';

/// Whether this device has a screen lock the private shelf can be opened with.
/// A failed check stays an error: the shelf then counts as locked, not open.
final deviceLockAvailableProviderGlitch = FutureProvider.autoDispose<bool>((
  ref,
) async {
  if (Platform.isLinux) return false;
  return LocalAuthentication().isDeviceSupported();
});

/// Whether the user wants the private shelf locked: on until they turn it off.
/// Its works stay off the main screens either way.
final privateShelfLockProviderGlitch =
    AsyncNotifierProvider<PrivateShelfLockGlitch, bool>(
      PrivateShelfLockGlitch.new,
    );

class PrivateShelfLockGlitch extends AsyncNotifier<bool>
    with SerialWritesGlitch<bool> {
  Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}/glitch_private_shelf_lock',
  );

  @override
  Future<bool> build() async {
    try {
      return await (await _file()).readAsString() != 'false';
    } on FileSystemException {
      return true;
    }
  }

  Future<void> set(bool value) => writeGlitch(() async {
    await writeTextFileGlitch(await _file(), '$value');
    return value;
  });
}

/// Whether opening the private shelf asks for the device lock: the user wants
/// it locked and the device has a lock. Treat loading as true.
final privateShelfNeedsUnlockProviderGlitch = FutureProvider.autoDispose<bool>((
  ref,
) async {
  final wanted = await ref.watch(privateShelfLockProviderGlitch.future);
  return wanted && await ref.watch(deviceLockAvailableProviderGlitch.future);
});

/// Asks for the device's fingerprint, face or PIN, giving a reason; true when
/// the user passed. False when they gave up or it failed.
final authenticateProviderGlitch =
    Provider<Future<bool> Function(String reason)>(
      (ref) => (reason) async {
        try {
          return await LocalAuthentication().authenticate(
            localizedReason: reason,
            biometricOnly: false,
            persistAcrossBackgrounding: true,
          );
        } catch (error, stack) {
          recordError(error, stack: stack, source: 'private_shelf');
          return false;
        }
      },
    );

final shelfMovesProviderGlitch = Provider<int>((ref) {
  shelfMovesGlitch.addListener(ref.invalidateSelf);
  ref.onDispose(() => shelfMovesGlitch.removeListener(ref.invalidateSelf));
  return shelfMovesGlitch.value;
});

final privateWorksProviderGlitch = StreamProvider.autoDispose
    .family<List<Manga>, ItemType>(
      (ref, itemType) => watchPrivateWorksGlitch(itemType),
    );
