import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'm1_auth.dart';

typedef Snap = QuerySnapshot<Map<String, dynamic>>;

// One place for loading and error states
Widget live(Stream<Snap> stream,
        Widget Function(List<QueryDocumentSnapshot<Map<String, dynamic>>>) build) =>
    StreamBuilder<Snap>(
      stream: stream,
      builder: (_, s) {
        if (s.hasError) return Center(child: Text('Could not load: ${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return build(s.data!.docs);
      },
    );

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Dashboard')),
        body: live(db.collection('events').snapshots(), (events) {
          final active = events.where((e) => e['status'] == 'Active').length;
          return live(db.collection('registrations').snapshots(), (regs) {
            final booked = regs.where((r) => r['status'] == 'Confirmed').toList();
            final keys = booked.map((r) => '${r['eventId']}_${r['userId']}').toSet();
            return live(db.collection('attendance').snapshots(), (att) {
              final came = att.where((a) => keys.contains(a.id)).length;
              final rate = keys.isEmpty ? 0 : came * 100 / keys.length;
              Widget stat(String label, String value) => Card(
                  child: ListTile(title: Text(label), trailing: Text(value)));
              return ListView(padding: const EdgeInsets.all(16), children: [
                stat('Active events', '$active'),
                stat('Confirmed registrations', '${booked.length}'),
                stat('Total check-ins', '${att.length}'),
                stat('Attendance rate', '${rate.toStringAsFixed(0)}%'),
              ]);
            });
          });
        }),
      );
}

class EventQrList extends StatelessWidget {
  const EventQrList({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Choose an event')),
        body: live(
          db.collection('events').snapshots(),
          (docs) => ListView(children: [
            for (final e in docs)
              ListTile(
                title: Text(e['title']),
                onTap: () => open(
                  context,
                  Scaffold(
                    appBar: AppBar(title: Text(e['title'])),
                    body: Center(
                      child: QrImageView(
                          data: 'event:${e.id}', size: 260, backgroundColor: Colors.white),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanState();
}

class _ScanState extends State<ScanScreen> {
  bool busy = false;

  Future<void> onScan(BarcodeCapture capture) async {
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (busy || code == null || !code.startsWith('event:')) return;
    busy = true;
    final eventId = code.substring(6);
    final uid = auth.currentUser!.uid;
    String msg = 'Attendance recorded';
    try {
      await db.collection('attendance').doc('${eventId}_$uid').set({
        'userId': uid,
        'eventId': eventId,
        'checkedInAt': FieldValue.serverTimestamp(),
        'verifiedBy': 'QR_Scan',
      });
    } on FirebaseException {
      msg = 'Not recorded. You may have checked in already.';
    }
    if (!mounted) return;
    toast(context, msg);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Scan event QR')),
        body: MobileScanner(onDetect: onScan),
      );
}

class AnnouncementsScreen extends StatelessWidget {
  final bool admin;
  const AnnouncementsScreen({super.key, required this.admin});

  Future<void> add(BuildContext context) async {
    final title = TextEditingController(),
        message = TextEditingController(),
        source = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New announcement'),
        content: SingleChildScrollView(
          child: Column(children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
            TextField(
                controller: message,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Message')),
            TextField(
                controller: source,
                decoration: const InputDecoration(
                    labelText: 'Source (required for religious content)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Publish')),
        ],
      ),
    );
    if (ok != true || title.text.trim().isEmpty || message.text.trim().isEmpty) return;
    await db.collection('announcements').add({
      'title': title.text.trim(),
      'message': message.text.trim(),
      'source': source.text.trim(),
      'postedBy': auth.currentUser!.uid,
      'postedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Announcements')),
        floatingActionButton: admin
            ? FloatingActionButton(onPressed: () => add(context), child: const Icon(Icons.add))
            : null,
        body: live(
          db.collection('announcements').orderBy('postedAt', descending: true).snapshots(),
          (docs) => docs.isEmpty
              ? const Center(child: Text('No announcements yet'))
              : ListView(children: [
                  for (final a in docs)
                    ListTile(
                      title: Text(a['title']),
                      subtitle: Text([a['message'], if (a['source'] != '') 'Source: ${a['source']}']
                          .join('\n')),
                    ),
                ]),
        ),
      );
}
