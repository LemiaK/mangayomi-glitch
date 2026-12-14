import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/services/color/color_catalog_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';

void main() {
  late Directory root;
  late HttpServer server;
  final bytes = Uint8List.fromList(List.generate(4096, (i) => i % 251));

  setUp(() async {
    root = await Directory.systemTemp.createTemp('color_store');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      // Model hosts answer with a redirect to their storage.
      if (request.uri.path == '/model') {
        await request.response.redirect(Uri(path: '/stored'));
        return;
      }
      request.response.add(bytes);
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });

  UpscaleModelStoreGlitch store({String? hash}) {
    final sum = hash ?? sha256.convert(bytes).toString();
    return UpscaleModelStoreGlitch(
      directory: () async => root,
      platform: 'android',
      catalog: {
        'shared-30': {
          'url': 'http://${server.address.address}:${server.port}/model',
          'size': bytes.length,
          'sha256': sum,
          'files': {
            'model.onnx': {'size': bytes.length, 'sha256': sum},
          },
        },
      },
    );
  }

  test('every color model has a pinned, checked address', () {
    expect(
      ColorModelGlitch.models.map((model) => model.id),
      colorModelIdsGlitch,
    );
    final all = UpscaleModelStoreGlitch(platform: 'android');
    for (final model in ColorModelGlitch.models) {
      final spec = all.spec(model.id);
      expect(
        spec['url'],
        matches(RegExp(r'^https://huggingface\.co/.+/resolve/[0-9a-f]{40}/')),
      );
      expect(spec['sha256'], hasLength(64));
      expect((spec['files'] as Map)['model.onnx']['size'], spec['size']);
    }
  });

  test('a single model file installs, is found again and is deleted', () async {
    final first = store();
    await first.download(30);
    expect(first.installedModes, {30});
    final path = await first.pathFor(30);
    expect(await File('$path/model.onnx').readAsBytes(), bytes);

    final second = store();
    await second.load();
    expect(second.installedModes, {30});
    await second.remove(30);
    expect(second.installedModes, isEmpty);
    expect(await Directory(path!).exists(), isFalse);
  });

  test('a file that is not the published one is refused', () async {
    final bad = store(hash: '0' * 64);
    await expectLater(bad.download(30), throwsFormatException);
    expect(bad.installedModes, isEmpty);
    expect(bad.progress, isEmpty);
  });

  test('a model cut short on disk is not offered', () async {
    final first = store();
    await first.download(30);
    final file = File('${await first.pathFor(30)}/model.onnx');
    await file.writeAsBytes(bytes.sublist(0, 100));
    final second = store();
    await second.load();
    expect(second.installedModes, isEmpty);
  });
}
