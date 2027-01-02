import 'package:PiliPlus/plugin/pl_player/utils/android_hdr_output.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class _Player extends Fake implements NativePlayer {
  @override
  bool disposed = false;
  @override
  final state = PlayerState();
  final properties = {
    'wid': '123',
    'hwdec': 'auto-safe',
    'vo': 'gpu',
    'vid': '2',
  };
  final writes = <String>[];

  @override
  String getProperty(String property) => properties[property] ?? '';
  @override
  void setProperty(String property, String value) {
    writes.add('$property=$value');
    properties[property] = value;
  }
}

class _Controller extends PlatformVideoController {
  _Controller(_Player player)
    : super(player, AndroidHdrConfiguration(hwdec: 'auto-safe'));

  @override
  Future<void>? setSize({int? width, int? height}) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const params = VideoParams(gamma: 'pq', w: 3840, h: 2160);

  test('respects software and copy-only decoder preferences', () {
    for (final value in [null, 'no', 'mediacodec-copy', 'auto-copy']) {
      expect(AndroidHdrOutput.allowsDirect(value), isFalse);
    }
    for (final value in ['auto', 'auto-safe', 'mediacodec,auto-safe']) {
      expect(AndroidHdrOutput.allowsDirect(value), isTrue);
    }
  });

  test('requires HDR display and decoder for the actual stream', () async {
    const channel = MethodChannel(AndroidHdrOutput.viewType);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var response = 'display';
    final queries = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      queries.add(call);
      return response;
    });
    const pq = VideoParams(gamma: 'pq', w: 3840, h: 2160);
    const hlg = VideoParams(gamma: 'hlg', w: 1920, h: 1080);
    const sdr = VideoParams(gamma: 'bt.1886', w: 1920, h: 1080);
    expect(await AndroidHdrOutput.unsupportedReason(sdr, 'hevc'), isNotNull);
    expect(await AndroidHdrOutput.unsupportedReason(pq, 'h264'), isNotNull);
    expect(queries, isEmpty);
    expect(
      await AndroidHdrOutput.unsupportedReason(pq, 'hevc'),
      contains('屏幕'),
    );
    expect(queries.single.arguments, {
      'gamma': 'pq',
      'mime': 'video/hevc',
      'width': 3840,
      'height': 2160,
    });
    response = 'decoder';
    expect(
      await AndroidHdrOutput.unsupportedReason(hlg, 'vp9'),
      contains('解码器'),
    );
    response = 'supported';
    expect(await AndroidHdrOutput.unsupportedReason(hlg, 'av1'), isNull);
    expect(queries.last.arguments['mime'], 'video/av01');
    expect(queries.last.arguments['gamma'], 'hlg');
  });

  testWidgets('waits for the texture, switches and restores by surface id', (
    tester,
  ) async {
    final player = _Player();
    final controller = _Controller(player);
    final output = AndroidHdrOutput(controller, params, fail)..attach(456);
    expect(player.writes, isEmpty);
    controller.rect.value = const Rect.fromLTWH(0, 0, 3840, 2160);
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.configuration.vo, isNot('gpu'));
    expect(player.writes, [
      'hwdec=mediacodec',
      'wid=456',
      'vo=mediacodec_embed',
    ]);
    player.properties['current-vo'] = 'mediacodec_embed';
    player.properties['hwdec-current'] = 'mediacodec';
    player.properties['vo-configured'] = 'yes';
    await tester.pump(const Duration(seconds: 5));
    output
      ..attach(789)
      ..detach(456);
    expect(player.properties['wid'], '789');
    output.close();
    expect(controller.configuration.vo, 'gpu');
    expect(player.properties['wid'], '123');
    expect(player.properties['hwdec'], 'auto-safe');
    expect(player.properties['vo'], 'gpu');
    output.attach(456);
    expect(player.properties['wid'], '123');
  });

  testWidgets(
    'never embeds an invalid surface, recovers failed hardware decode',
    (tester) async {
      final player = _Player();
      final controller = _Controller(player);
      controller.rect.value = const Rect.fromLTWH(0, 0, 3840, 2160);
      final failures = <String>[];
      final output = AndroidHdrOutput(controller, params, failures.add)
        ..attach(0)
        ..attach(-1);
      expect(player.writes, isEmpty);
      expect(failures, hasLength(2));
      output.attach(456);
      player.properties['current-vo'] = 'mediacodec_embed';
      player.properties['hwdec-current'] = 'mediacodec-copy';
      player.properties['vid'] = 'no';
      await tester.pump(const Duration(seconds: 4));
      expect(failures, hasLength(3));
      output.close();
      expect(player.properties['vid'], '2');
      expect(player.properties['wid'], '123');
    },
  );

  testWidgets('unloading does not rebind the previous texture', (tester) async {
    final player = _Player();
    final controller = _Controller(player);
    controller.rect.value = const Rect.fromLTWH(0, 0, 1920, 1080);
    AndroidHdrOutput(controller, params, fail)
      ..attach(456)
      ..close(restoreTexture: false);
    expect(controller.configuration.vo, 'gpu');
    expect(player.properties['wid'], '0');
    expect(player.properties['vo'], 'null');
    expect(player.properties['hwdec'], 'auto-safe');
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('pop hides only the current surface before decoder teardown', (
    tester,
  ) async {
    final player = _Player();
    final controller = _Controller(player);
    controller.rect.value = const Rect.fromLTWH(0, 0, 3840, 2160);
    final output = AndroidHdrOutput(controller, params, fail);
    output
      ..attach(456, hideSurface: () => fail('stale surface'))
      ..detach(456)
      ..attach(789, hideSurface: () => player.writes.add('hide'))
      ..detach(456);
    player.writes.clear();
    output
      ..close(restoreTexture: false)
      ..close()
      ..detach(789);
    expect(player.writes, ['hide', 'vo=null', 'wid=0', 'hwdec=auto-safe']);
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('permanent buffering does not suppress fallback forever', (
    tester,
  ) async {
    final player = _Player();
    player.state.buffering = true;
    final failures = <String>[];
    final output = AndroidHdrOutput(_Controller(player), params, failures.add)
      ..attach(456);
    await tester.pump(const Duration(seconds: 13));
    expect(failures, hasLength(1));
    expect(player.writes, isEmpty);
    output.close();
  });
}
