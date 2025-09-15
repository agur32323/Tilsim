import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:fisilti/i18n/i18n.dart'; // ✅ i18n

class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  String _text = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final i18n = I18n.read(context);
      final lang = i18n.lang; // 'tr' | 'en' (başka ise tr'ye düşer)
      final code = (lang == 'en') ? 'en' : 'tr';
      final path = 'assets/legal/privacy_$code.md';
      String t;
      try {
        t = await rootBundle.loadString(path);
      } catch (_) {
        // fallback TR
        t = await rootBundle.loadString('assets/legal/privacy_tr.md');
      }
      if (mounted) setState(() => _text = t);
    } catch (_) {
      // Sessizce TR'ye düş
      try {
        final t = await rootBundle.loadString('assets/legal/privacy_tr.md');
        if (mounted) setState(() => _text = t);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(i18n.t('settings.privacy')), // ✅ başlık i18n
      ),
      body: _text.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: SingleChildScrollView(
                child: SelectableText(
                  _text,
                  style: const TextStyle(height: 1.4),
                ),
              ),
            ),
    );
  }
}
