part of 'full_app.dart';

class _StaffAssignment {
  const _StaffAssignment(this.accountId, this.name, this.email, this.active);

  factory _StaffAssignment.fromJson(Map<String, dynamic> data) =>
      _StaffAssignment(
        data['accountId'] as int,
        data['name'] as String,
        data['email'] as String,
        data['isActive'] as bool,
      );

  final int accountId;
  final String name;
  final String email;
  final bool active;
}

class _OwnerStaff extends StatefulWidget {
  const _OwnerStaff({
    required this.api,
    required this.cafeId,
    required this.cafeName,
  });

  final ApiClient api;
  final int cafeId;
  final String cafeName;

  @override
  State<_OwnerStaff> createState() => _OwnerStaffState();
}

class _OwnerStaffState extends State<_OwnerStaff> {
  late Future<_OwnerResult<List<_StaffAssignment>>> staff = _load();
  bool creating = false;
  bool deactivating = false;

  String get _path => '/api/v1/cafes/${widget.cafeId}/manage/staff';

  Future<_OwnerResult<List<_StaffAssignment>>> _load() =>
      _readOwnerData(() async {
        final response = await widget.api.get(_path);
        return (response['staff'] as List)
            .cast<Map<String, dynamic>>()
            .map(_StaffAssignment.fromJson)
            .toList();
      });

  void _refresh() => setState(() {
    staff = _load();
  });

  void _notify(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  void _created() {
    setState(() {
      creating = false;
      staff = _load();
    });
    _notify('Staff account created.');
  }

  Future<void> _deactivate(_StaffAssignment assignment) async {
    if (deactivating) return;
    setState(() => deactivating = true);
    try {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Deactivate staff access?'),
          content: Text(
            '${assignment.name} will lose staff access to ${widget.cafeName}. Past transactions will be kept.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm-staff-deactivation'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Deactivate access'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      await widget.api.delete('$_path/${assignment.accountId}');
      if (!mounted) return;
      _refresh();
      _notify('Staff access deactivated.');
    } catch (error) {
      if (!mounted) return;
      if (error is ApiError && error.status == 404) _refresh();
      _notify(
        apiErrorMessage(
          error,
          fallback: 'Could not deactivate this staff assignment.',
        ),
      );
    } finally {
      if (mounted) setState(() => deactivating = false);
    }
  }

  @override
  Widget build(BuildContext context) => _OwnerPage(
    children: [
      Text(
        'Staff management',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 12),
      FutureBuilder(
        future: staff,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState != ConnectionState.done;
          if (loading) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            );
          }
          final result = snapshot.data!;
          if (result.error != null) {
            return ErrorState(error: result.error, retry: _refresh);
          }
          final assignments = result.data!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!creating)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: deactivating
                          ? null
                          : () => setState(() => creating = true),
                      icon: const Icon(Icons.person_add_outlined),
                      label: const Text('Add staff'),
                    ),
                    TextButton.icon(
                      onPressed: deactivating ? null : _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Refresh staff'),
                    ),
                  ],
                ),
              if (creating)
                _CreateStaffForm(
                  api: widget.api,
                  path: _path,
                  onCreated: _created,
                  onCancel: () => setState(() => creating = false),
                ),
              const SizedBox(height: 12),
              if (assignments.isEmpty)
                const EmptyState(
                  title: 'No staff yet',
                  message: 'Add a staff account for this café.',
                )
              else
                for (final assignment in assignments)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            assignment.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(assignment.email),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Chip(
                                label: Text(
                                  assignment.active
                                      ? 'Staff · Active'
                                      : 'Staff · Inactive',
                                ),
                              ),
                              if (assignment.active)
                                TextButton(
                                  key: ValueKey(
                                    'deactivate-staff-${assignment.accountId}',
                                  ),
                                  onPressed: creating || deactivating
                                      ? null
                                      : () => _deactivate(assignment),
                                  child: const Text('Deactivate'),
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
    ],
  );
}

class _CreateStaffForm extends StatefulWidget {
  const _CreateStaffForm({
    required this.api,
    required this.path,
    required this.onCreated,
    required this.onCancel,
  });

  final ApiClient api;
  final String path;
  final VoidCallback onCreated;
  final VoidCallback onCancel;

  @override
  State<_CreateStaffForm> createState() => _CreateStaffFormState();
}

class _CreateStaffFormState extends State<_CreateStaffForm> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool saving = false;
  String? error;
  Map<String, String> fields = const {};

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
      fields = const {};
    });
    try {
      await widget.api.post(widget.path, {
        'name': name.text.trim(),
        'email': email.text.trim().toLowerCase(),
        'password': password.text,
      });
      if (mounted) {
        password.clear();
        widget.onCreated();
      }
    } catch (failure) {
      if (!mounted) return;
      final apiError = failure is ApiError ? failure : null;
      setState(() {
        fields = apiError?.fields ?? const {};
        if (apiError?.code == 'DUPLICATE_EMAIL') {
          fields = {
            ...fields,
            'email': 'This email already has an account. Enter a new email.',
          };
        } else if (fields.isEmpty) {
          error = apiErrorMessage(
            failure,
            fallback: 'Could not create the staff account.',
          );
        }
      });
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _field(
    String key,
    String label,
    TextEditingController controller,
    String? Function(String?) validator,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: ValueKey('staff-$key'),
      controller: controller,
      enabled: !saving,
      obscureText: key == 'password',
      keyboardType: key == 'email' ? TextInputType.emailAddress : null,
      validator: validator,
      onChanged: (_) {
        if (fields.containsKey(key)) {
          setState(() => fields = {...fields}..remove(key));
        }
      },
      decoration: InputDecoration(
        labelText: label,
        errorText: fields[key],
        errorMaxLines: 3,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'New staff account',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _field('name', 'Staff name', name, validateAccountName),
            _field('email', 'Staff email', email, validateAccountEmail),
            _field(
              'password',
              'Staff password',
              password,
              validateAccountPassword,
            ),
            if (error case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _OwnerError(message),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: saving ? null : _submit,
                  child: Text(saving ? 'Creating…' : 'Create staff account'),
                ),
                TextButton(
                  onPressed: saving ? null : widget.onCancel,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
