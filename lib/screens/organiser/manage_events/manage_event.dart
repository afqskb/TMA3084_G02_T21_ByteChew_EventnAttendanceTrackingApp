import 'package:event_tracking_app/services/connectivity_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/app_themes.dart';
import '../create_event/create_event.dart';

class ManageEvent extends StatelessWidget {
  const ManageEvent({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return const Scaffold(body: Center(child: Text('Please sign in again.')));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Event Management')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreateEvent()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Create Event'),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.pageStart, colors.pageMid, colors.pageEnd],
          ),
        ),
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('events')
              .where('organiserId', isEqualTo: uid)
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
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
              children: [
                for (final doc in snapshot.data!.docs)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${doc.data()['title']}',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            'Status: ${doc.data()['status'] == 'published' ? 'Approved' : doc.data()['status']}',
                          ),
                          if (doc.data()['status'] == 'published')
                            Text(
                              'Live attendees: ${doc.data()['attendeeCount']} / ${doc.data()['capacity']}',
                            ),
                          if (doc.data()['status'] != 'cancelled')
                            Wrap(
                              children: [
                                TextButton(
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CreateEvent(
                                        event: {...doc.data(), 'id': doc.id},
                                      ),
                                    ),
                                  ),
                                  child: const Text('Edit Event'),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    final yes = await showDialog<bool>(
                                      context: context,
                                      builder: (c) => AlertDialog(
                                        title: const Text('Cancel event?'),
                                        content: const Text(
                                          'This event will no longer accept attendance.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(c, false),
                                            child: const Text('Undo'),
                                          ),
                                          FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(c, true),
                                            child: const Text('Yes'),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (yes == true && context.mounted) {
                                      try {
                                        await ConnectivityService.requireInternet();
                                        await FirebaseFirestore.instance
                                            .runTransaction((tx) async {
                                              final latest = await tx.get(
                                                doc.reference,
                                              );

                                              if (!latest.exists ||
                                                  latest.data()?['organiserId'] !=
                                                      uid ||
                                                  latest.data()?['status'] ==
                                                      'cancelled') {
                                                throw StateError(
                                                  'Event is no longer available for cancellation',
                                                );
                                              }

                                              tx.update(doc.reference, {
                                                'status': 'cancelled',
                                                'registrationOpen': false,
                                                'attendeeCount': 0,
                                              });
                                            });
                                      } catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    ConnectivityService.message(
                                                      e,
                                                      '$e',
                                                    ),
                                                  ),
                                                ),
                                              );
                                        }
                                      }
                                    }
                                  },
                                  child: const Text(
                                    'Cancel Event',
                                    style: TextStyle(color: Colors.redAccent),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
