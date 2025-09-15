// lib/push_notifications.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Uygulama genelinde sayfa yönlendirmek için.
/// MaterialApp'ta `navigatorKey: navigatorKey` verilmiş olmalı.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// -------------------- Local bildirim (foreground görünümü) --------------------
final FlutterLocalNotificationsPlugin _fln = FlutterLocalNotificationsPlugin();

const AndroidNotificationChannel _defaultAndroidChannel =
    AndroidNotificationChannel(
      'fisilti_default', // AndroidManifest'teki channel id ile aynı
      'Genel Bildirimler',
      description: 'Uygulamanın varsayılan bildirim kanalı',
      importance: Importance.high,
    );

// --- In-app banner (Instagram tarzı) için aktif overlay referansı ---
OverlayEntry? _activeBanner;

// -------------------- Arka plan FCM handler (top-level olmalı) ----------------
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // already initialized
  }
  // debugPrint('BG message: ${message.messageId}');
}

class PushNotifications {
  static final _fs = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;
  static final _fcm = FirebaseMessaging.instance;

  static StreamSubscription<User?>? _authSub;

  /// App açılışında 1 kez çağır.
  static Future<void> init() async {
    await _initLocalPlugin();
    await _createAndroidChannel();

    // BG handler
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Android 13+ & iOS izinleri – güvenli şekilde iste
    await _askPermissionIfNeeded();

    // Token'ı kaydet (varsa)
    await _saveToken();

    // Auth değiştiğinde token yönet
    _authSub?.cancel();
    _authSub = _auth.authStateChanges().listen((user) async {
      if (user == null) return;
      await _saveToken(); // yeni kullanıcı için token ekle
    });

    // Token yenilendiğinde güncelle
    _fcm.onTokenRefresh.listen(
      (newToken) => _saveToken(tokenOverride: newToken),
    );

    // App açıkken gelen FCM
    FirebaseMessaging.onMessage.listen(_onMessage);

    // Bildirimden tıklayıp uygulamaya dönme
    FirebaseMessaging.onMessageOpenedApp.listen(_onMessageOpened);

    // Uygulama soğuk başlatıldıysa (bildirimden) ilk mesaj
    final initial = await _fcm.getInitialMessage();
    if (initial != null) _onMessageOpened(initial);
  }

  // -------------------- private helpers --------------------
  static Future<void> _initLocalPlugin() async {
    // Android'de ikonun projede: android/app/src/main/res/drawable/ic_stat_notif.png
    const android = AndroidInitializationSettings('@drawable/ic_stat_notif');
    const ios = DarwinInitializationSettings();
    const init = InitializationSettings(android: android, iOS: ios);

    await _fln.initialize(
      init,
      onDidReceiveNotificationResponse: (resp) {
        _handlePayload(resp.payload);
      },
    );
  }

