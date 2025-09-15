// lib/screens/settings_screen.dart
import 'package:fisilti/screens/privacy_policy_screen.dart';
import 'package:fisilti/screens/terms_screen.dart';
import 'package:fisilti/screens/update_password_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';

import 'package:fisilti/providers/locale_provider.dart';
import 'package:fisilti/i18n/i18n.dart';

import 'login_screen.dart';
import 'edit_profile_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _assistantEnabled = true;
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadPrefs();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = '${info.version}+${info.buildNumber}');
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _assistantEnabled = prefs.getBool('assistantEnabled') ?? true;
    });
  }

  Future<void> _savePref(String key, dynamic value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is bool) await prefs.setBool(key, value);
    if (value is String) await prefs.setString(key, value);
  }

  Future<void> _persistLocale(String languageCode) async {
    await _savePref('app_locale', languageCode);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'locale': languageCode,
      }, SetOptions(merge: true));
    }
  }

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _deleteAccountFlow() async {
    final i18n = I18n.read(context); // 🔐 read: event/metot içinde
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return _toast(i18n.t('toast.noSession'));

    await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
      'isDeleted': true,
      'deletedAt': FieldValue.serverTimestamp(),
    });

    try {
      await user.delete();
    } catch (_) {
      await FirebaseAuth.instance.signOut();
    }

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
    _toast(i18n.t('toast.deleted'));
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openUrl(String url) async {
    final i18n = I18n.read(context); // 🔐 read
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _toast(i18n.t('toast.linkOpenFail'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context); // build içinde of() güvenli
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).colorScheme.background;
    final cardBg = isDark
        ? const Color(0xFF11161D).withOpacity(.78)
        : Colors.white;
    final cardBorder = isDark ? Colors.white12 : Colors.black12;
    final sectionTx = isDark ? Colors.white70 : Colors.black54;
    final user = FirebaseAuth.instance.currentUser;

    final localeProvider = context.watch<LocaleProvider>();
    final currentLang = localeProvider.locale.languageCode; // 'tr' | 'en'

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(i18n.t('settings.title')),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle(i18n.t('settings.section.account'), sectionTx),
          _card(cardBg, cardBorder, isDark, [
            if (user != null)
              FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .get(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(i18n.t('settings.profile.loading')),
                    );
                  }
                  String? displayName;
                  String? email = user.email;
                  String? photoUrl;
                  if (snap.hasData && snap.data!.exists) {
                    final data =
                        snap.data!.data() as Map<String, dynamic>? ?? {};
                    displayName =
                        data['displayName'] ??
                        data['username'] ??
                        user.displayName ??
                        'User';
                    photoUrl = data['photoUrl'] as String?;
                  } else {
                    displayName = user.displayName ?? 'User';
                  }

                  return ListTile(
                    leading: CircleAvatar(
                      radius: 24,
                      backgroundImage: photoUrl != null
                          ? NetworkImage(photoUrl)
                          : null,
                      child: photoUrl == null
                          ? const Icon(Icons.person_outline)
                          : null,
                    ),
                    title: Text(displayName ?? 'User'),
                    subtitle: Text(email ?? ''),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => EditProfileScreen(userId: user.uid),
                        ),
                      );
                    },
                  );
                },
              )
            else
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(i18n.t('settings.profile.title')),
                subtitle: Text(i18n.t('settings.profile.subtitle')),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  );
                },
              ),
            ListTile(
              leading: const Icon(Icons.lock_reset),
              title: Text(i18n.t('settings.reset.title')),
              subtitle: Text(i18n.t('settings.reset.subtitle')),
              onTap: () async {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const UpdatePasswordScreen(email: ''),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(i18n.t('settings.logout')),
              onTap: _signOut,
            ),
          ]),

          const SizedBox(height: 16),
          _sectionTitle(i18n.t('settings.section.prefs'), sectionTx),
          _card(cardBg, cardBorder, isDark, [
            SwitchListTile(
              secondary: const Icon(Icons.smart_toy_outlined),
              title: Text(i18n.t('settings.assistant')),
              value: _assistantEnabled,
              onChanged: (v) {
                setState(() => _assistantEnabled = v);
                _savePref('assistantEnabled', v);
              },
            ),

            // Dil seçimi
            ListTile(
              leading: const Icon(Icons.language_outlined),
              title: Text(i18n.t('settings.lang.title')),
              subtitle: Text(
                currentLang == 'en'
                    ? i18n.t('settings.lang.en')
                    : i18n.t('settings.lang.tr'),
              ),
              trailing: DropdownButton<String>(
                value: currentLang == 'en' ? 'en' : 'tr',
                underline: const SizedBox.shrink(),
                onChanged: (val) async {
                  if (val == null) return;
                  // 1) UI dilini anında değiştir
                  localeProvider.setLocale(Locale(val));
                  // 2) Local + Firestore kalıcılaştır
                  await _persistLocale(val);
                },
                items: [
                  DropdownMenuItem(
                    value: 'tr',
                    child: Text(i18n.t('settings.lang.tr')),
                  ),
                  DropdownMenuItem(
                    value: 'en',
                    child: Text(i18n.t('settings.lang.en')),
                  ),
                ],
              ),
            ),
          ]),

          const SizedBox(height: 16),
          _sectionTitle(i18n.t('settings.section.legal'), sectionTx),
          _card(cardBg, cardBorder, isDark, [
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(i18n.t('settings.version')),
              subtitle: Text(_version.isEmpty ? '—' : _version),
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: Text(i18n.t('settings.privacy')),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PrivacyPolicyScreen(),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(i18n.t('settings.terms')),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TermsScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.contact_support_outlined),
              title: Text(i18n.t('settings.support')),
              subtitle: const Text('yuceergroup@gmail.com'),
              onTap: () async {
                final i18nR = I18n.read(context); // 🔐 read
                final uri = Uri(
                  scheme: 'mailto',
                  path: 'yuceergroup@gmail.com',
                  queryParameters: {
                    'subject': 'Tılsım Destek',
                    'body': 'Cihaz: iOS/Android\nUygulama: Tılsım\nAçıklama:\n',
                  },
                );
                if (!await launchUrl(uri)) {
                  Clipboard.setData(
                    const ClipboardData(text: 'agur32322@gmail.com'),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(i18nR.t('toast.linkOpenFail'))),
                    );
                  }
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.article_outlined),
              title: Text(i18n.t('settings.oss')),
              onTap: () =>
                  showLicensePage(context: context, applicationName: 'Tılsım'),
            ),
          ]),

          const SizedBox(height: 16),
          _sectionTitle(i18n.t('settings.section.danger'), sectionTx),
          _card(cardBg, cardBorder, isDark, [
            ListTile(
              leading: const Icon(
                Icons.delete_forever,
                color: Color(0xFFEB5757),
              ),
              title: Text(
                i18n.t('settings.delete.title'),
                style: const TextStyle(color: Color(0xFFEB5757)),
              ),
              subtitle: Text(i18n.t('settings.delete.subtitle')),
              onTap: _deleteAccountFlow,
            ),
          ]),
        ],
      ),
    );
  }

  // ---- UI helpers ----
  Widget _sectionTitle(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _card(
    Color bgColor,
    Color borderColor,
    bool isDark,
    List<Widget> children,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          if (isDark)
            BoxShadow(
              color: Colors.black.withOpacity(.35),
              blurRadius: 18,
              offset: const Offset(0, 12),
            )
          else
            BoxShadow(
              color: Colors.black.withOpacity(.06),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      child: Column(children: children),
    );
  }
}
