import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 源码门禁：Row 溢出修复（N2 + B6）。
///
/// 背景：弹幕设置面板 / 音频页 / 番剧点评 / 动态发布页里多条 `Row` 的
/// 非弹性子项拿到无界主约束，长文案或大字号会 RIGHT OVERFLOW；关闭定时器的
/// 「倒计时结束」行在长文案/大字号下也会横向溢出，改用 `Wrap` 换行。
/// 本测试断言这些位置现在有 `Flexible`/`Expanded` + ellipsis 保护，定时器行
/// 使用可换行的 `Wrap`。
///
/// 阴性对照（见最后一组）：
/// - 把某一处 `Flexible`/`Expanded` 去掉、退回未包裹的 `Row` 片段 ⇒ 对应断言变红；
/// - 把旧式 `Expanded(child: Column)` 作者行片段放回 ⇒ 收窄断言变红；
/// - 把定时器行退回裸 `Row` ⇒ Wrap 断言变红。
void main() {
  String read(String path) => File(path).readAsStringSync();

  /// 取包含 [marker] 的行窗口，避免整文件匹配把别处的保护当成本处保护。
  String windowAround(
    String src,
    String marker, {
    int before = 4,
    int after = 14,
  }) {
    final lines = src.split('\n');
    final idx = lines.indexWhere((line) => line.contains(marker));
    expect(idx, isNonNegative, reason: '未找到标记: $marker');
    final start = (idx - before).clamp(0, lines.length);
    final end = (idx + after + 1).clamp(0, lines.length);
    return lines.sublist(start, end).join('\n');
  }

  /// 文案被 `Flexible`/`Expanded` 包住且带 ellipsis 截断。
  final flexibleTextGuard = RegExp(
    r'(Flexible|Expanded)\s*\(\s*child:\s*(const\s+)?(Text|TextButton)\s*\(',
    dotAll: true,
  );

  bool hasEllipsis(String src) =>
      src.contains('overflow: TextOverflow.ellipsis');

  final rowMainAxisMinRe = RegExp(
    r'Row\(\s*mainAxisSize:\s*MainAxisSize\.min,',
  );
  final flexColumnRe = RegExp(r'Flexible\s*\(\s*child:\s*Column\s*\(');
  final expandedColumnRe = RegExp(r'Expanded\s*\(\s*child:\s*Column\s*\(');

  void expectProtected(
    String file,
    String marker, {
    int before = 4,
    int after = 14,
    bool requireEllipsis = true,
  }) {
    final src = read(file);
    final window = windowAround(src, marker, before: before, after: after);
    expect(
      flexibleTextGuard.hasMatch(window),
      isTrue,
      reason: '$file 的「$marker」所在 Row 缺 Flexible/Expanded 保护',
    );
    if (requireEllipsis) {
      expect(
        hasEllipsis(window),
        isTrue,
        reason: '$file 的「$marker」文案缺 overflow: TextOverflow.ellipsis',
      );
    }
  }

  group('A-2 弹幕设置面板：智能云屏蔽行 + 滑块标题行', () {
    const file = 'lib/pages/video/widgets/header_mixin.dart';
    final src = read(file);

    test('智能云屏蔽行给 Text 加 Flexible + ellipsis', () {
      final window = windowAround(
        src,
        '智能云屏蔽 \${DanmakuOptions.danmakuWeight} 级',
        before: 4,
        after: 22,
      );
      expect(flexibleTextGuard.hasMatch(window), isTrue);
      expect(hasEllipsis(window), isTrue);
      // 屏蔽管理按钮本身保留（修复不能把入口弄丢）。
      expect(window.contains("屏蔽管理("), isTrue);
    });

    test('9 条滑块标题行（A-10 同族）都给文案加 Flexible + ellipsis', () {
      const markers = [
        "显示区域 \${(DanmakuOptions.danmakuShowArea * 100).toStringAsFixed(1)}%",
        "不透明度 \${(plPlayerController.danmakuOpacity * 100).toStringAsFixed(1)}%",
        '字体粗细 \${DanmakuOptions.danmakuFontWeight + 1}（可能无法精确调节）',
        '描边粗细 \${DanmakuOptions.danmakuStrokeWidth}',
        "字体大小 \${(DanmakuOptions.danmakuFontScale * 100).toStringAsFixed(1)}%",
        "全屏字体大小 \${(DanmakuOptions.danmakuFontScaleFS * 100).toStringAsFixed(1)}%",
        '滚动弹幕时长 \${DanmakuOptions.danmakuDuration} 秒',
        '静态弹幕时长 \${DanmakuOptions.danmakuStaticDuration} 秒',
        '弹幕行高 \${DanmakuOptions.danmakuLineHeight}',
      ];
      for (final marker in markers) {
        expectProtected(file, marker, before: 3, after: 10);
      }
    });
  });

  group('A-3/A-4 音频页信息区', () {
    const file = 'lib/pages/audio/view.dart';

    test('UP 主昵称 Row：maxLines 1 + ellipsis 包在 Flexible 里', () {
      expectProtected(file, 'audioItem.owner.name', before: 8, after: 6);
      final src = read(file);
      final window = windowAround(
        src,
        'audioItem.owner.name',
        before: 8,
        after: 6,
      );
      expect(window.contains('maxLines: 1'), isTrue);
    });

    test('播放量/日期/bvid 统计 Row：Text.rich 包在 Expanded 里', () {
      final src = read(file);
      final window = windowAround(
        src,
        'NumUtils.numFormat(audioItem.stat.view)',
        before: 8,
        after: 12,
      );
      expect(
        RegExp(
          r'Expanded\s*\(\s*child:\s*Text\.rich\s*\(',
          dotAll: true,
        ).hasMatch(window),
        isTrue,
        reason: '统计 Text.rich 必须包在 Expanded/Flexible 中以获得有界宽度',
      );
    });
  });

  group('A-6 番剧点评作者名 Row', () {
    test('作者名包在 Flexible 里并 ellipsis，外层 Row 收窄到内容宽度', () {
      const file = 'lib/pages/pgc_review/child/view.dart';
      expectProtected(file, 'author.uname!', before: 28, after: 18);
      final window = windowAround(
        read(file),
        'author.uname!',
        before: 28,
        after: 18,
      );
      expect(
        rowMainAxisMinRe.hasMatch(window),
        isTrue,
        reason: '外层 Row 需 mainAxisSize.min，避免点作者行右侧空白也触发跳转',
      );
      expect(
        flexColumnRe.hasMatch(window),
        isTrue,
        reason: 'Column 需 Flexible（非 Expanded）以获得有界宽且不撑满整行',
      );
      expect(
        expandedColumnRe.hasMatch(window),
        isFalse,
        reason: 'Expanded 会撑满整行，把右侧空白也纳入作者行点击区',
      );
      // 等级图标保持存在。
      expect(window.contains('BiliUtils.levelPicture'), isTrue);
    });
  });

  group('A-9 动态发布页话题行', () {
    test('话题文本包在 Flexible 里并 ellipsis', () {
      expectProtected(
        'lib/pages/dynamics_create/view.dart',
        '_topic.value!.second',
        before: 55,
        after: 14,
      );
    });
  });

  group('B6 关闭定时器「倒计时结束」行', () {
    test('改用 Wrap 换行并保留横向间距', () {
      const file = 'lib/services/shutdown_timer_service.dart';
      final window = windowAround(
        read(file),
        '倒计时结束:',
        before: 8,
        after: 12,
      );
      expect(window.contains('Wrap('), isTrue);
      expect(window.contains('spacing: 12'), isTrue);
      expect(window.contains('runSpacing:'), isTrue);
      expect(
        RegExp(r'crossAxisAlignment:\s*WrapCrossAlignment\.center').hasMatch(
          window,
        ),
        isTrue,
      );
    });
  });

  group('阴性对照：检测器能识别未保护片段', () {
    test('旧的无保护 Row 片段不被 flexibleTextGuard 认可', () {
      // A-2 修复前的原样片段（Text 与 TextButton 同 Row、都无弹性）。
      const legacyDanmakuRow = '''
Row(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: [
    Text('智能云屏蔽 3 级'),
    TextButton(
      onPressed: null,
      child: Text("屏蔽管理(12)"),
    ),
  ],
)
''';
      expect(flexibleTextGuard.hasMatch(legacyDanmakuRow), isFalse);
      expect(hasEllipsis(legacyDanmakuRow), isFalse);

      // A-3 修复前的原样片段（昵称无 maxLines/ellipsis）。
      const legacyOwnerRow = '''
Row(
  spacing: 6,
  mainAxisSize: MainAxisSize.min,
  children: [
    NetworkImgLayer(src: audioItem.owner.avatar, width: 22, height: 22),
    Text(audioItem.owner.name),
  ],
)
''';
      expect(flexibleTextGuard.hasMatch(legacyOwnerRow), isFalse);
    });

    test('旧式 Expanded(child: Column) 作者行片段不被收窄断言认可', () {
      const legacyAuthorRow = '''
Row(
  children: [
    NetworkImgLayer(height: 34, width: 34, src: author.avatar),
    const SizedBox(width: 10),
    Expanded(
      child: Column(
        children: [Flexible(child: Text(author.uname!))],
      ),
    ),
  ],
)
''';
      expect(rowMainAxisMinRe.hasMatch(legacyAuthorRow), isFalse);
      expect(expandedColumnRe.hasMatch(legacyAuthorRow), isTrue);
      expect(flexColumnRe.hasMatch(legacyAuthorRow), isFalse);
    });

    test('旧的裸 Row 定时器行不被 Wrap 断言认可', () {
      const legacyTimerRow = '''
Row(
  spacing: 12,
  children: [
    const Text('倒计时结束:', style: titleStyle),
  ],
)
''';
      expect(legacyTimerRow.contains('Wrap('), isFalse);
    });
  });
}
