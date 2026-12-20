import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/models.dart';

/// Local notifications for new podcast episodes.
class PodcastNotifier {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _channelId = 'new_episodes';

  Future<void> init() async {
    if (_ready) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> requestPermission() async {
    if (!Platform.isAndroid) return;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (_) {}
  }

  Future<void> showNewEpisode({
    required Show show,
    required Episode episode,
    int count = 1,
  }) async {
    if (!_ready) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        'New episodes',
        channelDescription: 'Tells you when a followed podcast publishes an episode',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        styleInformation: BigTextStyleInformation(''),
      ),
    );
    final title = count > 1 ? '$count new episodes' : 'New episode';
    final body = count > 1 ? '${show.title}: $count new episodes' : '${show.title}: ${episode.title}';
    try {
      await _plugin.show(
        id: episode.id.hashCode & 0x7fffffff,
        title: title,
        body: body,
        notificationDetails: details,
        payload: episode.id,
      );
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