  static Future<void> _createAndroidChannel() async {
    await _fln
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_defaultAndroidChannel);
  }

  static Future<void> _askPermissionIfNeeded() async {
    // Bu çağrı Android/iOS'ta güvenli; gerekliyse izin ekranını gösterir.
    await _fcm.requestPermission(alert: true, badge: true, sound: true);
  }

  /// FCM token'ını users/{uid} içinde `fcmTokens` (Array) olarak tut.
  static Future<void> _saveToken({String? tokenOverride}) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final token = tokenOverride ?? await _fcm.getToken();
    if (token == null) return;

    final ref = _fs.collection('users').doc(user.uid);

    // Token ekle
    await ref.set({
      'fcmTokens': FieldValue.arrayUnion([token]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Basit prune: uniq yap, en fazla 3 token kalsın
    final snap = await ref.get();
    final list = List<String>.from((snap.data()?['fcmTokens'] ?? []) as List);
    final uniq = list.toSet().toList();
    if (uniq.length > 3) {
      // Eski olanları baştan at (basit yaklaşım)
      uniq.removeRange(0, uniq.length - 3);
    }
    if (uniq.length != list.length) {
      await ref.update({'fcmTokens': uniq});
    }

    debugPrint('FCM token for ${user.uid}: $token');
  }

  /// App açıkken gelen push
  static Future<void> _onMessage(RemoteMessage message) async {
    final data = message.data;
    final type = data['type'] ?? '';

    // 💬 Sohbet mesajı: üstten kayan in-app banner göster
    if (type == 'message') {
      // Gönderen adına öncelik ver
      final senderName =
          message.notification?.title ??
          data['senderDisplayName'] ??
          'Yeni mesaj';
      final preview =
          data['textPreview'] ??
          message.notification?.body ??
          'Bir mesajın var';

      await _showInAppMessageBanner(
        title: senderName,
        body: preview,
        onTap: () => _goToChatFromData(Map<String, String>.from(data)),
      );
      // iOS’ta sistem banner’ı da gelsin istiyorsan main.dart’ta alert:true kalsın.
      return;
    }

    // Diğer tipler: Eğer sistem zaten notification gösterecekse, ikinci kez local göstermeyelim.
    if (message.notification != null) return;

    // like/comment gibi data-only push’larda local göster:
    final title =
        data['title'] ??
        (data['actorDisplayName'] != null
            ? data['actorDisplayName']
            : 'Tılsım');
    final body = data['body'] ?? 'Yeni bir bildirim';

    await _fln.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _defaultAndroidChannel.id,
          _defaultAndroidChannel.name,
          channelDescription: _defaultAndroidChannel.description,
          icon: '@drawable/ic_stat_notif',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: _extractPayload(message),
    );
  }

  static void _onMessageOpened(RemoteMessage message) {
    final data = message.data;
    if ((data['type'] ?? '') == 'message') {
      _goToChatFromData(Map<String, String>.from(data));
      return;
    }
    // fallback (diğer tipler)
    final payload = _extractPayload(message);
    _handlePayload(payload);
  }

  /// Functions tarafından gönderilen `data`'yı basit querystring olarak paketliyoruz.
  static String? _extractPayload(RemoteMessage m) {
    if (m.data.isEmpty) return null;
    return m.data.entries
        .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
        .join('&');
  }

  /// Payload'a göre yönlendirme (genel)
  static void _handlePayload(String? payload) {
    if (payload == null) return;

    final Map<String, String> map = {};
    for (final part in payload.split('&')) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      map[part.substring(0, idx)] = Uri.decodeComponent(
        part.substring(idx + 1),
      );
    }

    final nav = navigatorKey.currentState;
    if (nav == null) return;

    final type = map['type'];

    if (type == 'message') {
      _goToChatFromData(map);
      return;
    }

    // Diğer type'lar (follow/like/comment) burada ele alınabilir.
    nav.pushNamed('/notifications');
  }

  /// Data’dan sohbet bilgilerini okuyup ChatScreen’e yönlendirir.
  /// Functions data: { type, conversationId, senderUid }
  static void _goToChatFromData(Map<String, String> data) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;

    final cid = data['conversationId'] ?? '';
    final senderUid = data['senderUid'] ?? '';

    if (senderUid.isEmpty) {
      nav.pushNamed('/notifications');
      return;
    }

    // ChatScreen: otherUserId (zorunlu), chatId (opsiyonel)
    nav.pushNamed(
      '/chat',
      arguments: {'otherUserId': senderUid, 'conversationId': cid},
    );
  }

  /// Üstten kayan, dokunulabilir in-app banner (Instagram tarzı)
  static Future<void> _showInAppMessageBanner({
    required String title,
    required String body,
    required VoidCallback onTap,
    Duration duration = const Duration(seconds: 4),
  }) async {
    // Varsa mevcut banner’ı kapat
    _activeBanner?.remove();
    _activeBanner = null;

    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;

    final overlay = Overlay.of(ctx, rootOverlay: true);
    if (overlay == null) return;

    final entry = OverlayEntry(
      builder: (context) {
        final paddingTop = MediaQuery.of(context).padding.top;

        // kayarak girsin
        return TweenAnimationBuilder<Offset>(
          tween: Tween<Offset>(begin: const Offset(0, -1), end: Offset.zero),
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          builder: (context, offset, child) {
            return Stack(
              children: [
                // kapamak için arka planı tıklanabilir bırakıyoruz
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () {
                      _activeBanner?.remove();
                      _activeBanner = null;
                    },
                    child: Container(color: Colors.transparent),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  top: paddingTop + 8 + (offset.dy * 40), // yumuşak iniş
                  child: Material(
                    color: Colors.transparent,
                    child: GestureDetector(
                      onTap: () {
                        _activeBanner?.remove();
                        _activeBanner = null;
                        onTap();
                      },
                      child: Opacity(
                        opacity: 1 - (offset.dy.abs() * 0.5),
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF1F2633).withOpacity(0.98),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.25),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                            border: Border.all(
                              color: Colors.white.withOpacity(0.06),
                              width: 1,
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.message_rounded,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      body,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    overlay.insert(entry);
    _activeBanner = entry;

    // Süre bitince otomatik kapat
    await Future.delayed(duration);
    if (_activeBanner == entry) {
      _activeBanner?.remove();
      _activeBanner = null;
    }
  }
}
