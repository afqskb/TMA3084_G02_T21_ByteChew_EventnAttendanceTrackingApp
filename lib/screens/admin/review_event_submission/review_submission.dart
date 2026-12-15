import 'package:event_tracking_app/services/connectivity_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../shared/app_themes.dart';

class ReviewSubmission extends StatelessWidget {
  const ReviewSubmission({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection('events').doc(eventId);

    final colors = context.appColors;

    Future<void> decide(String status) async {
      try {
        await ConnectivityService.requireInternet();
        final reviewer = FirebaseAuth.instance.currentUser?.uid;

        if (reviewer == null) {
          throw StateError('Please sign in again');
        }

        await FirebaseFirestore.instance.runTransaction((tx) async {
          final snap = await tx.get(ref);

          if (!snap.exists) {
            throw StateError('Event no longer exists');
          }

          if (snap.data()?['status'] != 'pending') {
            throw StateError('Submission is no longer pending');
          }

          tx.update(ref, {
            'status': status,
            'registrationOpen': status == 'published',
            'reviewedAt': FieldValue.serverTimestamp(),
            'reviewedBy': reviewer,
          });
        });

        if (context.mounted) {
          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (c) => AlertDialog(
              icon: Icon(
                status == 'rejected'
                    ? Icons.cancel_outlined
                    : Icons.check_circle_outline,
                color: status == 'rejected'
                    ? Colors.redAccent
                    : c.appColors.accentText,
                size: 44,
              ),
              title: Text(
                status == 'rejected'
                    ? 'You have rejected this event!'
                    : 'Event approved!',
                textAlign: TextAlign.center,
              ),
              content: const Text(
                'The event status has been updated.',
                textAlign: TextAlign.center,
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('OK'),
                  ),
                ),
              ],
            ),
          );

          if (context.mounted) {
            Navigator.pop(context);
          }
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(ConnectivityService.message(e, '$e'))),
          );
        }
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Event Details'), centerTitle: true),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.pageStart, colors.pageMid, colors.pageEnd],
          ),
        ),
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: ref.snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('${snapshot.error}'));
            }

            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final e = snapshot.data!.data();

            if (e == null) {
              return const Center(child: Text('Event not found'));
            }

            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Container(
                    height: 200,
                    color: colors.panelAlt,
                    child: (e['posterUrl']?.toString() ?? '').isEmpty
                        ? const Center(
                            child: Icon(Icons.image_outlined, size: 48),
                          )
                        : Image.network(
                            e['posterUrl'].toString(),
                            fit: BoxFit.cover,
                            errorBuilder: (_, error, stack) => const Center(
                              child: Icon(Icons.image_not_supported),
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 16),

                Text(
                  '${e['title'] ?? ''}',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 8),

                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(
                      avatar: const Icon(Icons.calendar_today, size: 16),
                      label: Text('${e['date'] ?? ''}'),
                    ),
                    Chip(
                      label: Text(
                        e['status'] == 'published'
                            ? 'Approved'
                            : '${e['status']}',
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Audience'),
                              Text(
                                e['visibility'] == 'university'
                                    ? 'Student'
                                    : 'Public',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('Capacity'),
                            Text(
                              '${e['capacity'] ?? ''}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                const Text(
                  'Description',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 8),

                Text('${e['description'] ?? ''}'),

                const SizedBox(height: 12),

                Text('Category: ${e['category'] ?? ''}'),
                Text('Fee: RM ${e['fee'] ?? 0}'),

                const SizedBox(height: 16),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.location_on, color: colors.accentText),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${e['locationName'] ?? ''}')),
                          ],
                        ),

                        const Divider(),

                        const Text('Contact details'),
                        Text('${e['contactEmail'] ?? ''}'),
                        Text('${e['contactPhone'] ?? ''}'),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                if (e['status'] == 'pending')
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          side: const BorderSide(color: Colors.redAccent),
                          minimumSize: const Size(100, 48),
                        ),
                        onPressed: () => decide('rejected'),
                        child: const Text('Reject'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.accentEnd,
                          foregroundColor: colors.onAccent,
                          minimumSize: const Size(100, 48),
                        ),
                        onPressed: () => decide('published'),
                        child: const Text('Approve'),
                      ),
                    ],
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'This submission is no longer pending.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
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
