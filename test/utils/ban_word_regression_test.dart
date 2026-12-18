import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 第二道闸：源码扫描。关键词过滤的四个字段初始化必须经由
/// `buildFilterRegExp`，且 `lib/` 下不得再有 `RegExp(Pref.banWord*)` 裸编译。
void main() {
  final root = Directory('lib');

  test('lib/ 下不存在 RegExp(Pref.banWord*) 裸编译', () {
    final offenders = <String>[];
    for (final entity in root.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (RegExp(r'RegExp\(\s*Pref\.banWord').hasMatch(lines[i])) {
          offenders.add('${entity.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty, reason: '裸编译位置: $offenders');
  });

  group('四个过滤字段的初始化经由 buildFilterRegExp（相对位置断言）', () {
    void assertFieldBuiltViaHelper(String path, String field) {
      final lines = File(path).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (!line.contains('RegExp $field')) continue;
        // 从字段声明行开始找终结分号，声明体内必须调用 buildFilterRegExp
        final buffer = StringBuffer();
        for (
          var j = i;
          j < lines.length && !buffer.toString().contains(';');
          j++
        ) {
          buffer.write(lines[j]);
        }
        final declaration = buffer.toString();
        expect(
          declaration.contains('buildFilterRegExp'),
          isTrue,
          reason: '$path 的 $field 未经由 buildFilterRegExp 初始化: $declaration',
        );
        // 且声明体内不得直接裸编译（buildFilterRegExp 自身含 'RegExp(' 子串，
        // 用前置空格区分直接调用：直接调用写作 `= RegExp(` 或 ` RegExp(`）
        expect(
          declaration.contains(' RegExp('),
          isFalse,
          reason: '$path 的 $field 仍直接裸编译: $declaration',
        );
        return;
      }
      fail('$path 中找不到字段 $field 的声明');
    }

    test('VideoHttp.zoneRegExp', () {
      assertFieldBuiltViaHelper('lib/http/video.dart', 'zoneRegExp');
    });

    test('RecommendFilter.rcmdRegExp', () {
      assertFieldBuiltViaHelper(
        'lib/utils/recommend_filter.dart',
        'rcmdRegExp',
      );
    });

    test('ReplyGrpc.replyRegExp', () {
      assertFieldBuiltViaHelper('lib/grpc/reply.dart', 'replyRegExp');
    });

    test('DynamicsDataModel.banWordForDyn', () {
      assertFieldBuiltViaHelper(
        'lib/models/dynamics/result.dart',
        'banWordForDyn',
      );
    });

    test('设置页 getBanWordModel 的 onChanged 也经由 buildFilterRegExp', () {
      final lines = File(
        'lib/pages/setting/models/model.dart',
      ).readAsLinesSync();
      final idx = lines.indexWhere((l) => l.contains('onChanged('));
      expect(idx, greaterThanOrEqualTo(0));
      final call = lines
          .where((l) => l.contains('onChanged(buildFilterRegExp'))
          .toList();
      expect(call, isNotEmpty, reason: 'getBanWordModel 保存时仍裸编译用户输入');
    });
  });
}
