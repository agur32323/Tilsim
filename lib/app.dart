import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:fisilti/screens/main_navigation_screen.dart';
import 'screens/adminuserlistscreen.dart';
import 'screens/login_screen.dart';

class FisiltiApp extends StatelessWidget {
  final bool startAtHome;
  const FisiltiApp({super.key, required this.startAtHome});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fısıltı',
      debugShowCheckedModeBanner: false,

      // Yalnızca light tema
      theme: ThemeData.light(),

      // Router
      home: startAtHome ? const _RoleBasedRouter() : const LoginScreen(),
      routes: {'/login': (context) => const LoginScreen()},
    );
  }
}

class _RoleBasedRouter extends StatelessWidget {
  const _RoleBasedRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const LoginScreen();
    }

    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError || !snapshot.hasData || !snapshot.data!.exists) {
          return const LoginScreen();
        }

        final data = snapshot.data!.data() as Map<String, dynamic>;
        final role = data['role'] ?? 'user';
        return role == 'admin'
            ? const AdminUserListScreen()
            : const MainNavigationScreen();
      },
    );
  }
}
