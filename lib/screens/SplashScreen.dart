import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fisilti/screens/home_screen.dart';
import 'package:fisilti/screens/login_screen.dart';
import 'package:fisilti/i18n/i18n.dart'; // ✅ i18n

class SplashScreen extends StatefulWidget {
  final bool startAtHome;
  const SplashScreen({super.key, required this.startAtHome});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    // 2 saniye bekletip yönlendirme
    Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      if (widget.startAtHome) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);

    const bgTop = Color(0xFF0E121A);
    const bgBottom = Color(0xFF111726);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [bgTop, bgBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // ✅ LOGO (assets/images/logo.png)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 25,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Image.asset(
                  "assets/images/logo.png", // logonu buraya koy
                  width: 120,
                  height: 120,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 24),

              // ✅ Uygulama adı (i18n)
              Text(
                i18n.t('home.title'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 12),

              // ✅ Slogan (i18n)
              Text(
                i18n.t('splash.tagline'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
