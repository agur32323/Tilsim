// lib/screens/edit_profile_screen.dart
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'package:fisilti/i18n/i18n.dart';

class EditProfileScreen extends StatefulWidget {
  final String userId; // SettingsScreen bunu gönderiyor (boş da gelebilir)

  const EditProfileScreen({super.key, required this.userId});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _uid; // gerçek düzenlenecek uid
  bool _loading = true;
  bool _saving = false;

  final _displayNameCtrl = TextEditingController();
  String? _photoBase64;

  bool _depsInited = false;

  @override
  void initState() {
    super.initState();
    // !!! BURADA provider erişimi yok
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_depsInited) return;
    _depsInited = true;

    // Güvenli: initState sonrası çağrılır.
    _resolveUserAndLoad();
  }

  Future<void> _resolveUserAndLoad() async {
    final current = FirebaseAuth.instance.currentUser;
    _uid = (widget.userId.isNotEmpty ? widget.userId : current?.uid);

    if (_uid == null) {
      if (!mounted) return;
      final i18n = I18n.read(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(i18n.t('settings.profile.loadFail'))),
      );
      Navigator.maybePop(context);
      return;
    }

    await _loadUser();
  }

  Future<void> _loadUser() async {
    setState(() => _loading = true);
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_uid)
          .get();
      final data = doc.data() ?? {};

      _displayNameCtrl.text =
          (data['displayName'] as String?) ??
          (data['username'] as String?) ??
          'User';
      final b64 = data['profileImageBase64'] as String?;
      _photoBase64 = (b64 != null && b64.isNotEmpty) ? b64 : null;
    } catch (e) {
      if (mounted) {
        final i18n = I18n.read(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.t('settings.profile.loadFail'))),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickPhoto() async {
    final i18n = I18n.read(context);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;

      final compressed = await FlutterImageCompress.compressWithFile(
        File(picked.path).absolute.path,
        quality: 72,
        minWidth: 360,
        minHeight: 360,
        format: CompressFormat.jpeg,
      );
      if (compressed == null) throw Exception('compress-failed');

      setState(() => _photoBase64 = base64Encode(compressed));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(i18n.t('profile_image_updated'))));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            i18n.t('profile_image_update_failed', vars: {'error': '$e'}),
          ),
        ),
      );
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_uid == null) return;

    final i18n = I18n.read(context);

    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(_uid).set({
        'displayName': _displayNameCtrl.text.trim(),
        if (_photoBase64 != null) 'profileImageBase64': _photoBase64,
      }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(i18n.t('settings.profile.saved'))));
      Navigator.maybePop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(i18n.t('operation_failed', vars: {'error': '$e'})),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = I18n.of(context); // build içinde of() güvenli

    return Scaffold(
      appBar: AppBar(title: Text(i18n.t('settings.profile.title'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: _pickPhoto,
                        child: CircleAvatar(
                          radius: 48,
                          backgroundImage: (_photoBase64 != null)
                              ? MemoryImage(base64Decode(_photoBase64!))
                              : null,
                          child: _photoBase64 == null
                              ? const Icon(Icons.person, size: 44)
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _displayNameCtrl,
                      decoration: InputDecoration(
                        labelText: i18n.t('nickname'),
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? i18n.t('validation.required')
                          : null,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save),
                      label: Text(i18n.t('save')),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
