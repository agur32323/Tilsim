// lib/screens/update_password_screen.dart
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'login_screen.dart';
import 'package:fisilti/i18n/i18n.dart';

/// ---- Şifre gücü enum'u (Sınıf dışına alındı!) ----
enum StrengthLevel { weak, medium, strong }

class UpdatePasswordScreen extends StatefulWidget {
  final String email;
  const UpdatePasswordScreen({super.key, required this.email});

  @override
  State<UpdatePasswordScreen> createState() => _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends State<UpdatePasswordScreen>
    with SingleTickerProviderStateMixin {
  final newPasswordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  bool isLoading = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  late final AnimationController _headerC = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void dispose() {
    newPasswordController.dispose();
    confirmPasswordController.dispose();
    _headerC.dispose();
    super.dispose();
  }

  // ——— Şifre gücü hesaplama ———
  StrengthLevel _strength(String pass) {
    if (pass.length < 6) return StrengthLevel.weak;
    final hasNum = RegExp(r'\d').hasMatch(pass);
    final hasSym = RegExp(r'[!@#\$%^&*(),.?":{}|<>_\-]').hasMatch(pass);
    final hasUp = RegExp(r'[A-Z]').hasMatch(pass);
    final score = [hasNum, hasSym, hasUp].where((e) => e).length;
    return score <= 1 ? StrengthLevel.medium : StrengthLevel.strong;
  }

  Color _strengthColor(String pass) {
    final s = _strength(pass);
    switch (s) {
      case StrengthLevel.strong:
        return const Color(0xFF8DF0A9);
      case StrengthLevel.medium:
        return const Color(0xFFFFD166);
      case StrengthLevel.weak:
      default:
        return const Color(0xFFFF6B6B);
    }
  }

  double _strengthValue(String pass) {
    if (pass.isEmpty) return 0;
    if (pass.length < 6) return .33;
    final s = _strength(pass);
    return s == StrengthLevel.medium ? .66 : 1.0;
  }

  String _strengthText(BuildContext context, String pass) {
    final t = I18n.of(context).t;
    switch (_strength(pass)) {
      case StrengthLevel.weak:
        return t('auth.update.strength.weak');
      case StrengthLevel.medium:
        return t('auth.update.strength.medium');
      case StrengthLevel.strong:
        return t('auth.update.strength.strong');
    }
    // Güvenlik için (teorik olarak buraya düşmez)
    return t('auth.update.strength.weak');
  }

  // ——— Şifre güncelle ———
  Future<void> _updatePassword() async {
    final t = I18n.of(context).t;

    final newPassword = newPasswordController.text.trim();
    final confirmPassword = confirmPasswordController.text.trim();

    if (newPassword.isEmpty || confirmPassword.isEmpty) {
      _toast(t('auth.update.errors.empty'));
      return;
    }
    if (newPassword != confirmPassword) {
      _toast(t('auth.update.errors.mismatch'));
      return;
    }
    if (newPassword.length < 6) {
      _toast(t('auth.update.errors.minLength'));
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _toast(t('toast.noSession'));
      return;
    }

    setState(() => isLoading = true);
    try {
      // 1) Direkt güncelle
      await user.updatePassword(newPassword);
      await _showSuccessAndGoLogin();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        // 2) Reauth iste
        final currentPwd = await _askCurrentPassword();
        if (currentPwd == null) {
          _toast(t('common.cancel'));
        } else {
          try {
            final email = user.email ?? widget.email;
            final cred = EmailAuthProvider.credential(
              email: email,
              password: currentPwd,
            );
            await user.reauthenticateWithCredential(cred);
            await user.updatePassword(newPassword);
            await _showSuccessAndGoLogin();
          } on FirebaseAuthException catch (e2) {
            _toast(e2.message ?? t('auth.update.errors.generic'));
          }
        }
      } else {
        _toast(e.message ?? t('auth.update.errors.generic'));
      }
    } catch (_) {
      _toast(I18n.of(context).t('auth.update.errors.generic'));
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _showSuccessAndGoLogin() async {
    final t = I18n.of(context).t;
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1E2430),
        title: Text(
          t('auth.update.success.title'),
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          t('auth.update.success.content'),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.popUntil(context, (route) => route.isFirst);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
            child: Text(
              t('common.ok'),
              style: const TextStyle(color: Colors.green),
            ),
          ),
        ],
      ),
    );
  }

  /// Mevcut şifreyi isteyen küçük diyalog
  Future<String?> _askCurrentPassword() async {
    final t = I18n.of(context).t;
    final c = TextEditingController();
    return showDialog<String?>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1E2430),
        title: Text(
          t('auth.update.reauth.title'),
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(
            hintText: t('auth.update.reauth.placeholder'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: Text(t('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: Text(t('auth.update.reauth.confirm')),
          ),
        ],
      ),
    );
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ——— UI ———
  @override
  Widget build(BuildContext context) {
    final t = I18n.of(context).t;
    const bg = Color(0xFF0E1116);

    final pass = newPasswordController.text;
    final sColor = _strengthColor(pass);
    final sVal = _strengthValue(pass);
    final sText = _strengthText(context, pass);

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
            children: [
              // Başlık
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
                      Icons.lock_reset,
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
                          t('auth.update.title'),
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
                    t('auth.update.subtitle'),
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
                      t('auth.update.newPassword'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _TextField(
                      controller: newPasswordController,
                      hint: I18n.of(
                        context,
                      ).t('auth.placeholders.passwordDots'),
                      obscureText: _obscureNew,
                      onToggle: () =>
                          setState(() => _obscureNew = !_obscureNew),
                    ),
                    const SizedBox(height: 10),

                    // Güç göstergesi
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: sColor.withOpacity(.12),
                        border: Border.all(color: sColor.withOpacity(.5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LinearProgressIndicator(
                            minHeight: 7,
                            value: sVal,
                            color: sColor,
                            backgroundColor: Colors.white10,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.shield_outlined,
                                color: sColor,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${t('auth.update.strength')}: $sText',
                                style: TextStyle(color: sColor, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Text(
                      t('auth.update.newPasswordAgain'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _TextField(
                      controller: confirmPasswordController,
                      hint: I18n.of(
                        context,
                      ).t('auth.placeholders.passwordDots'),
                      obscureText: _obscureConfirm,
                      onToggle: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                    ),
                    const SizedBox(height: 18),

                    _PrimaryButton(
                      text: t('auth.update.button'),
                      loading: isLoading,
                      onPressed: isLoading ? null : _updatePassword,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                t('auth.update.tip'),
                style: const TextStyle(color: Colors.white38, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// —— Yardımcı UI Bileşenleri ——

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

class _TextField extends StatelessWidget {
  final TextEditingController controller;
  final bool obscureText;
  final VoidCallback onToggle;
  final String hint;

  const _TextField({
    required this.controller,
    required this.obscureText,
    required this.onToggle,
    required this.hint,
  });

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
              obscureText: obscureText,
              cursorColor: Colors.white,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Colors.white24),
                filled: true,
                fillColor: const Color(0x331C2536),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                  borderSide: BorderSide(color: Colors.white12),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                  borderSide: BorderSide(color: Color(0xFF27C3FF), width: 1.6),
                ),
                suffixIcon: IconButton(
                  onPressed: onToggle,
                  icon: Icon(
                    obscureText ? Icons.visibility_off : Icons.visibility,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
          );
        },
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
