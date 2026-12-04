import '../../../services/event_expiry.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

import '../../../shared/app_themes.dart';

class CreateEvent extends StatefulWidget {
  const CreateEvent({super.key, this.event});
  final Map<String, dynamic>? event;
  @override
  State<CreateEvent> createState() => _CreateEventState();
}

class _CreateEventState extends State<CreateEvent> {
  final form = GlobalKey<FormState>();
  late final fields = {
    for (final key in [
      'title',
      'description',
      'locationName',
      'category',
      'capacity',
      'fee',
    ])
      key: TextEditingController(
        text: widget.event?[key]?.toString() ?? (key == 'fee' ? '0' : ''),
      ),
  };
  late final DateTime? existingDate = DateTime.tryParse(
    widget.event?['date']?.toString() ?? '',
  );
  late DateTime? selectedDate = existingDate;
  late TimeOfDay? selectedTime = existingDate == null
      ? null
      : TimeOfDay.fromDateTime(existingDate!);

  late final DateTime? existingEnd = parseEventDate(widget.event?['endDate'])
      ?.toUtc()
      .add(const Duration(hours: 8));
  late DateTime? endDate = existingEnd;
  late TimeOfDay? endTime = existingEnd == null
      ? null
      : TimeOfDay.fromDateTime(existingEnd!);

  DateTime malaysiaInstant(DateTime date, TimeOfDay time) => DateTime.utc(
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  ).subtract(const Duration(hours: 8));

