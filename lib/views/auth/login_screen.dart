import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/student_provider.dart';
import '../../services/auth_service.dart';
import '../../services/class_service.dart';
import '../../theme/app_theme.dart';
import '../main_navigation.dart';

class LoginScreen extends StatefulWidget {
  final Future<bool>? campus;
  const LoginScreen({super.key, this.campus});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController();
  bool signup = false, busy = false, hidden = true;
  String? message;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> enter({bool google = false, bool reset = false}) async {
    if (busy) return;
    final address = email.text.trim();
    if (!google &&
        (!address.contains('@') ||
            (!reset &&
                (password.text.isEmpty ||
                    (signup &&
                        (name.text.trim().isEmpty ||
                            password.text.length < 6)))))) {
      setState(() => message = reset
          ? 'Enter your email address first.'
          : signup
              ? 'Enter your name, email and a password of at least 6 characters.'
              : 'Enter your email and password.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    bool signedIn = false, created = false;
    try {
      if (widget.campus != null && !await widget.campus!)
        throw StateError(
            'Firebase is unavailable. Reload the app and try again.');
      if (reset) {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: address);
        message = 'Check your email for a password reset link.';
        return;
      }
      final auth = AuthService();
      final credential = google
          ? await auth.signInWithGoogle()
          : signup
              ? await auth.signUpWithEmail(address, password.text)
              : await auth.signInWithEmail(address, password.text);
      if (credential == null) return;
      signedIn = true;
      final user = credential.user!;
      if (!google && signup) {
        created = true;
        await user.updateDisplayName(name.text.trim());
        try {
          await user.sendEmailVerification();
        } on FirebaseAuthException {
          // Classes offers a resend if delivery was interrupted.
        }
      }
      await user.getIdToken(true);
      await ClassService.enroll();
      if (!mounted) return;
      await context
          .read<StudentProvider>()
          .loadStudentProfile(user.uid, requireEnrollment: true);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => MainNavigation(userId: user.uid)));
      signedIn = false;
    } on FirebaseAuthException catch (e) {
      message = switch (e.code) {
        'popup-closed-by-user' || 'cancelled-popup-request' => null,
        'email-already-in-use' =>
          'That email already has an account. Choose Sign in.',
        'weak-password' =>
          'Use a stronger password with at least 6 characters.',
        'invalid-email' => 'Enter a valid email address.',
        'too-many-requests' => 'Too many attempts. Try again later.',
        'network-request-failed' => 'Check your connection and try again.',
        'operation-not-allowed' =>
          'This sign-in method needs to be enabled in Firebase.',
        _ => google
            ? 'Allow the Google sign-in window and try again.'
            : 'Check your email and password.',
      };
    } on StateError catch (e) {
      message = e.message;
    } catch (_) {
      message =
          'Could not load your workspace. Check your connection and try again.';
    } finally {
      if (signedIn) {
        await FirebaseAuth.instance.signOut();
        if (created) {
          signup = false;
          message = 'Your account was created. Sign in again to finish setup.';
        }
      }
      if (mounted)
        setState(() {
          busy = false;
          password.clear();
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 24),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 432),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircleAvatar(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    child: Icon(Icons.school_rounded)),
                                SizedBox(width: 10),
                                Text('CareerTwin',
                                    style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -.8))
                              ]),
                          const SizedBox(height: 24),
                          Container(
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                      color: AppColors.surfaceContainerHigh),
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Color(0x0C622608),
                                        blurRadius: 48,
                                        offset: Offset(0, 16))
                                  ]),
                              padding: EdgeInsets.all(
                                  MediaQuery.sizeOf(context).width < 400
                                      ? 18
                                      : 30),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                        signup
                                            ? 'Create account'
                                            : 'Welcome back',
                                        style: typography.headlineMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 22),
                                    OutlinedButton.icon(
                                        onPressed: busy
                                            ? null
                                            : () => enter(google: true),
                                        icon: const Text('G',
                                            style: TextStyle(
                                                fontSize: 21,
                                                fontWeight: FontWeight.w900)),
                                        label:
                                            const Text('Continue with Google'),
                                        style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 50),
                                            foregroundColor:
                                                AppColors.onSurface)),
                                    const Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 18),
                                        child: Row(children: [
                                          Expanded(child: Divider()),
                                          Text('   or   '),
                                          Expanded(child: Divider())
                                        ])),
                                    if (signup) ...[
                                      TextField(
                                          controller: name,
                                          enabled: !busy,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          textInputAction: TextInputAction.next,
                                          maxLength: 100,
                                          decoration: const InputDecoration(
                                              labelText: 'Full name',
                                              counterText: '',
                                              prefixIcon:
                                                  Icon(Icons.person_outline))),
                                      const SizedBox(height: 14)
                                    ],
                                    TextField(
                                        controller: email,
                                        enabled: !busy,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        autocorrect: false,
                                        decoration: const InputDecoration(
                                            labelText: 'Email',
                                            prefixIcon:
                                                Icon(Icons.mail_outline))),
                                    const SizedBox(height: 14),
                                    TextField(
                                        controller: password,
                                        enabled: !busy,
                                        obscureText: hidden,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        onSubmitted: (_) => enter(),
                                        decoration: InputDecoration(
                                            labelText: 'Password',
                                            prefixIcon:
                                                const Icon(Icons.lock_outline),
                                            suffixIcon: IconButton(
                                                tooltip: hidden
                                                    ? 'Show password'
                                                    : 'Hide password',
                                                onPressed: () => setState(
                                                    () => hidden = !hidden),
                                                icon: Icon(hidden
                                                    ? Icons.visibility_outlined
                                                    : Icons
                                                        .visibility_off_outlined)))),
                                    if (!signup)
                                      Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => enter(reset: true),
                                              child: const Text(
                                                  'Forgot password?')))
                                    else
                                      const SizedBox(height: 16),
                                    if (message != null)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 14),
                                          child: Text(message!,
                                              style: const TextStyle(
                                                  color: AppColors.primary))),
                                    FilledButton(
                                        onPressed: busy ? null : () => enter(),
                                        style: FilledButton.styleFrom(
                                            minimumSize: const Size(0, 50)),
                                        child: busy
                                            ? const SizedBox.square(
                                                dimension: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                        strokeWidth: 2))
                                            : Text(signup
                                                ? 'Sign up'
                                                : 'Sign in')),
                                    const SizedBox(height: 10),
                                    Wrap(
                                        alignment: WrapAlignment.center,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(signup
                                              ? 'Already have an account?'
                                              : 'New to CareerTwin?'),
                                          TextButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => setState(() {
                                                        signup = !signup;
                                                        message = null;
                                                        password.clear();
                                                        hidden = true;
                                                      }),
                                              child: Text(signup
                                                  ? 'Sign in'
                                                  : 'Sign up'))
                                        ])
                                  ]))
                        ]))))));
  }
}
