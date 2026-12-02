part of 'full_app.dart';

class _AuthPage extends StatefulWidget {
  const _AuthPage({
    required this.api,
    required this.onSignedIn,
    this.initialNotice,
  });

  final ApiClient api;
  final void Function(List<_ManagedCafe>, String?) onSignedIn;
  final String? initialNotice;

  @override
  State<_AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<_AuthPage> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final ownerName = TextEditingController();
  final cafeName = TextEditingController();
  final location = TextEditingController();
  final description = TextEditingController();
  bool registering = false;
  bool cafeCreated = false;
  bool busy = false;
  bool hidePassword = true;
  String? error;
  String? notice;
  Map<String, String> fields = const {};

  @override
  void initState() {
    super.initState();
    notice = widget.initialNotice;
  }

  @override
  void dispose() {
    for (final controller in [
      email,
      password,
      ownerName,
      cafeName,
      location,
      description,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _toggleMode() {
    password.clear();
    setState(() {
      registering = !registering;
      cafeCreated = false;
      error = null;
      notice = null;
      fields = const {};
    });
  }

  Future<void> _submit() async {
    if (busy || !form.currentState!.validate()) return;
    final credentials = {
      'email': email.text.trim().toLowerCase(),
      'password': password.text,
    };
    setState(() {
      busy = true;
      error = null;
      fields = const {};
    });
    try {
      if (registering) {
        await widget.api.post('/api/v1/cafes', {
          'owner': {
            if (ownerName.text.trim().isNotEmpty)
              'name': ownerName.text.trim(),
            ...credentials,
          },
          'cafe': {
            'name': cafeName.text.trim(),
            if (location.text.trim().isNotEmpty)
              'location': location.text.trim(),
            if (description.text.trim().isNotEmpty)
              'description': description.text.trim(),
          },
        });
        if (!mounted) return;
        password.clear();
        setState(() {
          registering = false;
          cafeCreated = true;
          email.text = credentials['email']!;
          notice = 'Café registered. Sign in to open your workspace.';
        });
      }
      await _signIn(credentials);
    } catch (failure) {
      if (!mounted) return;
      final apiError = failure is ApiError ? failure : null;
      setState(() {
        fields = apiError?.fields ?? const {};
        error = apiErrorMessage(
          failure,
          fallback: 'Could not complete this request. Try again.',
        );
        if (registering && apiError?.code == 'DUPLICATE_EMAIL') {
          fields = {
            ...fields,
            'owner.email': 'This email already has an account. Use another email or sign in.',
          };
          error = null;
        }
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _signIn(Map<String, String> credentials) async {
    final response = await widget.api.post('/api/v1/sessions', credentials);
    if (!mounted) return;
    final user = response['user'] as Map<String, dynamic>;
    final roles = (user['roles'] as List).cast<Map<String, dynamic>>();
    final cafes = [
      for (final role in roles)
        if (role['role'] == 'manager')
          (id: role['cafeId'] as int, name: role['cafeName'] as String),
    ];
    widget.api.token = response['token'] as String;
    if (cafes.isEmpty) {
      try {
        await widget.api.delete('/api/v1/sessions/current');
      } on ApiError {
        // The session is discarded locally even when revocation is unavailable.
      } finally {
        widget.api.token = null;
      }
      throw const ApiError('This account has no café manager access.');
    }
    if (mounted) {
      widget.onSignedIn(
        cafes,
        cafeCreated ? 'Café registered successfully.' : null,
      );
    }
  }

  Widget _field(
    String label,
    String key,
    TextEditingController controller, {
    String? Function(String?)? validate,
    TextInputType? keyboard,
    bool secret = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AuthField(
      label,
      dense: true,
      child: TextFormField(
        key: ValueKey(key),
        controller: controller,
        validator: validate,
        keyboardType: keyboard,
        obscureText: secret && hidePassword,
        maxLines: lines,
        enabled: !busy,
        onFieldSubmitted: secret && !registering ? (_) => _submit() : null,
        onChanged: (_) {
          if (fields.containsKey(key)) {
            setState(() => fields = {...fields}..remove(key));
          }
        },
        decoration: InputDecoration(
          constraints: AuthField.inputConstraints,
          suffixIcon: secret
              ? IconButton(
                  tooltip: hidePassword ? 'Show password' : 'Hide password',
                  onPressed: busy
                      ? null
                      : () => setState(() => hidePassword = !hidePassword),
                  icon: Icon(
                    hidePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                )
              : null,
          errorText: fields[key],
          errorMaxLines: 3,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: PherkColors.white,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: CoffeeInk(
              child: Card(
                margin: EdgeInsets.zero,
                color: PherkColors.mocha,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Brand(light: true),
                        const SizedBox(height: 16),
                        Text(
                          registering ? 'Register your café' : 'Welcome back',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(color: PherkColors.coffeeInk),
                        ),
                        const SizedBox(height: 12),
                        if (notice case final message?) ...[
                          Semantics(liveRegion: true, child: Text(message)),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          registering
                              ? 'Set up your owner account and loyalty program.'
                              : 'Sign in to manage your café.',
                        ),
                        const SizedBox(height: 16),
                        if (registering) ...[
                          _field(
                            'Owner name (optional)',
                            'owner.name',
                            ownerName,
                            validate: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (trimmed.isEmpty) return null;
                              return validateAccountName(trimmed);
                            },
                          ),
                        ],
                        _field(
                          'Email',
                          'owner.email',
                          email,
                          validate: validateAccountEmail,
                          keyboard: TextInputType.emailAddress,
                        ),
                        _field(
                          'Password',
                          'owner.password',
                          password,
                          validate: registering
                              ? validateAccountPassword
                              : (value) => value?.isNotEmpty == true
                                    ? null
                                    : 'Enter your password.',
                          secret: true,
                        ),
                        if (registering) ...[
                          _field(
                            'Café name',
                            'cafe.name',
                            cafeName,
                            validate: (value) {
                              final length = value?.trim().length ?? 0;
                              return length < 1 || length > 120
                                  ? 'Enter a café name of up to 120 characters.'
                                  : null;
                            },
                          ),
                          _field(
                            'Location (optional)',
                            'cafe.location',
                            location,
                            validate: (value) =>
                                (value?.trim().length ?? 0) > 254
                                ? 'Use up to 254 characters.'
                                : null,
                          ),
                          _field(
                            'Description (optional)',
                            'cafe.description',
                            description,
                            lines: 3,
                            validate: (value) =>
                                (value?.trim().length ?? 0) > 2000
                                ? 'Use up to 2,000 characters.'
                                : null,
                          ),
                        ],
                        if (error case final message?) ...[
                          _OwnerError(message),
                          const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 8),
                        FilledButton(
                          key: const Key('owner-auth-submit'),
                          onPressed: busy ? null : _submit,
                          child: Text(
                            busy
                                ? 'Please wait…'
                                : registering
                                ? 'Create café'
                                : 'Sign in',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: busy ? null : _toggleMode,
                          child: Text(
                            registering ? 'Back to sign in' : 'Register a café',
                          ),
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
