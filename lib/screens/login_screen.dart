import 'dart:ui';
import 'package:fisilti/screens/forgetPassword_screen.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen.dart';
import 'adminuserlistscreen.dart';
import 'register_screen.dart';

// ⬇️ i18n
import 'package:fisilti/i18n/i18n.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool isLoading = false;
  bool rememberMe = false;
  bool _obscurePassword = true;

  // -- Yardımcı: doc id için normalize email --
  String _emailId(String email) => email.trim().toLowerCase();

  // ✅ Ön kontrol: girişten ÖNCE e-posta yasaklı mı?
  Future<bool> _isBannedByEmailPreLogin(String email) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('banned_users')
          .doc(_emailId(email))
          .get();
      return doc.exists;
    } on FirebaseException catch (e) {
      debugPrint('banned_users email check error: ${e.code}');
      return false;
    } catch (_) {
      return false;
    }
  }

  // ✅ Sonra kontrol: girişten SONRA UID yasaklı mı?
  Future<bool> _isBannedByUidPostLogin(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('banned_users')
          .doc(uid)
          .get();
      return doc.exists;
    } on FirebaseException catch (e) {
      debugPrint('banned_users uid check error: ${e.code}');
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> login() async {
    final i18n = I18n.read(context); // listen: false
    if (isLoading) return;
    setState(() => isLoading = true);

    final email = emailController.text.trim();
    final password = passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _toast(i18n.t('auth.login.errors.emptyFields'));
      setState(() => isLoading = false);
      return;
    }

    // 1) Girişten önce e-posta ban kontrolü
    final bannedBefore = await _isBannedByEmailPreLogin(email);
    if (bannedBefore) {
      setState(() => isLoading = false);
      _showBannedDialog();
      return;
    }

    try {
      // 2) Auth
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final uid = cred.user!.uid;

      // 3) Girişten sonra UID ban kontrolü
      final bannedAfter = await _isBannedByUidPostLogin(uid);
      if (bannedAfter) {
        await FirebaseAuth.instance.signOut();
        setState(() => isLoading = false);
        _showBannedDialog();
        return;
      }

      // 4) Firestore’da users/{uid} var mı? (silinmiş hesap koruması)
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      if (!userDoc.exists) {
        await FirebaseAuth.instance.signOut();
        setState(() => isLoading = false);
        _showDeletedUserDialog();
        return;
      }

      // 5) Remember me
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('rememberMe', rememberMe);

      // 6) Role yönlendirme
      final data = userDoc.data();
      if (data != null && data['role'] == 'admin') {
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const AdminUserListScreen()),
        );
      } else {
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() => isLoading = false);
      String msg = e.message ?? e.code;
      if (e.code == 'user-not-found' || e.code == 'invalid-credential') {
        msg = i18n.t('auth.login.errors.invalidCredential');
      } else if (e.code == 'wrong-password') {
        msg = i18n.t('auth.login.errors.wrongPassword');
      } else {
        // generic fallback
        msg = i18n.t('auth.login.errors.generic');
      }
      _toast(msg);
    } catch (e) {
      setState(() => isLoading = false);
      _toast(i18n.t('auth.login.errors.unknown', vars: {'err': '$e'}));
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showBannedDialog() {
    final i18n = I18n.read(context);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF262833),
        title: Text(
          i18n.t('auth.login.banned.title'),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          i18n.t('auth.login.banned.content'),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              i18n.t('common.ok'),
              style: const TextStyle(color: Color(0xFF8DF0A9)),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeletedUserDialog() {
    final i18n = I18n.read(context);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF262833),
        title: Text(
          i18n.t('auth.login.deleted.title'),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          i18n.t('auth.login.deleted.content'),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              i18n.t('common.ok'),
              style: const TextStyle(color: Color(0xFF8DF0A9)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // i18n dinleyici — UI anında güncellenir
    final i18n = I18n.of(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    // Renkler / tasarım token’ları
    const bgTop = Color(0xFF0E121A);
    const bgBottom = Color(0xFF111726);
    const textMain = Colors.white;
    const textSub = Colors.white70;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [bgTop, bgBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: -80,
              top: -60,
              child: _Glow(color: const Color(0x4427C3FF), size: 220),
            ),
            Positioned(
              right: -50,
              bottom: -40,
              child: _Glow(color: const Color(0x338DF0A9), size: 180),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 24,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _AppHeader(
                        title: tr('home.title', 'Tılsım'),
                        subtitle: tr(
                          'auth.login.headerSubtitle',
                          'Hesabına giriş yap',
                        ),
                      ),
                      const SizedBox(height: 28),
                      _GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(
                                'auth.login.welcomeBack',
                                'Tekrar hoş geldin 👋',
                              ),
                              style: const TextStyle(
                                color: textMain,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr(
                                'auth.login.subtitle',
                                'Hesabına giriş yap ve fısıltılara karış.',
                              ),
                              style: const TextStyle(
                                color: textSub,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 18),
                            _LabeledField(
                              label: tr('auth.fields.email', 'E-posta'),
                              child: _Input(
                                controller: emailController,
                                hint: tr(
                                  'auth.placeholders.email',
                                  'ornek@mail.com',
                                ),
                                keyboardType: TextInputType.emailAddress,
                                prefixIcon: Icons.alternate_email_rounded,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _LabeledField(
                              label: tr('auth.fields.password', 'Şifre'),
                              child: _Input(
                                controller: passwordController,
                                hint: tr(
                                  'auth.placeholders.passwordDots',
                                  '••••••••',
                                ),
                                obscure: _obscurePassword,
                                prefixIcon: Icons.lock_rounded,
                                suffix: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off_rounded
                                        : Icons.visibility_rounded,
                                    color: Colors.white60,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: Checkbox(
                                    value: rememberMe,
                                    onChanged: (v) =>
                                        setState(() => rememberMe = v ?? false),
                                    side: const BorderSide(
                                      color: Colors.white30,
                                    ),
                                    activeColor: const Color(0xFF8DF0A9),
                                    checkColor: Colors.black,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  tr('auth.login.rememberMe', 'Beni hatırla'),
                                  style: const TextStyle(color: textSub),
                                ),
                                const Spacer(),
                                TextButton(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const ForgotPasswordScreen(),
                                      ),
                                    );
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        tr(
                                          'auth.login.forgotPassword',
                                          'Şifremi unuttum',
                                        ),
                                        style: const TextStyle(
                                          color: Color(0xFF8DF0A9),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        color: Color(0xFF8DF0A9),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _PrimaryButton(
                              text: isLoading
                                  ? tr(
                                      'auth.login.loading',
                                      'Giriş yapılıyor...',
                                    )
                                  : tr('auth.login.button', 'Giriş Yap'),
                              onPressed: isLoading ? null : login,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            tr('auth.login.noAccount', 'Hesabın yok mu? '),
                            style: const TextStyle(color: textSub),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const RegisterScreen(),
                                ),
                              );
                            },
                            child: Text(
                              tr('auth.login.register', 'Kayıt Ol'),
                              style: const TextStyle(
                                color: Color(0xFF8DF0A9),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ------- UI yardımcıları -------

class _Glow extends StatelessWidget {
  final Color color;
  final double size;
  const _Glow({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color,
            blurRadius: size * 0.7,
            spreadRadius: size * 0.3,
          ),
        ],
      ),
    );
  }
}

class _AppHeader extends StatefulWidget {
  final String title;
  final String subtitle;
  const _AppHeader({required this.title, required this.subtitle});

  @override
  State<_AppHeader> createState() => _AppHeaderState();
}

class _AppHeaderState extends State<_AppHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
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
                color: const Color(0xFF27C3FF).withOpacity(.15),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const Icon(Icons.forum_rounded, color: Colors.white, size: 38),
        ),
        const SizedBox(height: 12),
        AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final tween = Tween(begin: -0.3, end: 1.3).animate(_c).value;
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
                widget.title, // i18n
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 34,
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
          widget.subtitle, // i18n
          style: const TextStyle(color: Colors.white60, fontSize: 14.5),
        ),
      ],
    );
  }
}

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

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;
  const _LabeledField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontWeight: FontWeight.w600,
            letterSpacing: .2,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _Input extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final IconData? prefixIcon;
  final Widget? suffix;
  final TextInputType? keyboardType;

  const _Input({
    required this.controller,
    required this.hint,
    this.obscure = false,
    this.prefixIcon,
    this.suffix,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return Focus(
      child: Builder(
        builder: (ctx) {
          final hasFocus = Focus.of(ctx).hasFocus;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: hasFocus
                  ? [
                      BoxShadow(
                        color: const Color(0xFF8DF0A9).withOpacity(.25),
                        blurRadius: 18,
                        spreadRadius: 1,
                      ),
                    ]
                  : [],
            ),
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              obscureText: obscure,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: prefixIcon != null
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8, right: 4),
                        child: Icon(prefixIcon, color: Colors.white60),
                      )
                    : null,
                prefixIconConstraints: const BoxConstraints(
                  minHeight: 0,
                  minWidth: 0,
                ),
                suffixIcon: suffix,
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
                  borderSide: BorderSide(color: Color(0xFF8DF0A9), width: 1.6),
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
  const _PrimaryButton({required this.text, required this.onPressed});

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
              onPressed: widget.onPressed == null
                  ? null
                  : () => widget.onPressed!(),
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.white24,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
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