  String dateText(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> pickDate(
    FormFieldState<DateTime> field, {
    bool end = false,
  }) async {
    final now = DateTime.now();
    final initial = (end ? endDate ?? selectedDate : selectedDate) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year < 1900 ? initial.year : 1900),
      lastDate: DateTime(initial.year > 2100 ? initial.year : 2100, 12, 31),
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (end) {
        endDate = picked;
      } else {
        selectedDate = picked;
      }
    });
    field.didChange(picked);
  }

  Future<void> pickTime(
    FormFieldState<TimeOfDay> field, {
    bool end = false,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          (end ? endTime ?? selectedTime : selectedTime) ?? TimeOfDay.now(),
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (end) {
        endTime = picked;
      } else {
        selectedTime = picked;
      }
    });
    field.didChange(picked);
  }

  late String audience = widget.event?['visibility']?.toString() ?? 'public';
  XFile? poster;
  bool busy = false;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    final start = malaysiaInstant(selectedDate!, selectedTime!);
    final end = malaysiaInstant(endDate!, endTime!);
    if (!end.isAfter(start) || !end.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'End time must be after the start time and in the future.',
          ),
        ),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final db = FirebaseFirestore.instance;
      final profile = (await db.collection('byteChew').doc(user.uid).get())
          .data()!;
      if (profile['role'] != 'organizer') {
        throw StateError('Organiser account required');
      }
      final ref = widget.event == null
          ? db.collection('events').doc()
          : db.collection('events').doc(widget.event!['id'].toString());
      var url = widget.event?['posterUrl']?.toString() ?? '';
      if (poster != null) {
        final bytes = await poster!.readAsBytes();
        if (bytes.length > 5 * 1024 * 1024) {
          throw StateError('Poster must be under 5 MB');
        }
        final storage = FirebaseStorage.instance.ref(
          'event_posters/${user.uid}/${ref.id}/${DateTime.now().millisecondsSinceEpoch}',
        );
        await storage.putData(
          bytes,
          SettableMetadata(contentType: poster!.mimeType ?? 'image/jpeg'),
        );
        url = await storage.getDownloadURL();
      }
      final data = <String, dynamic>{
        for (final entry in fields.entries) entry.key: entry.value.text.trim(),
        'date':
            '${dateText(selectedDate!)} ${selectedTime!.hour.toString().padLeft(2, '0')}:${selectedTime!.minute.toString().padLeft(2, '0')}',
        'endDate': Timestamp.fromDate(end),
        'capacity': int.parse(fields['capacity']!.text),
        'fee': double.parse(fields['fee']!.text),
        'visibility': audience,
        'posterUrl': url,
        'organiserId': user.uid,
        'contactEmail': profile['email'] ?? user.email ?? '',
        'contactPhone': profile['phoneNumber'] ?? user.phoneNumber ?? '',
        'status': 'pending',
        'registrationOpen': false,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (widget.event == null) {
        await ref.set({...data, 'attendeeCount': 0});
      } else {
        await db.runTransaction((tx) async {
          final old = await tx.get(ref);
          if (!old.exists ||
              old.data()?['organiserId'] != user.uid ||
              old.data()?['status'] == 'cancelled') {
            throw StateError('Event cannot be edited');
          }
          final count = (old.data()?['attendeeCount'] as num?)?.toInt() ?? 0;
          if ((data['capacity'] as int) < count) {
            throw StateError('Capacity is below current attendance');
          }
          tx.set(ref, {
            ...data,
            'attendeeCount': count,
          }, SetOptions(merge: true));
        });
      }
      if (mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (c) => AlertDialog(
            icon: Icon(
              Icons.send_rounded,
              color: c.appColors.accentText,
              size: 40,
            ),
            title: const Text(
              'Event submitted for admin approval',
              textAlign: TextAlign.center,
            ),
            content: const Text(
              'Check Event Management for the review status.',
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
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: 85,
        leading: TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        title: Text(widget.event == null ? 'Create Event' : 'Edit Event'),
        centerTitle: false,
        actions: const [SizedBox(width: 12)],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.pageStart, colors.pageMid, colors.pageEnd],
          ),
        ),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(84),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  side: BorderSide(color: colors.border),
                ),
                onPressed: busy
                    ? null
                    : () async {
                        final file = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                        );
                        if (mounted && file != null) {
                          setState(() => poster = file);
                        }
                      },
                icon: const Icon(Icons.image_outlined),
                label: Text(poster?.name ?? 'Upload poster (optional)'),
              ),
              if (poster == null &&
                  (widget.event?['posterUrl']?.toString().isNotEmpty ?? false))
                Image.network(
                  widget.event!['posterUrl'].toString(),
                  height: 140,
                ),
              for (final entry in fields.entries) ...[
                if (entry.key == 'locationName') ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: FormField<DateTime>(
                      initialValue: selectedDate,
                      validator: (value) =>
                          value == null ? 'Select a date' : null,
                      builder: (field) => InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: busy ? null : () => pickDate(field),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Start date',
                            suffixIcon: const Icon(
                              Icons.calendar_today_outlined,
                            ),
                            errorText: field.errorText,
                            enabled: !busy,
                          ),
                          child: Text(
                            selectedDate == null
                                ? 'Select date'
                                : dateText(selectedDate!),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: FormField<TimeOfDay>(
                      initialValue: selectedTime,
                      validator: (value) =>
                          value == null ? 'Select a time' : null,
                      builder: (field) => InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: busy ? null : () => pickTime(field),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Start time',
                            suffixIcon: const Icon(Icons.access_time),
                            errorText: field.errorText,
                            enabled: !busy,
                          ),
                          child: Text(
                            selectedTime == null
                                ? 'Select time'
                                : selectedTime!.format(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: FormField<DateTime>(
                      initialValue: endDate,
                      validator: (value) =>
                          value == null ? 'Select a date' : null,
                      builder: (field) => InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: busy ? null : () => pickDate(field, end: true),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'End date',
                            suffixIcon: const Icon(
                              Icons.calendar_today_outlined,
                            ),
                            errorText: field.errorText,
                            enabled: !busy,
                          ),
                          child: Text(
                            endDate == null
                                ? 'Select date'
                                : dateText(endDate!),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: FormField<TimeOfDay>(
                      initialValue: endTime,
                      validator: (value) =>
                          value == null ? 'Select a time' : null,
                      builder: (field) => InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: busy ? null : () => pickTime(field, end: true),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'End time',
                            suffixIcon: const Icon(Icons.access_time),
                            errorText: field.errorText,
                            enabled: !busy,
                          ),
                          child: Text(
                            endTime == null
                                ? 'Select time'
                                : endTime!.format(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: TextFormField(
                    controller: entry.value,
                    enabled: !busy,
                    decoration: InputDecoration(
                      labelText: const {
                        'title': 'Event title',
                        'description': 'Description',
                        'category': 'Category',
                        'locationName': 'Location',
                        'capacity': 'Capacity',
                        'fee': 'Fee (RM)',
                      }[entry.key],
                    ),
                    maxLines: entry.key == 'description' ? 3 : 1,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Required';
                      if (entry.key == 'capacity' &&
                          (int.tryParse(v) ?? 0) <= 0) {
                        return 'Enter a positive capacity';
                      }
                      if (entry.key == 'fee' &&
                          (double.tryParse(v) == null ||
                              !double.parse(v).isFinite ||
                              double.parse(v) < 0)) {
                        return 'Enter a valid fee';
                      }
                      return null;
                    },
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Text('Audience'),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final option in ['public', 'university'])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: audience == option
                                ? colors.accentEnd
                                : colors.panel,
                            foregroundColor: audience == option
                                ? colors.onAccent
                                : null,
                          ),
                          onPressed: busy
                              ? null
                              : () => setState(() => audience = option),
                          child: Text(
                            option == 'public' ? 'Public' : 'Student',
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.panelAlt,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.border),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'An admin reviews your event before it goes live. Contact details are taken from your profile.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accentEnd,
                  foregroundColor: colors.onAccent,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: busy ? null : save,
                child: Text(busy ? 'Submitting…' : 'Submit for approval'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
