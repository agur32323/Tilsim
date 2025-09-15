// lib/screens/terms_screen.dart
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:fisilti/i18n/i18n.dart';

class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key});

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen>
    with SingleTickerProviderStateMixin {
  String _text = '';
  bool _isLoading = true;
  String? _error;

  late final AnimationController _headerC = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _headerC.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final lang = I18n.read(context).lang; // 'tr' | 'en'
    final String primary = 'assets/legal/terms_${lang}.md';
    const String fallback = 'assets/legal/terms_tr.md';

    Future<String> tryLoad(String path) => rootBundle.loadString(path);

    try {
      String t;
      try {
        t = await tryLoad(primary);
      } catch (_) {
        t = await tryLoad(fallback);
      }
      if (!mounted) return;
      setState(() {
        _text = t;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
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
        child: SafeArea(
          child: Column(
            children: [
              // AppBar benzeri başlık
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.chevron_left_rounded,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: AnimatedBuilder(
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
                              i18n.t('legal.terms.title'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                letterSpacing: .3,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.gavel_rounded,
                      color: Colors.white70,
                      size: 22,
                    ),
                  ],
                ),
              ),

              // İçerik
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _GlassCard(
                    child: _isLoading
                        ? const Center(
                            child: SizedBox(
                              height: 28,
                              width: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : _error != null
                        ? _ErrorBox(
                            message: i18n.t('legal.loadError'),
                            onRetry: _load,
                          )
                        : SingleChildScrollView(
                            child: SelectableText(
                              _text,
                              style: const TextStyle(
                                color: Colors.white,
                                height: 1.45,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===== UI yardımcıları =====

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
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(.10)),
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

class _ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorBox({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.error_outline, color: Color(0xFFFF8A8A)),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh, color: Color(0xFF8DF0A9)),
          label: const Text(
            'Yeniden dene',
            style: TextStyle(color: Color(0xFF8DF0A9)),
          ),
        ),
      ],
    );
  }
}
