import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Customer Self-Registration screen (`POST /api/register`).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  List<CityModel> _cities = List.of(NexusMockData.cities);
  String _selectedCity = NexusMockData.cities.first.code;
  String _customerType = 'Individual';
  bool _loadingCities = false;
  bool _submitting = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadCities();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _emailCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCities() async {
    setState(() => _loadingCities = true);
    try {
      final liveCities =
          await NexusScope.read(context).repository.listPublicCities();
      if (!mounted || liveCities.isEmpty) return;
      setState(() {
        _cities = liveCities;
        if (!_cities.any((c) => c.code == _selectedCity)) {
          _selectedCity = _cities.first.code;
        }
      });
    } catch (_) {
      // Keep fallback city list when offline so form stays usable.
    } finally {
      if (mounted) {
        setState(() => _loadingCities = false);
      }
    }
  }

  Future<void> _register() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;

    setState(() => _submitting = true);
    try {
      final session = await NexusScope.read(context).registerCustomer(
        name: name,
        phone: phone,
        address: address,
        cityCode: _selectedCity,
        username: username,
        password: password,
        email: email.isEmpty ? null : email,
        customerType: _customerType,
      );
      if (!mounted) return;
      final code = session.customerCode ?? 'account';
      showNexusToast(context, 'Created $code & signed in');
      context.go('/customer/overview');
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(
        context,
        'Registration failed. Please check your connection.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        backgroundColor: NexusColors.canvas,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(CupertinoIcons.back),
            onPressed: _submitting
                ? null
                : () => context.canPop()
                    ? context.pop()
                    : context.go('/public/home'),
          ),
          title: const NexusBrandLockup(markSize: 28),
          centerTitle: true,
        ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            children: [
              Text('Create Account', style: NexusTextStyles.largeTitle()),
              const SizedBox(height: 4),
              Text(
                'Create your Nexus customer account',
                style: NexusTextStyles.caption(),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text('SUBSCRIBER DETAILS', style: NexusTextStyles.eyebrow()),
              ),
              BentoCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Customer Type', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    NexusSegmentedPill<String>(
                      values: const ['Individual', 'Corporate'],
                      selected: _customerType,
                      accentColor: NexusColors.publicAccent,
                      labelBuilder: (v) => v,
                      onChanged: (v) {
                        if (!_submitting) setState(() => _customerType = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    Text('Full Name', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _nameCtrl,
                      enabled: !_submitting,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(hintText: 'Tran Minh B'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter your full name'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text('Phone Number', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _phoneCtrl,
                      enabled: !_submitting,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(hintText: '+84912345678'),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (trimmed.isEmpty) return 'Enter your phone number';
                        if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(trimmed)) {
                          return 'Enter 7–15 digits (optional leading +)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Service City',
                            style: NexusTextStyles.caption(),
                          ),
                        ),
                        if (_loadingCities)
                          const CupertinoActivityIndicator(radius: 7.5),
                      ],
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedCity,
                      isExpanded: true,
                      icon: const Icon(
                        CupertinoIcons.chevron_up_chevron_down,
                        size: 15,
                        color: NexusColors.textSecondary,
                      ),
                      dropdownColor: NexusColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      items: [
                        for (final city in _cities)
                          DropdownMenuItem(
                            value: city.code,
                            child: Text(
                              '${city.code} · ${city.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _submitting
                          ? null
                          : (val) {
                              if (val != null) setState(() => _selectedCity = val);
                            },
                    ),
                    const SizedBox(height: 12),
                    Text('Installation Address', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _addressCtrl,
                      enabled: !_submitting,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: '28 Nguyen Chi Thanh, Ba Dinh',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter installation address'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text('Email (Optional)', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _emailCtrl,
                      enabled: !_submitting,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'name@example.com',
                      ),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (trimmed.isEmpty) return null;
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(trimmed)) {
                          return 'Enter a valid email address';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text('PORTAL CREDENTIALS', style: NexusTextStyles.eyebrow()),
              ),
              BentoCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Username', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _usernameCtrl,
                      enabled: !_submitting,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: NexusTextStyles.monoCode(fontSize: 14),
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'minhb.nexus',
                        prefixIcon: Icon(CupertinoIcons.person, size: 17),
                      ),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (!RegExp(r'^[a-zA-Z0-9._-]{3,40}$')
                            .hasMatch(trimmed)) {
                          return 'Use 3–40 letters, digits, ., _, or -';
                        }
                        if (RegExp(r'^cus-\d+$', caseSensitive: false)
                            .hasMatch(trimmed)) {
                          return 'Username cannot use cus-000000 format';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Text('Password', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _passwordCtrl,
                      enabled: !_submitting,
                      obscureText: _obscure,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _register(),
                      decoration: InputDecoration(
                        hintText: 'At least 12 characters',
                        prefixIcon: const Icon(CupertinoIcons.lock, size: 17),
                        suffixIcon: IconButton(
                          tooltip: _obscure ? 'Show password' : 'Hide password',
                          icon: Icon(
                            _obscure
                                ? CupertinoIcons.eye
                                : CupertinoIcons.eye_slash,
                            size: 18,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (v) {
                        final raw = v ?? '';
                        if (raw.trim().isEmpty ||
                            raw.length < 12 ||
                            raw.length > 128) {
                          return 'Password must be 12–128 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _passwordCtrl,
                      builder: (context, value, _) {
                        final ok = value.text.trim().isNotEmpty &&
                            value.text.length >= 12 &&
                            value.text.length <= 128;
                        return Row(
                          children: [
                            Icon(
                              ok
                                  ? CupertinoIcons.checkmark_circle_fill
                                  : CupertinoIcons.info_circle,
                              size: 14,
                              color: ok
                                  ? NexusColors.successText
                                  : NexusColors.textTertiary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'At least 12 characters',
                                style: NexusTextStyles.caption(
                                  color: ok
                                      ? NexusColors.successText
                                      : NexusColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              NexusPrimaryButton(
                label: _submitting ? 'Creating Account...' : 'Create Account',
                isLoading: _submitting,
                color: NexusColors.customerAccent,
                onPressed: _submitting ? null : _register,
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: _submitting
                      ? null
                      : () => context.canPop()
                          ? context.pop()
                          : context.go('/auth/login'),
                  child: const Text('Already have an account? Sign In'),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
