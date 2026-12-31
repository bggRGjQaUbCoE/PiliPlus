import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/common_data_controller.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _List extends CommonListController<List<int>, int> {
  int attempts = 0;

  @override
  Future<LoadingState<List<int>>> customGetData() async {
    if (++attempts == 1) throw const FormatException();
    return const Success([1]);
  }
}

class _Page extends CommonDataController<int, int> {
  int attempts = 0;

  @override
  Future<LoadingState<int>> customGetData() async => const Success(1);

  @override
  bool customHandleResponse(bool isRefresh, Success<int> response) {
    if (++attempts == 1) throw const FormatException();
    return false;
  }
}

void main() {
  test(
    'refresh works again after an exception while fetching a list',
    () async {
      final controller = _List();
      addTearDown(controller.onClose);
      await expectLater(controller.onRefresh(), throwsFormatException);
      await controller.onRefresh();
      expect(controller.attempts, 2);
      expect(controller.loadingState.value.data, [1]);
    },
  );

  test('a failed response handler does not block the next refresh', () async {
    final controller = _Page();
    addTearDown(controller.onClose);
    await expectLater(controller.onRefresh(), throwsFormatException);
    await controller.onRefresh();
    expect(controller.attempts, 2);
    expect(controller.loadingState.value.data, 1);
  });
}
