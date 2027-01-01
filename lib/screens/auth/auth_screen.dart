import 'package:flutter/material.dart';

import '../../services/auth_controller.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/auth_validators.dart';
import '../../widgets/design_system/design_system.dart';
import '../../widgets/ecocycle_logo.dart';
import '../../widgets/floating_eco_illustration.dart';

enum AuthScreenMode {
  login,
  register,
}

/// Emerald-and-white login and citizen-only registration screen.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.controller,
    this.initialMode = AuthScreenMode.login,
    this.bannerMessage,
  });

  final AuthController controller;
  final AuthScreenMode initialMode;
  final String? bannerMessage;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final GlobalKey<FormState> _loginFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _registerFormKey = GlobalKey<FormState>();

  final TextEditingController _loginEmailController = TextEditingController();
  final TextEditingController _loginPasswordController =
      TextEditingController();

  final TextEditingController _regNameController = TextEditingController();
  final TextEditingController _regEmailController = TextEditingController();
  final TextEditingController _regPhoneController = TextEditingController();
  final TextEditingController _regPasswordController = TextEditingController();
  final TextEditingController _regConfirmController = TextEditingController();

  late AuthScreenMode _mode;
  bool _obscureLoginPassword = true;
  bool _obscureRegPassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;

  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void dispose() {
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    _regNameController.dispose();
    _regEmailController.dispose();
    _regPhoneController.dispose();
    _regPasswordController.dispose();
    _regConfirmController.dispose();
    super.dispose();
  }

  void _switchMode(AuthScreenMode next) {
    if (_isSubmitting || _mode == next) return;
    setState(() {
      _mode = next;
      _errorMessage = null;
      _successMessage = null;
    });
  }

  Future<void> _submitLogin() async {
    if (_isSubmitting) return;
    if (!(_loginFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      await widget.controller.signIn(
        email: _loginEmailController.text,
        password: _loginPasswordController.text,
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
    } on AuthServiceException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Unable to sign in right now. Please try again.';
      });
    }
  }

  Future<void> _submitRegistration() async {
    if (_isSubmitting) return;
    if (!(_registerFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final result = await widget.controller.registerCitizen(
        fullName: _regNameController.text,
        email: _regEmailController.text,
        password: _regPasswordController.text,
        phone: _regPhoneController.text,
      );
      if (!mounted) return;

      if (result.requiresEmailVerification) {
        final verifiedEmail = result.email ?? _regEmailController.text.trim();
        _loginEmailController.text = verifiedEmail;
        _regPasswordController.clear();
        _regConfirmController.clear();
        setState(() {
          _isSubmitting = false;
          _mode = AuthScreenMode.login;
          _successMessage =
              'Account created! Verify $verifiedEmail using the link sent to your inbox, then sign in.';
        });
      } else {
        setState(() {
          _isSubmitting = false;
        });
      }
    } on AuthServiceException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage =
            'Could not complete citizen registration. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final banner = _errorMessage == null && _successMessage == null
        ? widget.bannerMessage
        : null;

    final formColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AuthModeSwitcher(
          mode: _mode,
          onChanged: _switchMode,
        ),
        const SizedBox(height: 16),
        if (banner != null) ...[
          _AuthFeedbackBanner(
            message: banner,
            isError: true,
          ),
          const SizedBox(height: 12),
        ],
        if (_errorMessage != null) ...[
          _AuthFeedbackBanner(
            message: _errorMessage!,
            isError: true,
          ),
          const SizedBox(height: 12),
        ],
        if (_successMessage != null) ...[
          _AuthFeedbackBanner(
            message: _successMessage!,
            isError: false,
          ),
          const SizedBox(height: 12),
        ],
        EcoLayeredCard(
          borderRadius: AppRadii.xl,
          padding: const EdgeInsets.all(20),
          child: AnimatedSize(
            duration: disableAnimations ? Duration.zero : AppMotion.medium,
            curve: AppMotion.standardCurve,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: disableAnimations ? Duration.zero : AppMotion.fast,
              child: _mode == AuthScreenMode.login
                  ? KeyedSubtree(
                      key: const ValueKey<AuthScreenMode>(AuthScreenMode.login),
                      child: _buildLoginForm(),
                    )
                  : KeyedSubtree(
                      key: const ValueKey<AuthScreenMode>(
                        AuthScreenMode.register,
                      ),
                      child: _buildRegistrationForm(),
                    ),
            ),
          ),
        ),
      ],
    );

    final brandHeader = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Center(child: EcoCycleLogo(markSize: 48)),
        const SizedBox(height: 12),
        EcoGlassSurface(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          tintColor: AppColors.mintSurface,
          borderColor: AppColors.softMintBorder,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.eco_rounded,
                size: 14,
                color: AppColors.primaryGreen,
              ),
              SizedBox(width: 6),
              Text(
                'Together for a Cleaner India.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.deepForest,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _mode == AuthScreenMode.login
              ? 'Welcome back'
              : 'Create your account',
          textAlign: TextAlign.center,
          style: textTheme.headlineMedium,
        ),
        const SizedBox(height: 6),
        Text(
          _mode == AuthScreenMode.login
              ? 'Sign in to report waste, track cleanup progress, and explore live density maps.'
              : 'Join EcoCycle to report neighborhood waste and monitor resolutions.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium,
        ),
      ],
    );

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AppGradients.screenBackdrop,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isTabletOrDesktop = constraints.maxWidth >= 820;

              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isTabletOrDesktop ? 920 : 480,
                    ),
                    child: isTabletOrDesktop
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                flex: 5,
                                child: EcoLayeredCard(
                                  gradient: AppGradients.mintHeroSurface,
                                  borderRadius: AppRadii.xl,
                                  padding: const EdgeInsets.all(28),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const FloatingEcoIllustration(size: 92),
                                      const SizedBox(height: 18),
                                      brandHeader,
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                flex: 6,
                                child: formColumn,
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              brandHeader,
                              const SizedBox(height: 20),
                              formColumn,
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildLoginForm() {
    return Form(
      key: _loginFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const ValueKey<String>('login_email_field'),
            controller: _loginEmailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            enabled: !_isSubmitting,
            validator: AuthValidators.validateEmail,
            decoration: _inputDecoration(
              label: 'Email address',
              hint: 'you@example.com',
              icon: Icons.email_outlined,
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const ValueKey<String>('login_password_field'),
            controller: _loginPasswordController,
            obscureText: _obscureLoginPassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            enabled: !_isSubmitting,
            validator: AuthValidators.validateLoginPassword,
            onFieldSubmitted: (_) => _submitLogin(),
            decoration: _inputDecoration(
              label: 'Password',
              hint: 'Enter your password',
              icon: Icons.lock_outline_rounded,
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _obscureLoginPassword = !_obscureLoginPassword;
                  });
                },
                tooltip: _obscureLoginPassword ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscureLoginPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            key: const ValueKey<String>('login_submit_button'),
            onPressed: _isSubmitting ? null : _submitLogin,
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _buildRegistrationForm() {
    return Form(
      key: _registerFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EcoGlassSurface(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            borderRadius: AppRadii.md,
            tintColor: AppColors.mintGlow,
            borderColor: AppColors.softMintBorder,
            child: const Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 16,
                  color: AppColors.primaryGreen,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Public registration creates a Citizen account. Authority and Collection Team roles are assigned only by administrators.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.deepForest,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const ValueKey<String>('register_name_field'),
            controller: _regNameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            enabled: !_isSubmitting,
            validator: AuthValidators.validateFullName,
            decoration: _inputDecoration(
              label: 'Full name',
              hint: 'Enter your full name',
              icon: Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey<String>('register_email_field'),
            controller: _regEmailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            enabled: !_isSubmitting,
            validator: AuthValidators.validateEmail,
            decoration: _inputDecoration(
              label: 'Email address',
              hint: 'you@example.com',
              icon: Icons.email_outlined,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey<String>('register_phone_field'),
            controller: _regPhoneController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            enabled: !_isSubmitting,
            validator: AuthValidators.validateOptionalPhone,
            decoration: _inputDecoration(
              label: 'Mobile number (optional)',
              hint: '+91 98765 43210',
              icon: Icons.phone_outlined,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey<String>('register_password_field'),
            controller: _regPasswordController,
            obscureText: _obscureRegPassword,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            enabled: !_isSubmitting,
            validator: AuthValidators.validateRegistrationPassword,
            decoration: _inputDecoration(
              label: 'Password',
              hint: '8+ chars with upper, lower & number',
              icon: Icons.lock_outline_rounded,
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _obscureRegPassword = !_obscureRegPassword;
                  });
                },
                tooltip: _obscureRegPassword ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscureRegPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey<String>('register_confirm_field'),
            controller: _regConfirmController,
            obscureText: _obscureConfirmPassword,
            textInputAction: TextInputAction.done,
            enabled: !_isSubmitting,
            validator: (value) => AuthValidators.validateConfirmPassword(
              value,
              _regPasswordController.text,
            ),
            onFieldSubmitted: (_) => _submitRegistration(),
            decoration: _inputDecoration(
              label: 'Confirm password',
              hint: 'Re-enter your password',
              icon: Icons.lock_reset_rounded,
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _obscureConfirmPassword = !_obscureConfirmPassword;
                  });
                },
                tooltip:
                    _obscureConfirmPassword ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            key: const ValueKey<String>('register_submit_button'),
            onPressed: _isSubmitting ? null : _submitRegistration,
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Create Citizen Account'),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: AppColors.primaryGreen),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.scaffoldBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: const BorderSide(color: AppColors.subtleDivider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: const BorderSide(color: AppColors.primaryGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: const BorderSide(color: AppColors.alertCoral),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: const BorderSide(color: AppColors.alertCoral, width: 1.5),
      ),
    );
  }
}

class _AuthModeSwitcher extends StatelessWidget {
  const _AuthModeSwitcher({
    required this.mode,
    required this.onChanged,
  });

  final AuthScreenMode mode;
  final ValueChanged<AuthScreenMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.mintSurface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.softMintBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              label: 'Sign In',
              selected: mode == AuthScreenMode.login,
              onTap: () => onChanged(AuthScreenMode.login),
            ),
          ),
          Expanded(
            child: _ModeTab(
              label: 'Register',
              selected: mode == AuthScreenMode.register,
              onTap: () => onChanged(AuthScreenMode.register),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? AppColors.deepForest : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthFeedbackBanner extends StatelessWidget {
  const _AuthFeedbackBanner({
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final bg = isError ? AppColors.alertCoralBg : AppColors.mintSurface;
    final fg = isError ? AppColors.alertCoral : AppColors.deepForest;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.mark_email_read_outlined,
            size: 18,
            color: fg,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: fg,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
