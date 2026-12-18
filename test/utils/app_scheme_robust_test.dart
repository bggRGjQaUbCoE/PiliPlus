import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:flutter_test/flutter_test.dart';

/// 深链解析对外部输入的健壮性（Batch6 F3-05）。
///
/// 深链来自分享/系统投递，任何人都能构造；旧实现直接 `int.parse` 和
/// `pathSegs[i]` ⇒ `FormatException`/`RangeError` 冒到 uriLinkStream 的 zone，
/// 用户侧只看到「点链接没反应」。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - 去掉 `pathSegs.length < 4` 前置校验：第一例抛 `RangeError`；
/// - 恢复 `int.parse(pathSegs[1])` / `int.parse(cid)`：第二、三例抛
///   `FormatException`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('畸形深链返回 false 且不抛', () {
    test('bilibili://comment/detail/17（段数不足）', () async {
      final ok = await PiliScheme.routePush(
        Uri.parse('bilibili://comment/detail/17'),
      );
      expect(ok, isFalse);
    });

    test('bilibili://comment/detail/ab/ad/12（business_id 非数字）', () async {
      final ok = await PiliScheme.routePush(
        Uri.parse('bilibili://comment/detail/ab/ad/12'),
      );
      expect(ok, isFalse);
    });

    test('bilibili://video/123?cid=abc（cid 非数字）', () async {
      final ok = await PiliScheme.routePush(
        Uri.parse('bilibili://video/123?cid=abc'),
      );
      expect(ok, isFalse);
    });
  });
}
