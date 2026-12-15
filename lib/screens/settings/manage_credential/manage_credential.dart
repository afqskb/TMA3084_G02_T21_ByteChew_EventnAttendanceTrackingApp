import 'package:event_tracking_app/services/connectivity_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

class ManageCredential extends StatefulWidget {
  const ManageCredential({super.key});

  @override
  State<ManageCredential> createState() => _ManageCredentialState();
}

class _ManageCredentialState extends State<ManageCredential> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _loading = false;
  bool _hideCurrent = true;
  bool _hideNew = true;

  User? get _user => FirebaseAuth.instance.currentUser;

  bool get _hasPassword =>
      _user?.providerData.any((p) => p.providerId == 'password') ?? false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _providerLabel(String id) {
    switch (id) {
      case 'password':
        return 'Email & password';
      case 'google.com':
        return 'Google';
      case 'microsoft.com':
        return 'Microsoft';
      default:
        return id;
    }
  }

  Future<void> _changePassword() async {
    if (!_formKey.currentState!.validate()) return;
    final user = _user;
    if (user == null || user.email == null) return;

    setState(() => _loading = true);
    try {
      await ConnectivityService.requireInternet();
      // Re-authenticate first: updatePassword is a sensitive operation.
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: _currentCtrl.text,
      );
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(_newCtrl.text);

      if (!mounted) return;
      _currentCtrl.clear();
      _newCtrl.clear();
      _confirmCtrl.clear();
      _showMessage('Password updated successfully.');
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _showMessage(_errorText(e));
    } catch (e) {
      if (mounted) {
        _showMessage(
          ConnectivityService.message(e, 'Operation could not be confirmed.'),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendResetEmail() async {
    final email = _user?.email;
    if (email == null) return;

    setState(() => _loading = true);
    try {
      await ConnectivityService.requireInternet();
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      _showMessage('Password reset email sent to $email.');
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _showMessage(_errorText(e));
    } catch (e) {
      if (mounted) {
        _showMessage(
          ConnectivityService.message(e, 'Operation could not be confirmed.'),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _errorText(FirebaseAuthException e) {
    switch (e.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Your current password is incorrect.';
      case 'weak-password':
        return 'The new password is too weak.';
      case 'requires-recent-login':
        return 'Please sign in again and retry.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return ConnectivityService.offline;
      default:
        return e.message ?? 'Something went wrong.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Manage Credential')),
      body: user == null
          ? const Center(child: Text('You are not signed in.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // --- Authentication methods ---
                Text('Sign-in methods', style: textTheme.titleMedium),
                const SizedBox(height: 8),
                ...user.providerData.map(
                  (p) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.verified_user_outlined),
                    title: Text(_providerLabel(p.providerId)),
                    subtitle: Text(p.email ?? ''),
                  ),
                ),
                const Divider(height: 32),

                // --- Change password ---
                if (!_hasPassword)
                  Text(
                    'You sign in with a third-party account, so there is no '
                    'password to change here.',
                    style: textTheme.bodyMedium,
                  )
                else ...[
                  Text('Change password', style: textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _currentCtrl,
                          obscureText: _hideCurrent,
                          decoration: InputDecoration(
                            labelText: 'Current password',
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _hideCurrent
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () =>
                                  setState(() => _hideCurrent = !_hideCurrent),
                            ),
                          ),
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'Enter your current password'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _newCtrl,
                          obscureText: _hideNew,
                          decoration: InputDecoration(
                            labelText: 'New password',
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _hideNew
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                              onPressed: () =>
                                  setState(() => _hideNew = !_hideNew),
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.length < 8) {
                              return 'Use at least 8 characters';
                            }
                            if (v == _currentCtrl.text) {
                              return 'New password must differ from current';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _confirmCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Confirm new password',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => v != _newCtrl.text
                              ? 'Passwords do not match'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _loading ? null : _changePassword,
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Update password'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _loading ? null : _sendResetEmail,
                      child: const Text(
                        'Forgot your password? Email me a reset link',
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
