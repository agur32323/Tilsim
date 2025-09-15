// lib/screens/register_screen.dart
// NOT: EmailJS Flutter'da doğrudan kullanılamaz; bu ekran, kod gönderimini
// sizin Render/Functions endpoint’inize POST ederek yapar.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'login_screen.dart';
import 'package:fisilti/i18n/i18n.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final displayNameController = TextEditingController();
  final firstNameController = TextEditingController();
  final lastNameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool isAnonymous = false;
  bool isLoading = false;
  bool _obscurePassword = true;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _ensureSignedInAnonymously(); // ekran açılır açılmaz auth olsun
  }

  Future<void> _ensureSignedInAnonymously() async {
    try {
      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) {
        await auth.signInAnonymously();
      }
    } catch (e) {
      debugPrint('Anonim oturum açılamadı: $e');
    }
  }

  // --- BENZERSİZLİK KONTROLLERİ ---

  // 1) E-posta kontrolü: Auth üzerinden (Firestore'a dokunmaz)
  Future<bool> isEmailTaken(String email) async {
    try {
      final methods = await FirebaseAuth.instance.fetchSignInMethodsForEmail(
        email.trim(),
      );
      return methods.isNotEmpty;
    } on FirebaseAuthException catch (e) {
      debugPrint('isEmailTaken (auth) hata: ${e.code}');
      _toast(
        I18n.read(
          context,
        ).t('auth.register.errors.unknown', vars: {'err': e.message ?? e.code}),
      ); // fallback i18n
      return false;
    } catch (e) {
      debugPrint('isEmailTaken (auth) beklenmeyen hata: $e');
      return false;
    }
  }

  // 2) Takma isim kontrolü: usernames/{displayName} (doc id = ad)
  Future<bool> isDisplayNameTaken(String displayName) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('usernames')
          .doc(displayName.trim())
          .get();
      return doc.exists;
    } on FirebaseException catch (e) {
      debugPrint('isDisplayNameTaken hata: ${e.code}');
      _toast(
        I18n.read(
          context,
        ).t('auth.register.errors.unknown', vars: {'err': e.message ?? e.code}),
      );
      return false;
    } catch (e) {
      debugPrint('isDisplayNameTaken beklenmeyen hata: $e');
      return false;
    }
  }

  String generateCode() {
    final rand = Random();
    return List.generate(6, (_) => rand.nextInt(10).toString()).join();
  }

  Future<void> sendVerificationCode(String email) async {
    final code = generateCode();

    await FirebaseFirestore.instance
        .collection('email_verifications')
        .doc(email)
        .set({'code': code, 'createdAt': FieldValue.serverTimestamp()});

    final url = Uri.parse('https://fisilti-email-api.onrender.com/send-code');
    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'email': email, 'code': code}),
    );

    if (response.statusCode != 200) {
      debugPrint('Yanıt: ${response.statusCode} / ${response.body}');
      throw Exception('Kod e-posta ile gönderilemedi.');
    }
  }

  void _showVerificationDialog(
    String email,
    String displayName,
    String firstName,
    String lastName,
    String password,
  ) {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    final codeController = TextEditingController();
    int secondsRemaining = 120;

    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => secondsRemaining--);
      if (secondsRemaining <= 0) t.cancel();
    });

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(
        builder: (context, setStateSB) => AlertDialog(
          backgroundColor: const Color(0xFF22262B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            tr('auth.register.verify.title', 'E-posta Doğrulama'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  'auth.register.verify.subtitle',
                  'E-posta adresinize gönderilen 6 haneli kodu girin.',
                ),
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 18),
                decoration: InputDecoration(
                  hintText: tr('auth.register.verify.placeholder', '••••••'),
                  hintStyle: const TextStyle(color: Colors.white30),
                  filled: true,
                  fillColor: const Color(0xFF181B1F),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white24),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white24),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: Color(0xFF46E38A),
                      width: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr(
                  'auth.register.verify.countdown',
                  'Süre: {n} sn',
                ).replaceAll('{n}', '$secondsRemaining'),
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                timer?.cancel();
                Navigator.pop(context);
              },
              child: Text(
                tr('common.cancel', 'İptal'),
                style: const TextStyle(color: Colors.white70),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF46E38A),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () async {
                try {
                  final doc = await FirebaseFirestore.instance
                      .collection('email_verifications')
                      .doc(email)
                      .get();
                  final correctCode = doc.data()?['code']?.toString();

                  if (codeController.text.trim() != correctCode) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr('auth.register.verify.wrongCode', 'Kod hatalı.'),
                          ),
                        ),
                      );
                    }
                    return;
                  }

                  // 1) Anonim hesabı email/şifre ile linkle (veya yoksa oluştur)
                  final auth = FirebaseAuth.instance;
                  final current = auth.currentUser;
                  final credential = EmailAuthProvider.credential(
                    email: email,
                    password: password,
                  );

                  UserCredential userCred;
                  if (current != null && current.isAnonymous) {
                    userCred = await current.linkWithCredential(credential);
                  } else {
                    userCred = await auth.createUserWithEmailAndPassword(
                      email: email,
                      password: password,
                    );
                  }

                  // 2) displayName'i atomik olarak rezerve et
                  final unameRef = FirebaseFirestore.instance
                      .collection('usernames')
                      .doc(displayName);
                  await unameRef.set({'uid': userCred.user!.uid});

                  // 3) users/{uid} profili
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(userCred.user!.uid)
                      .set({
                        'uid': userCred.user!.uid,
                        'displayName': displayName,
                        'firstName': firstName,
                        'lastName': lastName,
                        'email': email,
                        'createdAt': FieldValue.serverTimestamp(),
                        'isAnonymousUser': isAnonymous,
                      }, SetOptions(merge: true));

                  // 4) doğrulama kaydını sil
                  await FirebaseFirestore.instance
                      .collection('email_verifications')
                      .doc(email)
                      .delete();

                  timer?.cancel();
                  if (context.mounted) {
                    Navigator.pop(context); // dialog
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  }
                } on FirebaseException catch (e) {
                  String msg = e.message ?? e.code;
                  if (e.code == 'already-exists' ||
                      e.code == 'permission-denied') {
                    msg = tr(
                      'auth.register.errors.displayNameRaced',
                      'Bu takma isim az önce başkası tarafından alındı. Lütfen farklı bir isim deneyin.',
                    );
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(msg)));
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          tr(
                            'auth.register.errors.unknown',
                            'Hata: {err}',
                          ).replaceAll('{err}', e.toString()),
                        ),
                      ),
                    );
                  }
                }
              },
              child: Text(
                tr('auth.register.verify.button', 'Doğrula'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> register() async {
    final i18n = I18n.read(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    setState(() => isLoading = true);

    final displayName = displayNameController.text.trim();
    final firstName = firstNameController.text.trim();
    final lastName = lastNameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text.trim();

    if (displayName.isEmpty ||
        firstName.isEmpty ||
        lastName.isEmpty ||
        email.isEmpty ||
        password.isEmpty) {
      _toast(tr('auth.register.errors.empty', 'Lütfen tüm alanları doldurun.'));
      setState(() => isLoading = false);
      return;
    }

    if (!email.contains('@') || password.length < 6) {
      _toast(
        tr(
          'auth.register.errors.generic',
          'E-posta/şifre formatını kontrol edin. (Şifre ≥ 6 karakter)',
        ),
      );
      setState(() => isLoading = false);
      return;
    }

    try {
      await _ensureSignedInAnonymously(); // garanti altına al

      final emailUsed = await isEmailTaken(email); // Auth tabanlı
      if (emailUsed) {
        _dialog(
          tr('auth.register.errors.emailInUse.title', 'E-posta Kullanılıyor'),
          tr(
            'auth.register.errors.emailInUse',
            'Bu e-posta adresiyle zaten kayıt olunmuş.',
          ),
        );
        return;
      }

      final nameTaken = await isDisplayNameTaken(displayName); // usernames
      if (nameTaken) {
        _dialog(
          tr(
            'auth.register.errors.displayNameInUse.title',
            'Takma İsim Kullanılıyor',
          ),
          tr(
            'auth.register.errors.displayNameInUse',
            'Bu takma isim zaten alınmış. Lütfen farklı bir tane girin.',
          ),
        );
        return;
      }

      await sendVerificationCode(email);
      _showVerificationDialog(
        email,
        displayName,
        firstName,
        lastName,
        password,
      );
    } catch (e) {
      _toast(
        tr(
          'auth.register.errors.generic',
          'Kod gönderilemedi. Lütfen tekrar deneyin.',
        ),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _dialog(String title, String msg) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF22262B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: Text(msg, style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              I18n.read(context).t('common.ok') == 'common.ok'
                  ? 'Tamam'
                  : I18n.read(context).t('common.ok'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    displayNameController.dispose();
    firstNameController.dispose();
    lastNameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);
    String tr(String k, String fb) {
      final s = i18n.t(k);
      return s == k ? fb : s;
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0E1B25), Color(0xFF0B1220)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.35),
                          blurRadius: 18,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.forum_rounded,
                      size: 42,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 18),
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [Color(0xFF7CFFA5), Color(0xFF46E38A)],
                    ).createShader(bounds),
                    child: Text(
                      tr('home.title', 'Tılsım'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('auth.register.title', 'Hesabını oluştur'),
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF11161D).withOpacity(0.78),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.4),
                          blurRadius: 20,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('auth.register.welcome', 'Hoş geldin 👋'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr(
                            'auth.register.subtitle',
                            'Kısa bir form ile hemen aramıza katıl.',
                          ),
                          style: const TextStyle(color: Colors.white60),
                        ),
                        const SizedBox(height: 16),
                        _input(
                          label: tr('auth.register.nickname', 'Takma İsim'),
                          controller: displayNameController,
                          icon: Icons.badge_outlined,
                        ),
                        const SizedBox(height: 12),
                        _input(
                          label: tr('auth.register.firstName', 'Ad'),
                          controller: firstNameController,
                          icon: Icons.person_outline,
                        ),
                        const SizedBox(height: 12),
                        _input(
                          label: tr('auth.register.lastName', 'Soyad'),
                          controller: lastNameController,
                          icon: Icons.person_2_outlined,
                        ),
                        const SizedBox(height: 12),
                        _input(
                          label: tr('auth.register.email', 'E-posta'),
                          controller: emailController,
                          icon: Icons.alternate_email,
                          keyboardType: TextInputType.emailAddress,
                          hint: tr(
                            'auth.register.placeholder.email',
                            'ornek@mail.com',
                          ),
                        ),
                        const SizedBox(height: 12),
                        _input(
                          label: tr('auth.register.password', 'Şifre'),
                          controller: passwordController,
                          icon: Icons.lock_outline_rounded,
                          obscure: _obscurePassword,
                          onToggleObscure: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          hint: tr(
                            'auth.register.placeholder.password',
                            '••••••••',
                          ),
                        ),
                        const SizedBox(height: 6),
                        CheckboxListTile(
                          value: isAnonymous,
                          onChanged: (v) =>
                              setState(() => isAnonymous = v ?? false),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          activeColor: const Color(0xFF46E38A),
                          checkColor: Colors.black,
                          title: Text(
                            tr(
                              'auth.register.anonymous',
                              'Anonim olarak kaydolmak istiyorum',
                            ),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : register,
                            style:
                                ElevatedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  backgroundColor: Colors.transparent,
                                  foregroundColor: Colors.black,
                                  elevation: 0,
                                ).merge(
                                  ButtonStyle(
                                    backgroundColor:
                                        WidgetStateProperty.resolveWith(
                                          (_) => Colors.transparent,
                                        ),
                                  ),
                                ),
                            child: Ink(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF7CFFA5),
                                    Color(0xFF46E38A),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Center(
                                child: isLoading
                                    ? const SizedBox(
                                        height: 22,
                                        width: 22,
                                        child: CircularProgressIndicator(
                                          color: Colors.black,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        tr('auth.register.button', 'Kayıt Ol'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        tr(
                          'auth.login.noAccount',
                          'Zaten hesabın var mı? ',
                        ).replaceAll(
                          "Don't have an account? ",
                          "Zaten hesabın var mı? ",
                        ),
                        style: const TextStyle(color: Colors.white60),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const LoginScreen(),
                            ),
                          );
                        },
                        child: Text(
                          tr('auth.login.button', 'Giriş Yap') == 'Sign In'
                              ? tr(
                                  'auth.login.register',
                                  'Giriş Yap',
                                ) // İngilizcede "Sign Up" var; biz burada "Giriş Yap" istiyoruz
                              : tr('auth.login.register', 'Giriş Yap'),
                          style: const TextStyle(
                            color: Color(0xFF46E38A),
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
      ),
    );
  }

  // Ortak input builder
  Widget _input({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
    bool obscure = false,
    VoidCallback? onToggleObscure,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscure,
          style: const TextStyle(color: Colors.white),
          cursorColor: Colors.white,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white30),
            prefixIcon: Icon(icon, color: Colors.white54),
            suffixIcon: onToggleObscure == null
                ? null
                : IconButton(
                    onPressed: onToggleObscure,
                    icon: Icon(
                      obscure ? Icons.visibility_off : Icons.visibility,
                      color: Colors.white54,
                    ),
                  ),
            filled: true,
            fillColor: const Color(0xFF0F141B),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.white24),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.white24),
            ),
            focusedBorder: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(14)),
              borderSide: BorderSide(color: Color(0xFF46E38A), width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
