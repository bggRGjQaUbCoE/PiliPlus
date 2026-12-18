import 'package:PiliPlus/utils/permission_handler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

/// 权限回调按 `Permission` 分槽（Batch9 F3-10）。
///
/// 口径：每种权限各存自己的六种结果回调，`Permission.x.request()` 只触发 x 自己
/// 那一份；拒绝相机不能跑出麦克风的文案/跳设置。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - 把回调改回 6 个共享的 `static VoidCallback?`：第 1、3 组红（拒绝相机
///   同时/代替麦克风的回调被调用，后注册覆盖先注册）。
void main() {
  setUp(() {
    _FakePermissionHandlerPlatform.statuses = {};
    PermissionHandlerPlatform.instance = _FakePermissionHandlerPlatform();
    PermissionActions.resetCallbacks();
  });

  group('两个权限各注册回调，只触发自己那一份（F3-10）', () {
    test('拒绝相机只调相机的 denied 回调', () async {
      var cameraDenied = 0;
      var micDenied = 0;
      Permission.camera.onDeniedCallback(() => cameraDenied++);
      Permission.microphone.onDeniedCallback(() => micDenied++);

      _FakePermissionHandlerPlatform.statuses = {
        Permission.camera: PermissionStatus.denied,
        Permission.microphone: PermissionStatus.denied,
      };

      expect(await Permission.camera.request(), PermissionStatus.denied);
      expect(cameraDenied, 1);
      expect(micDenied, 0);

      expect(await Permission.microphone.request(), PermissionStatus.denied);
      expect(cameraDenied, 1);
      expect(micDenied, 1);
    });

    test('结果状态与权限都对得上：相机永久拒绝、麦克风只是拒绝', () async {
      final calls = <String>[];
      Permission.camera
        ..onDeniedCallback(() => calls.add('camera:denied'))
        ..onPermanentlyDeniedCallback(() => calls.add('camera:permanently'));
      Permission.microphone
        ..onDeniedCallback(() => calls.add('microphone:denied'))
        ..onPermanentlyDeniedCallback(
          () => calls.add('microphone:permanently'),
        );

      _FakePermissionHandlerPlatform.statuses = {
        Permission.camera: PermissionStatus.permanentlyDenied,
        Permission.microphone: PermissionStatus.denied,
      };

      await Permission.camera.request();
      expect(calls, ['camera:permanently']);

      calls.clear();
      await Permission.microphone.request();
      expect(calls, ['microphone:denied']);
    });
  });

  group('同一权限的槽位语义（F3-10）', () {
    test('后注册覆盖同权限先注册', () async {
      final calls = <String>[];
      Permission.camera.onDeniedCallback(() => calls.add('first'));
      Permission.camera.onDeniedCallback(() => calls.add('second'));
      Permission.microphone.onDeniedCallback(() => calls.add('mic'));

      _FakePermissionHandlerPlatform.statuses = {
        Permission.camera: PermissionStatus.denied,
      };

      await Permission.camera.request();
      expect(calls, ['second']);
    });

    test('传 null 清掉该权限该状态的回调', () async {
      var called = 0;
      Permission.camera.onDeniedCallback(() => called++);
      Permission.camera.onDeniedCallback(null);

      _FakePermissionHandlerPlatform.statuses = {
        Permission.camera: PermissionStatus.denied,
      };

      await Permission.camera.request();
      expect(called, 0);
    });

    test('没注册回调的权限拒绝时不抛', () async {
      _FakePermissionHandlerPlatform.statuses = {
        Permission.notification: PermissionStatus.permanentlyDenied,
      };

      expect(
        await Permission.notification.request(),
        PermissionStatus.permanentlyDenied,
      );
    });
  });
}

class _FakePermissionHandlerPlatform extends PermissionHandlerPlatform {
  static Map<Permission, PermissionStatus> statuses = {};

  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async =>
      statuses[permission] ?? PermissionStatus.denied;

  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(
    List<Permission> permissions,
  ) async => {
    for (final permission in permissions)
      permission: statuses[permission] ?? PermissionStatus.denied,
  };
}
