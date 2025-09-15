// lib/main.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:fisilti/providers/theme_provider.dart';
import 'package:fisilti/providers/locale_provider.dart';

import 'package:fisilti/screens/SplashScreen.dart';
import 'package:fisilti/screens/notifications_screen.dart';
import 'package:fisilti/screens/story_detail_screen.dart';
import 'package:fisilti/screens/chat_screen.dart';

// 🔔 Push – hem sınıf hem de global navigatorKey’i içeri al
import 'package:fisilti/push_notifications.dart'
    show PushNotifications, navigatorKey;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔥 Firebase
  await Firebase.initializeApp();
  debugPrint("🔥 Firebase initialized");

  // (Opsiyonel) FCM auto-init
  await FirebaseMessaging.instance.setAutoInitEnabled(true);

  // iOS: app foreground iken sistem banner/badge/ses
  await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
    alert: true,
    badge: true,
    sound: true,
  );

  // Oturum tazele
  final u = FirebaseAuth.instance.currentUser;
  if (u != null) {
    try {
      await u.reload();
    } catch (_) {}
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signOut();
    }
  }

  // Yerelleştirme (tarih/saat formatları)
  await initializeDateFormatting('tr', null);

  // .env (varsa)
  await dotenv.load(fileName: ".env").catchError((_) {});

  // Remember me
  final prefs = await SharedPreferences.getInstance();
  final rememberMe = prefs.getBool('rememberMe') ?? false;
  final isLoggedIn = FirebaseAuth.instance.currentUser != null;

  // 🔤 Locale provider (kalıcı dil)
  final localeProvider = LocaleProvider();

  // 🧱 Uygulamayı ayağa kaldır
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => localeProvider),
      ],
      child: Consumer<LocaleProvider>(
        builder: (context, lp, _) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: "Tılsım",

            // 🔑 Bildirim tıklama navigasyonu
            navigatorKey:
                navigatorKey, // Push banner/redirect için overlay & nav
            // 🌍 Dil ayarları
            locale: lp.locale, // tr (varsayılan) veya en
            supportedLocales: const [Locale('tr'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            // Cihaz dili EN/TR ise ona uygun başlat; değilse TR’ye düş
            localeResolutionCallback: (deviceLocale, supported) {
              if (lp.locale.languageCode.isNotEmpty) {
                return lp.locale;
              }
              if (deviceLocale == null) return const Locale('tr');
              for (final l in supported) {
                if (l.languageCode == deviceLocale.languageCode) return l;
              }
              return const Locale('tr');
            },

            // Tema
            theme: ThemeData.dark().copyWith(
              scaffoldBackgroundColor: const Color(0xFF0E121A),
              colorScheme: const ColorScheme.dark(
                primary: Color(0xFF8DF0A9),
                secondary: Color(0xFF27C3FF),
              ),
            ),

            // Giriş akışı
            home: SplashScreen(startAtHome: rememberMe && isLoggedIn),

            // 🔀 Rotalar
            routes: {
              '/notifications': (_) => const NotificationsScreen(),
              '/story': (ctx) {
                final args =
                    ModalRoute.of(ctx)!.settings.arguments
                        as Map<String, dynamic>?;
                final storyId = (args?['storyId'] as String?) ?? '';
                return StoryDetailScreen(storyId: storyId);
              },

              // ✅ Push’tan gelen sohbet açılışı
              // args: { otherUserId: <uid?>, conversationId: <cid?> }
              '/chat': (ctx) {
                final args =
                    ModalRoute.of(ctx)!.settings.arguments
                        as Map<String, dynamic>?;
                final otherUserId = args?['otherUserId'] as String?;
                final conversationId = args?['conversationId'] as String?;
                return ChatScreen(
                  otherUserId: otherUserId ?? '',
                  chatId: (conversationId != null && conversationId.isNotEmpty)
                      ? conversationId
                      : null,
                );
              },
            },
          );
        },
      ),
    ),
  );

  // ✅ MaterialApp/Overlay oluştuktan SONRA push kurulumu
  //    Böylece foreground banner gösterirken Overlay kesin var.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    PushNotifications.init(); // bilerek await etmiyoruz
  });
}
