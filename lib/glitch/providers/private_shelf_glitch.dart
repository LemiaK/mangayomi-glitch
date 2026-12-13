import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/utils/error_toast.dart';

export 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart';

/// Whether this device has a screen lock to open the private shelf with. The
/// shelf takes no works without one, as nothing would keep it closed.
final deviceLockAvailableProviderGlitch = FutureProvider.autoDispose<bool>((
  ref,
) async {
  if (Platform.isLinux) return false;
  try {
    return await LocalAuthentication().isDeviceSupported();
  } catch (_) {
    return false;
  }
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

final privateWorksProviderGlitch = StreamProvider.autoDispose
    .family<List<Manga>, ItemType>(
      (ref, itemType) => watchPrivateWorksGlitch(itemType),
    );
