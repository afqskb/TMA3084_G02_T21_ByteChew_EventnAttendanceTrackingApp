import 'package:event_tracking_app/services/connectivity_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:event_tracking_app/services/auth.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'dart:async';

import 'package:event_tracking_app/screens/authenticate/reset_password_dialog.dart';

class SignIn extends StatefulWidget {
  final VoidCallback toggleView;

  const SignIn({super.key, required this.toggleView});

  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final AuthService _auth = AuthService();
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _loading = false;
  bool _obscurePassword = true;
  String _error = '';

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInWithEmail() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      await ConnectivityService.requireInternet();
      final result = await _auth.signInWithEmailAndPassword(
        _emailController.text.trim(),
        _passwordController.text,
      );

      if (result == null && mounted) {
        setState(() {
          _error = 'Unable to sign in. Please check your details.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ConnectivityService.message(
            e,
            'Sign-in failed. Please try again.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    await _runExternalSignIn(() => _auth.signInWithGoogle());
  }

  Future<void> _signInWithMicrosoft() async {
    await _runExternalSignIn(() => _auth.signInWithMicrosoft());
  }

  Future<void> _runExternalSignIn(
    Future<dynamic> Function() signInMethod,
  ) async {
    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      await ConnectivityService.requireInternet();
      final result = await signInMethod().timeout(const Duration(seconds: 60));

      if (result == null && mounted) {
        setState(() {
          _error = 'Sign-in was cancelled or unsuccessful.';
        });
      }
    } on TimeoutException {
      debugPrint('External sign-in timed out');
      if (mounted) {
        setState(() => _error = 'Sign-in timed out. Please try again.');
      }
    } catch (e, st) {
      debugPrint('External sign-in error: $e\n$st');
      if (mounted) {
        setState(() => _error = 'Sign-in failed. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _forgotPassword() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) =>
          ResetPasswordDialog(initialEmail: _emailController.text.trim()),
    );
    if (email == null || !mounted) return;

    setState(() => _loading = true);
    String message =
        'If an account exists for $email, a reset link has been sent.';

    try {
      await ConnectivityService.requireInternet();
      await _auth.sendPasswordReset(email).timeout(const Duration(seconds: 15));
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-email':
          message = 'That email address is not valid.';
        case 'too-many-requests':
          message = 'Too many attempts. Please try again later.';
        case 'network-request-failed':
          message = ConnectivityService.offline;
        default:
          // Includes 'user-not-found': keep the generic message so the app
          // doesn't reveal which emails are registered.
          break;
      }
    } catch (e) {
      message = ConnectivityService.message(
        e,
        'Something went wrong. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.primary.withValues(alpha: 0.12),
              theme.scaffoldBackgroundColor,
              colors.secondary.withValues(alpha: 0.08),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  color: theme.cardColor,
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Icon(
                            Icons.event_available_rounded,
                            size: 58,
                            color: colors.primary,
                          ),
                          const SizedBox(height: 16),

                          Text(
                            'Welcome Back',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),

                          Text(
                            'Sign in to discover and manage university events.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 28),

                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email address',
                              hintText: 'Enter your email',
                              prefixIcon: Icon(Icons.email_outlined),
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Please enter your email address.';
                              }
                              if (!value.contains('@')) {
                                return 'Please enter a valid email address.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            autofillHints: const [AutofillHints.password],
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please enter your password.';
                              }
                              return null;
                            },
                          ),

                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _loading ? null : _forgotPassword,
                              child: const Text('Forgot password?'),
                            ),
                          ),

                          if (_error.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              _error,
                              style: TextStyle(
                                color: colors.error,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],

                          const SizedBox(height: 22),

                          SizedBox(
                            height: 50,
                            child: FilledButton(
                              onPressed: _loading ? null : _signInWithEmail,
                              child: _loading
                                  ? const SizedBox(
                                      height: 22,
                                      width: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('Sign In'),
                            ),
                          ),

                          const SizedBox(height: 22),

                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'OR CONTINUE WITH',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 18),

                          OutlinedButton.icon(
                            onPressed: _loading ? null : _signInWithMicrosoft,
                            icon: const Icon(Icons.school_outlined),
                            label: const Text('Continue with Microsoft'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                          const SizedBox(height: 12),

                          OutlinedButton.icon(
                            onPressed: _loading ? null : _signInWithGoogle,
                            icon: const Icon(Icons.g_mobiledata, size: 30),
                            label: const Text('Continue with Google'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),

                          const SizedBox(height: 24),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  "Don't have a public account?",
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                              TextButton(
                                onPressed: _loading ? null : widget.toggleView,
                                child: const Text('Register'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
