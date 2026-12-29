import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'm4.dart';

final db = FirebaseFirestore.instance;
final auth = FirebaseAuth.instance;

void open(BuildContext c, Widget page) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => page));
void toast(BuildContext c, String msg) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(msg)));

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: auth.authStateChanges(),
        builder: (_, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return s.hasData ? const HomeScreen() : const LoginScreen();
        },
      );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(), pass = TextEditingController();

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> submit(bool register) async {
    if (!form.currentState!.validate()) return;
    try {
      if (register) {
        final cred = await auth.createUserWithEmailAndPassword(
            email: email.text.trim(), password: pass.text);
        await db.collection('users').doc(cred.user!.uid).set({
          'uid': cred.user!.uid,
          'email': cred.user!.email,
          'fullName': '',
          'phoneNumber': '',
          'role': 'Jemaah',
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await auth.signInWithEmailAndPassword(
            email: email.text.trim(), password: pass.text);
      }
    } on FirebaseException catch (e) {
      if (mounted) toast(context, e.message ?? e.code);
    }
  }

  Future<void> reset() async {
    if (!email.text.contains('@')) return toast(context, 'Enter your email first');
    try {
      await auth.sendPasswordResetEmail(email: email.text.trim());
      if (mounted) toast(context, 'Check your email for a reset link');
    } on FirebaseException catch (e) {
      if (mounted) toast(context, e.message ?? e.code);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sign in')),
        body: Form(
          key: form,
          child: ListView(padding: const EdgeInsets.all(24), children: [
            TextFormField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: (v) => v!.contains('@') ? null : 'Enter a valid email',
            ),
            TextFormField(
              controller: pass,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (v) => v!.length >= 6 ? null : 'At least 6 characters',
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: () => submit(false), child: const Text('Sign in')),
            TextButton(onPressed: () => submit(true), child: const Text('Create account')),
            TextButton(onPressed: reset, child: const Text('Forgot password')),
          ]),
        ),
      );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: db.collection('users').doc(auth.currentUser!.uid).snapshots(),
        builder: (context, s) {
          final admin = s.data?.data()?['role'] == 'admin';
          Widget item(String label, Widget page) => ListTile(
              title: Text(label),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(context, page));
          return Scaffold(
            appBar: AppBar(title: const Text('SHAS Mosque'), actions: [
              IconButton(icon: const Icon(Icons.logout), onPressed: auth.signOut),
            ]),
            body: ListView(children: [
              item('My profile', const ProfileScreen()),
              item('Announcements', AnnouncementsScreen(admin: admin)),
              item('Scan attendance QR', const ScanScreen()),
              if (admin) item('Dashboard', const DashboardScreen()),
              if (admin) item('Show event QR', const EventQrList()),
              // Add Aiman's and Afiq's screens here
            ]),
          );
        },
      );
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends State<ProfileScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(), phone = TextEditingController();
  final ref = db.collection('users').doc(auth.currentUser!.uid);
  bool exists = false, loading = true;
  String category = 'Student';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await ref.get();
    exists = d.exists;
    name.text = d.data()?['fullName'] ?? '';
    phone.text = d.data()?['phoneNumber'] ?? '';
    category = d.data()?['category'] ?? 'Student';
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    final data = {
      'fullName': name.text.trim(),
      'phoneNumber': phone.text.trim(),
      'category': category,
    };
    try {
      if (exists) {
        await ref.update(data);
      } else {
        await ref.set({
          ...data,
          'uid': ref.id,
          'email': auth.currentUser!.email,
          'role': 'Jemaah',
          'createdAt': FieldValue.serverTimestamp(),
        });
        exists = true;
      }
      if (mounted) toast(context, 'Profile saved');
    } on FirebaseException catch (e) {
      if (mounted) toast(context, e.message ?? e.code);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('My profile')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: form,
                child: ListView(padding: const EdgeInsets.all(24), children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Full name'),
                    validator: (v) => v!.trim().isEmpty ? 'Enter your name' : null,
                  ),
                  TextFormField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone (optional)'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: ['Student', 'Staff']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => category = v!,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: save, child: const Text('Save profile')),
                ]),
              ),
      );
}