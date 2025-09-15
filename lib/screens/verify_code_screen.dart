// lib/screens/verify_code_screen.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui'; // blur için
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'update_password_screen.dart';
import 'package:fisilti/i18n/i18n.dart';

class VerifyCodeScreen extends StatefulWidget {
  final String email;
  const VerifyCodeScreen({super.key, required this.email});

  @override
  State<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends State<VerifyCodeScreen>
    with SingleTickerProviderStateMixin {
  final codeController = TextEditingController();
  Timer? timer;
  int secondsRemaining = 120;
  int resendCooldown = 60;
  bool isLoading = false;
  bool isCodeExpired = false;

  late final AnimationController _headerC = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _startTimer();
    _startResendCooldownTimer();
  }

  @override
  void dispose() {
    codeController.dispose();
    timer?.cancel();
    _headerC.dispose();
    super.dispose();
  }

  // ================== Sayaçlar ==================
  void _startTimer() {
    timer?.cancel();
    secondsRemaining = 120;
    isCodeExpired = false;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        secondsRemaining--;
        if (secondsRemaining <= 0) {
          timer?.cancel();
          isCodeExpired = true;
        }
      });
    });
  }

  void _startResendCooldownTimer() {
    Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        if (resendCooldown > 0) {
          resendCooldown--;
        } else {
          t.cancel();
        }
      });
    });
  }

  // ================== İşlevler ==================
  String _generateCode() {
    final rand = Random();
    return List.generate(
      6,
      (_) => rand.nextInt(10).toString(),
    ).join(); // 6 hane
  }

  Future<void> _sendNewCode() async {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    setState(() {
      isLoading = true;
      resendCooldown = 60;
    });

    try {
      final code = _generateCode();

      await FirebaseFirestore.instance
          .collection('email_verifications')
          .doc(widget.email)
          .set({'code': code, 'createdAt': FieldValue.serverTimestamp()});

      final url = Uri.parse('https://fisilti-email-api.onrender.com/send-code');
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': widget.email, 'code': code}),
      );

      if (response.statusCode != 200) {
        debugPrint('Yanıt: ${response.statusCode} / ${response.body}');
        throw Exception('send-failed');
      }

      if (!mounted) return;
      _startTimer();
      _startResendCooldownTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('auth.verify.resent', 'Yeni doğrulama kodu gönderildi.'),
          ),
        ),
      );
    } catch (e) {
      debugPrint("Yeni kod gönderme hatası: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'auth.verify.resendError',
                'Yeni kod gönderilirken bir hata oluştu.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _verifyCode() async {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    if (isCodeExpired) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'auth.verify.expired',
              'Doğrulama kodu süresi doldu. Lütfen yeni bir kod isteyin.',
            ),
          ),
        ),
      );
      return;
    }

    final enteredCode = codeController.text.trim();
    if (enteredCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr('auth.verify.enterCode', 'Lütfen doğrulama kodunu girin.'),
          ),
        ),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final doc = await FirebaseFirestore.instance
          .collection('email_verifications')
          .doc(widget.email)
          .get();

      final correctCode = doc.data()?['code'] as String?;
      if (enteredCode == correctCode) {
        timer?.cancel();
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => UpdatePasswordScreen(email: widget.email),
          ),
        );
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('auth.verify.wrongCode', 'Hatalı doğrulama kodu.'),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint("Doğrulama hatası: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'auth.verify.genericError',
                'Bir hata oluştu, lütfen tekrar deneyin.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  // ================== UI ==================
  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    const bg = Color(0xFF0E1116);
    final codeExpired = isCodeExpired;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white70),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Başlık + ikon
              Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0x3327C3FF), Color(0x338DF0A9)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF27C3FF).withOpacity(.18),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.verified_user,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AnimatedBuilder(
                    animation: _headerC,
                    builder: (_, __) {
                      final tween = Tween(
                        begin: -0.3,
                        end: 1.3,
                      ).animate(_headerC).value;
                      return ShaderMask(
                        shaderCallback: (r) =>
                            const LinearGradient(
                              colors: [
                                Color(0xFF8DF0A9),
                                Color(0xFF27C3FF),
                                Color(0xFF8DF0A9),
                              ],
                              begin: Alignment(-1, 0),
                              end: Alignment(1, 0),
                            ).createShader(
                              Rect.fromLTWH(
                                r.left + r.width * tween,
                                r.top,
                                r.width,
                                r.height,
                              ),
                            ),
                        child: Text(
                          tr('auth.verify.title', 'Doğrulama Kodu'),
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .4,
                            color: Colors.white,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                      'auth.verify.subtitle',
                      'Şifreni sıfırlamak için\n{email} adresine gönderilen 6 haneli kodu gir.',
                    ).replaceAll('{email}', widget.email),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Kart
              _GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr('auth.verify.codeLabel', 'Doğrulama kodu'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // KOD GİRİŞİ
                    _CodeInput(
                      controller: codeController,
                      hint: tr('auth.verify.codePlaceholder', '______'),
                    ),

                    const SizedBox(height: 14),

                    // Sayaç / durum rozeti
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: codeExpired
                            ? const Color(0x33FF4D4D)
                            : const Color(0x1A27C3FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: codeExpired
                              ? const Color(0xFFFF6B6B)
                              : const Color(0x3327C3FF),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            codeExpired
                                ? Icons.error_outline
                                : Icons.timer_outlined,
                            size: 18,
                            color: codeExpired
                                ? const Color(0xFFFF6B6B)
                                : const Color(0xFF8DF0A9),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            codeExpired
                                ? tr(
                                    'auth.verify.countdownExpired',
                                    'Süre doldu.',
                                  )
                                : tr(
                                    'auth.verify.countdown',
                                    'Kalan süre: {n} sn',
                                  ).replaceAll('{n}', '$secondsRemaining'),
                            style: TextStyle(
                              color: codeExpired
                                  ? const Color(0xFFFF8A8A)
                                  : Colors.white70,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Doğrula butonu
                    _PrimaryButton(
                      text: tr('auth.verify.button', 'Kodu Doğrula'),
                      onPressed: (isLoading || codeExpired)
                          ? null
                          : _verifyCode,
                      loading: isLoading,
                    ),

                    const SizedBox(height: 8),

                    // Tekrar gönder
                    Center(
                      child: TextButton.icon(
                        onPressed: resendCooldown == 0 ? _sendNewCode : null,
                        icon: const Icon(
                          Icons.refresh,
                          color: Color(0xFF8DF0A9),
                        ),
                        label: Text(
                          resendCooldown > 0
                              ? tr(
                                  'auth.verify.resendIn',
                                  'Tekrar gönder ({n}sn)',
                                ).replaceAll('{n}', '$resendCooldown')
                              : tr('auth.verify.resend', 'Tekrar gönder'),
                          style: TextStyle(
                            color: resendCooldown > 0
                                ? Colors.white38
                                : const Color(0xFF8DF0A9),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              Text(
                tr(
                  'auth.verify.help',
                  'Kod gelmediyse spam / promosyon klasörünü kontrol et.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white38, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =================== UI Yardımcıları ===================

class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0x1AFFFFFF), Color(0x1027C3FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                width: 1,
                color: Colors.white.withOpacity(.10),
              ),
              color: const Color(0x221C2536),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(.35),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatefulWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool loading;
  const _PrimaryButton({
    required this.text,
    required this.onPressed,
    this.loading = false,
  });

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton> {
  double _scale = 1;
  void _down(_) => setState(() => _scale = .98);
  void _up(_) => setState(() => _scale = 1);

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF8DF0A9);
    const accentDark = Color(0xFF58D38A);

    return GestureDetector(
      onTapDown: _down,
      onTapCancel: () => _up(null),
      onTapUp: (d) => _up(d),
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 80),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [accent, accentDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: accent.withOpacity(.28),
                blurRadius: 20,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: widget.loading ? null : widget.onPressed,
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.white24,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: widget.loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.black87,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      widget.text,
                      style: const TextStyle(
                        color: Colors.black87,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: .2,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// Tek kutuda 6 haneli kod giriş alanı (focus glow + digit filtresi)
class _CodeInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  const _CodeInput({required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    return Focus(
      child: Builder(
        builder: (ctx) {
          final hasFocus = Focus.of(ctx).hasFocus;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: hasFocus
                  ? [
                      BoxShadow(
                        color: const Color(0xFF27C3FF).withOpacity(.25),
                        blurRadius: 18,
                        spreadRadius: 1,
                      ),
                    ]
                  : [],
            ),
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                letterSpacing: 4,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                counterText: "",
                hintText: hint,
                hintStyle: const TextStyle(
                  color: Colors.white24,
                  letterSpacing: 6,
                  fontSize: 22,
                ),
                filled: true,
                fillColor: const Color(0x331C2536),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Colors.white12),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                  borderSide: BorderSide(color: Color(0xFF27C3FF), width: 1.6),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
