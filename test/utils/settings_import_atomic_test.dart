import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// 设置整箱导入的原子性（Batch6 B3-03）。
///
/// 旧实现 `clear()` 后 `putAll()`：`putAll` 一失败，`setting`/`video` 箱已空 ⇒
/// 音量/播放器/主题等全部回落 defaultValue。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - 恢复 `clear() + putAll()`：第一组「旧值仍可读」红、第二组「keep 保留」红；
///
/// 第三组是**正向回归守卫**：基线（Batch4 B3-01 之后）已经是串行 `await` 两箱，
/// 这一例在基线上也绿；它防止后续有人改回 `Future.wait` 并行。
/// （FINDINGS-B3 / PLAN 引用的 `Future.wait` 代码已不存在。）
void main() {
  late FakeBox<dynamic> setting;
  late FakeBox<dynamic> video;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    video = FakeBox<dynamic>('video');
    // `Pref` 的静态箱在首次访问时从 GStorage 取值，这里先注入再触发导入。
    GStorage.setting = setting;
    GStorage.video = video;
  });

  setUp(() {
    setting
      ..data.clear()
      ..failOnKey = null;
    video
      ..data.clear()
      ..failOnKey = null;
  });

  test('putAll 失败：旧值仍可读、异常上抛、新键被回滚', () async {
    setting.data['volume'] = 50;
    setting.failOnKey = 'b'; // 先写 volume=100，再在 b 上炸

    await expectLater(
      GStorage.importAllJsonSettings({
        'setting': {'volume': 100, 'b': 1},
      }),
      throwsA(isA<StateError>()),
    );

    expect(setting.get('volume'), 50, reason: '回滚后旧值必须仍可读');
    expect(setting.containsKey('b'), isFalse, reason: '失败的新键不能残留');
  });

  test('不清箱：归档里没有的键保留旧值', () async {
    setting.data
      ..['volume'] = 50
      ..['keep'] = 1;

    await GStorage.importAllJsonSettings({
      'setting': {'volume': 80},
    });

    expect(setting.get('volume'), 80);
    expect(setting.get('keep'), 1, reason: '未出现在归档里的键不能被 clear 掉');
  });

  test('两箱串行：设置箱失败时 video 箱未被动过', () async {
    setting.data['volume'] = 50;
    setting.failOnKey = 'bad';
    video.data['playRepeat'] = 2;

    await expectLater(
      GStorage.importAllJsonSettings({
        'setting': {'volume': 100, 'bad': 1},
        'video': {'playRepeat': 0},
      }),
      throwsA(isA<StateError>()),
    );

    // 基线已是串行，这一例不区分新旧实现；等一拍是为了让潜在的并行实现也暴露。
    await Future<void>.delayed(Duration.zero);
    expect(video.get('playRepeat'), 2, reason: '前一个箱失败时后一个箱保持原样');
  });
}

/// 只实现导入路径用到的 `Box` API；其余成员直接炸，避免测试悄悄依赖未实现语义。
class FakeBox<T> implements Box<T> {
  FakeBox(this.name);

  @override
  final String name;

  final Map<dynamic, T> data = {};

  /// 写到这里时抛错，用来模拟磁盘满 / 落盘失败。
  Object? failOnKey;

  @override
  bool get isOpen => true;

  @override
  bool get lazy => false;

  @override
  String? get path => null;

  @override
  Iterable<dynamic> get keys => data.keys;

  @override
  Iterable<T> get values => data.values;

  @override
  int get length => data.length;

  @override
  bool get isEmpty => data.isEmpty;

  @override
  bool get isNotEmpty => data.isNotEmpty;

  @override
  Map<dynamic, T> toMap() => Map<dynamic, T>.from(data);

  @override
  bool containsKey(dynamic key) => data.containsKey(key);

  @override
  T? get(dynamic key, {T? defaultValue}) =>
      data.containsKey(key) ? data[key] : defaultValue;

  @override
  Future<void> put(dynamic key, T value) async {
    if (failOnKey != null && key == failOnKey) {
      throw StateError('put 失败：$key');
    }
    data[key] = value;
  }

  @override
  Future<void> putAll(Map<dynamic, T> entries) async {
    for (final entry in entries.entries) {
      if (failOnKey != null && entry.key == failOnKey) {
        throw StateError('putAll 失败：${entry.key}');
      }
      data[entry.key] = entry.value;
    }
  }

  @override
  Future<void> delete(dynamic key) async {
    data.remove(key);
  }

  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    for (final key in keys) {
      data.remove(key);
    }
  }

  @override
  Future<int> clear() async {
    final count = data.length;
    data.clear();
    return count;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FakeBox.${invocation.memberName} 未实现');
}
