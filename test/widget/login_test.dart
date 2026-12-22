import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:event_tracking_app/screens/authenticate/reset_password_dialog.dart';

void main() {
  Future<void> openDialog(WidgetTester tester, {String email = ''}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showDialog<String>(
                    context: context,
                    builder: (_) => ResetPasswordDialog(initialEmail: email),
                  );
                },
                child: const Text('Open Dialog'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();
  }

  testWidgets('Password reset dialog opens', (tester) async {
    await openDialog(tester);

    expect(find.text('Reset password'), findsOneWidget);
    expect(find.text('Send link'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('Empty email displays validation error', (tester) async {
    await openDialog(tester);

    await tester.tap(find.text('Send link'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter your email address.'), findsOneWidget);
  });

  testWidgets('Invalid email displays validation error', (tester) async {
    await openDialog(tester);

    await tester.enterText(find.byType(TextFormField), 'invalid-email');

    await tester.tap(find.text('Send link'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter a valid email address.'), findsOneWidget);
  });

  testWidgets('Valid email closes the reset dialog', (tester) async {
    await openDialog(tester);

    await tester.enterText(find.byType(TextFormField), 'student@example.com');

    await tester.tap(find.text('Send link'));
    await tester.pumpAndSettle();

    expect(find.text('Reset password'), findsNothing);
  });

  testWidgets('Cancel button closes the reset dialog', (tester) async {
    await openDialog(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Reset password'), findsNothing);
  });
}
