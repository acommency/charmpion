import 'dart:async';
import 'package:get/get.dart';
import 'api_service.dart';

/// Polls the unread count while the app is open so the bell badge stays
/// current. Push notifications need a Firebase project, which is not set up.
class NotificationService extends GetxService {
  final unread = 0.obs;
  Timer? _timer;
  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    ever(_api.user, (Map<String, dynamic>? user) {
      if (user == null) {
        unread.value = 0;
      } else {
        refreshCount();
      }
    });
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refreshCount());
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  Future<void> refreshCount() async {
    if (_api.user.value == null) return;
    try {
      unread.value = await _api.unreadNotifications();
    } catch (_) {}
  }
}
