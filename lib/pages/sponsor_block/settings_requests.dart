import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:get/get.dart';

/// Independent refreshes: a manual readiness check must not drop user info.
class SponsorSettingsRequests {
  final serverStatus = Rxn<bool>();
  final userInfo = LoadingState<UserInfo>.loading().obs;
  int _serverGeneration = 0;
  int _userGeneration = 0;
  bool _disposed = false;

  Future<void> checkServer(
    Future<LoadingState<void>> Function() request,
  ) async {
    if (_disposed) return;
    final generation = ++_serverGeneration;
    serverStatus.value = null;
    bool ready;
    try {
      ready = (await request()).isSuccess;
    } catch (_) {
      ready = false;
    }
    if (generation == _serverGeneration) serverStatus.value = ready;
  }

  Future<void> loadUser(
    Future<LoadingState<UserInfo>> Function() request,
  ) async {
    if (_disposed) return;
    final generation = ++_userGeneration;
    userInfo.value = LoadingState.loading();
    LoadingState<UserInfo> result;
    try {
      result = await request();
    } catch (_) {
      result = const Error('服务器错误');
    }
    if (generation == _userGeneration) userInfo.value = result;
  }

  void dispose() {
    _disposed = true;
    _serverGeneration++;
    _userGeneration++;
  }
}
