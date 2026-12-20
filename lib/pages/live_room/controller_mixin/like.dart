part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveLikeMixin on GetxController, _LiveDataMixin {
  static const _likeBatchDelay = Duration(milliseconds: 800);
  static const _longPressLikeCount = 30;

  Timer? _likeClickTimer;
  final RxInt likeClickTime = 0.obs;

  void _stopLiveLikeTimer() {
    _likeClickTimer?.cancel();
    _likeClickTimer = null;
  }

  void onLikePressStart() {
    _stopLiveLikeTimer();
  }

  void _scheduleLikeBatch() {
    if (likeClickTime.value <= 0) {
      return;
    }
    _stopLiveLikeTimer();
    _likeClickTimer = Timer(_likeBatchDelay, onLike);
  }

  void onLikeTap() {
    likeClickTime.value++;
    _scheduleLikeBatch();
  }

  void onLikeGestureCancel() {
    _scheduleLikeBatch();
  }

  Future<void> onLikeLongPress() async {
    _scheduleLikeBatch();
    if (!isMainLogin || isClosed) {
      return;
    }
    await _reportLike(_longPressLikeCount);
  }

  Future<void> onLike() async {
    _stopLiveLikeTimer();
    final clickTime = likeClickTime.value;
    if (clickTime <= 0) {
      return;
    }
    likeClickTime.value = 0;
    if (!isMainLogin) {
      return;
    }
    await _reportLike(clickTime);
  }

  Future<void> _reportLike(int clickTime) async {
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

  @override
  void onClose() {
    _stopLiveLikeTimer();
    super.onClose();
  }
}
