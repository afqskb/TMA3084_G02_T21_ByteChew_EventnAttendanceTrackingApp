import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../shared/app_themes.dart';
import 'review_event_submission/review_submission.dart';
import 'manage_user/manage_user.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  bool accounts = false;
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Dashboard'), centerTitle: true),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.pageStart, colors.pageMid, colors.pageEnd],
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  for (final account in [false, true])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: accounts == account
                                ? colors.accentEnd
                                : colors.panel,
                            foregroundColor: accounts == account
                                ? colors.onAccent
                                : null,
                          ),
                          onPressed: () => setState(() => accounts = account),
                          child: Text(account ? 'Account' : 'Event'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (accounts)
              Expanded(
                child: Center(
                  child: FilledButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const UserManagement()),
                    ),
                    child: const Text('Manage Users'),
                  ),
                ),
              )
            else
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('events')
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(child: Text('${snapshot.error}'));
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.data!.docs.isEmpty) {
                      return const Center(child: Text('No events yet'));
                    }
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      children: [
                        for (final doc in snapshot.data!.docs)
                          _event(context, doc),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _event(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final e = doc.data();
    final colors = context.appColors;
    final status = e['status'];
    final poster = e['posterUrl']?.toString() ?? '';
    void open() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReviewSubmission(eventId: doc.id)),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: open,
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 60,
                      height: 60,
                      color: colors.panelAlt,
                      child: poster.isEmpty
                          ? const Icon(Icons.event)
                          : Image.network(
                              poster,
                              fit: BoxFit.cover,
                              errorBuilder: (_, error, stack) =>
                                  const Icon(Icons.event),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${e['title'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text('${e['date'] ?? ''}'),
                        Text(
                          status == 'published'
                              ? 'Approved'
                              : '${status ?? ''}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (status == 'pending')
              OutlinedButton(
                onPressed: open,
                child: const Text('Waiting for approval'),
              )
            else if (status == 'published')
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: const BorderSide(color: Colors.redAccent),
                ),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.redAccent,
                        size: 40,
                      ),
                      title: const Text(
                        'Remove this event?',
                        textAlign: TextAlign.center,
                      ),
                      content: const Text(
                        'This will cancel the event and close registration.',
                      ),
                      actions: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  );
                  if (yes != true) return;
                  try {
                    await FirebaseFirestore.instance.runTransaction((tx) async {
                      final current = await tx.get(doc.reference);
                      if (current.data()?['status'] != 'published') {
                        throw StateError('Event status has changed');
                      }
                      tx.update(doc.reference, {
                        'status': 'cancelled',
                        'registrationOpen': false,
                      });
                    });
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('$e')));
                    }
                  }
                },
                child: const Text('Remove'),
              )
            else
              OutlinedButton(
                onPressed: open,
                child: const Text('View details'),
              ),
          ],
        ),
      ),
    );
  }
}
