part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveLikeMixin on GetxController, _LiveDataMixin {
  Future<void> onLike(int clickTime) async {
    if (!isMainLogin) {
      logger.i('onLiveLike: $clickTime');
      return;
    }
    final res = await LiveHttp.liveLikeReport(
      clickTime: clickTime,
      roomId: roomId,
      uid: mid,
      anchorId: roomInfoH5.value?.roomInfo?.uid,
    );
    if (isClosed) {
      return;
    }
    if (res.isSuccess) {
      SmartDialog.showToast('点赞成功');
    } else {
      res.toast();
    }
  }
}
