class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  factory NotificationService() => instance;

  Future<void> init() async {
    await Future.delayed(const Duration(milliseconds: 100));
  }

  void Function(String? payload)? onNotificationTap;
}
