part of 'full_app.dart';

enum _OwnerSection {
  overview('Overview', Icons.dashboard_outlined),
  records('Transactions', Icons.receipt_long_outlined),
  staff('Staff', Icons.people_outline),
  rewards('Rewards', Icons.card_giftcard_outlined),
  rules('Points rules', Icons.tune_outlined),
  subscription('Subscription', Icons.event_note_outlined);

  const _OwnerSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _OwnerHome extends StatefulWidget {
  const _OwnerHome({
    required this.api,
    required this.cafes,
    required this.onLogout,
  });

  final ApiClient api;
  final List<_ManagedCafe> cafes;
  final Future<void> Function() onLogout;

  @override
  State<_OwnerHome> createState() => _OwnerHomeState();
}

class _OwnerHomeState extends State<_OwnerHome> {
  late _ManagedCafe selected = widget.cafes.first;
  _OwnerSection section = _OwnerSection.overview;
  bool signingOut = false;

  void _selectSection(_OwnerSection next) {
    if (next == section) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => section = next);
  }

  Future<void> _signOut() async {
    setState(() => signingOut = true);
    await widget.onLogout();
  }

  void _selectCafe(int id) {
    if (selected.id == id) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => selected = widget.cafes.firstWhere((cafe) => cafe.id == id));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final wide = width >= 768;
      final navigation = _navigation(
        context,
        compact: wide && width < 1200,
        drawer: !wide,
      );
      final page = switch (section) {
        _OwnerSection.overview => ManagerWorkspace(
          api: widget.api,
          cafeId: selected.id,
          openSubscription: () => _selectSection(_OwnerSection.subscription),
        ),
        _OwnerSection.staff => _OwnerStaff(
          api: widget.api,
          cafeId: selected.id,
          cafeName: selected.name,
        ),
        _OwnerSection.rewards => ManageRewardsPage(
          repository: HttpRewardRepository.shared(widget.api),
          cafeId: selected.id,
          cafeName: selected.name,
          embedded: true,
        ),
        _OwnerSection.records => _OwnerRecords(
          api: widget.api,
          cafeId: selected.id,
        ),
        _OwnerSection.rules => _OwnerPage(
          children: [
            Text(
              'Points rules',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 16),
            _EarningRule(api: widget.api, cafeId: selected.id),
          ],
        ),
        _OwnerSection.subscription => _OwnerSubscription(
          api: widget.api,
          cafeId: selected.id,
        ),
      };
      return Scaffold(
        drawer: wide
            ? null
            : Drawer(backgroundColor: coffee, child: navigation),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              SizedBox(width: width >= 1200 ? 264 : 208, child: navigation),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: PherkColors.smokedBrown,
                    child: SafeArea(
                      bottom: false,
                      child: SizedBox(
                        height: kToolbarHeight,
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: wide ? 35 : 4,
                            right: 35,
                          ),
                          child: Row(
                            children: [
                              if (!wide) const DrawerButton(),
                              Expanded(
                                child: Text(
                                  selected.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(color: PherkColors.coffeeInk),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: PherkColors.walnut),
                  Expanded(
                    child: KeyedSubtree(
                      key: ValueKey((selected.id, section)),
                      child: AbsorbPointer(absorbing: signingOut, child: page),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _navigation(
    BuildContext context, {
    required bool compact,
    required bool drawer,
  }) {
    Widget group(String name, List<_OwnerSection> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Text(
            name,
            style: const TextStyle(color: PherkColors.gold, fontSize: 12),
          ),
        ),
        for (final item in items)
          ListTile(
            selected: section == item,
            selectedTileColor: PherkColors.roast,
            selectedColor: PherkColors.gold,
            iconColor: Colors.white,
            textColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            minLeadingWidth: 20,
            horizontalTitleGap: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            leading: Icon(item.icon, size: 20),
            title: Text(item.label),
            onTap: signingOut
                ? null
                : () {
                    if (drawer) Navigator.of(context).pop();
                    _selectSection(item);
                  },
          ),
      ],
    );
    return Material(
      color: coffee,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.all(compact ? 12 : 16),
                children: [
                  const Brand(light: true),
                  if (widget.cafes.length > 1) ...[
                    const SizedBox(height: 16),
                    Tooltip(
                      message: 'Switch café',
                      child: PherkDropdown<int>(
                        label: 'Switch café',
                        triggerLabel: 'Switch café',
                        tinted: true,
                        value: selected.id,
                        options: {
                          for (final cafe in widget.cafes) cafe.id: cafe.name,
                        },
                        onChanged: signingOut
                            ? null
                            : (id) {
                                if (drawer) Navigator.of(context).pop();
                                _selectCafe(id);
                              },
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  group('Analytics', [
                    _OwnerSection.overview,
                    _OwnerSection.records,
                  ]),
                  group('Management', [
                    _OwnerSection.staff,
                    _OwnerSection.rewards,
                    _OwnerSection.rules,
                  ]),
                  group('Business', [_OwnerSection.subscription]),
                ],
              ),
            ),
            const Divider(height: 1, color: PherkColors.roast),
            Padding(
              padding: const EdgeInsets.all(12),
              child: ListTile(
                textColor: Colors.white,
                iconColor: Colors.white,
                leading: const Icon(Icons.logout_outlined),
                title: const Text('Sign out'),
                onTap: signingOut
                    ? null
                    : () {
                        if (drawer) Navigator.of(context).pop();
                        _signOut();
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _OwnerResult<T> = ({T? data, Object? error});

Future<_OwnerResult<T>> _readOwnerData<T>(Future<T> Function() load) async {
  try {
    return (data: await load(), error: null);
  } catch (error) {
    // Navigation or session expiry can remove the page before the next build.
    return (data: null, error: error);
  }
}

class _OwnerError extends StatelessWidget {
  const _OwnerError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class _OwnerPage extends StatelessWidget {
  const _OwnerPage({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(35, 14, 35, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class ManagerWorkspace extends StatefulWidget {
  const ManagerWorkspace({
    super.key,
    required this.api,
    required this.cafeId,
    this.openSubscription,
  });

  final ApiClient api;
  final int cafeId;
  final VoidCallback? openSubscription;

  @override
  State<ManagerWorkspace> createState() => _ManagerWorkspaceState();
}

class _ManagerWorkspaceState extends State<ManagerWorkspace> {
  _ReportingPeriod period = const _ReportingPeriod();
  late Future<_OwnerResult<Map<String, dynamic>>> dashboard = _load();
  late Future<_OwnerResult<Map<String, dynamic>>> subscription =
      _loadSubscription();

  Future<_OwnerResult<Map<String, dynamic>>> _loadSubscription() =>
      _readOwnerData(
        () => widget.api.get(
          '/api/v1/cafes/${widget.cafeId}/manage/subscription',
        ),
      );

  Future<_OwnerResult<Map<String, dynamic>>> _load() => _readOwnerData(
    () => widget.api.get(
      '/api/v1/cafes/${widget.cafeId}/dashboard',
      query: period.query,
    ),
  );

  void _refresh() => setState(() {
    dashboard = _load();
    subscription = _loadSubscription();
  });

  void _changePeriod(_ReportingPeriod next) => setState(() {
    period = next;
    dashboard = _load();
  });

  @override
  Widget build(BuildContext context) => _OwnerPage(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Loyalty overview',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (widget.openSubscription != null)
        FutureBuilder(
          future: subscription,
          builder: (context, snapshot) {
            final plan = snapshot.data?.data?['subscription'];
            if (plan is! Map) return const SizedBox.shrink();
            final label = switch (plan['status']) {
              'ACTIVE' => 'Active plan',
              'EXPIRED' => 'Plan expired',
              _ => 'Preparation mode',
            };
            return Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: widget.openSubscription,
                icon: const Icon(Icons.event_note_outlined, size: 18),
                label: Text(label),
              ),
            );
          },
        ),
      const SizedBox(height: 8),
      _ReportPeriodPicker(period: period, onChanged: _changePeriod),
      const SizedBox(height: 12),
      FutureBuilder(
        future: dashboard,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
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
          final data = result.data!;
          final metrics = data['metrics'] as Map<String, dynamic>;
          final values = <(String, Object?)>[
            ('Total members (lifetime)', metrics['totalMembers']),
            ('Recorded purchases', metrics['recordedPurchases']),
            (
              'Recorded purchase value',
              switch (metrics['totalPurchaseCents']) {
                final int cents => _usd(cents),
                _ => 'Unavailable',
              },
            ),
            ('Points issued', metrics['totalPointsIssued']),
            (
              'Points redeemed',
              metrics['totalPointsRedeemed'] ?? 'Unavailable',
            ),
            ('Rewards redeemed', metrics['confirmedRedemptions']),
          ];
          const colors = [
            PherkColors.smokedBrown,
            PherkColors.mocha,
            PherkColors.walnut,
            PherkColors.umber,
            PherkColors.mocha,
            PherkColors.smokedBrown,
          ];
          return LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 880
                  ? 6
                  : constraints.maxWidth >= 500
                  ? 3
                  : constraints.maxWidth >= 250
                  ? 2
                  : 1;
              if (columns == 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < values.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      MetricCard(values[i].$1, values[i].$2, color: colors[i]),
                    ],
                  ],
                );
              }
              return Column(
                children: [
                  for (var row = 0; row < values.length; row += columns) ...[
                    if (row > 0) const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var col = 0; col < columns; col++) ...[
                            if (col > 0) const SizedBox(width: 12),
                            Expanded(
                              child: row + col < values.length
                                  ? MetricCard(
                                      values[row + col].$1,
                                      values[row + col].$2,
                                      color: colors[row + col],
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          );
        },
      ),
      const SizedBox(height: 18),
      FutureBuilder(
        future: dashboard,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done ||
              snapshot.data?.data == null) {
            return const SizedBox.shrink();
          }
          return _DashboardCharts(
            key: ObjectKey(dashboard),
            rawSeries: snapshot.data!.data!['timeSeries'],
          );
        },
      ),
      const SizedBox(height: 20),
      Text('Recent activity', style: Theme.of(context).textTheme.titleLarge),
      FutureBuilder(
        future: dashboard,
        builder: (context, snapshot) {
          final data = snapshot.data?.data;
          if (snapshot.connectionState != ConnectionState.done ||
              data == null) {
            return const SizedBox.shrink();
          }
          final activity = data['recentActivity'] as List;
          if (activity.isEmpty) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No loyalty activity yet.'),
            );
          }
          return Column(
            children: [
              for (final entry in activity)
                Card(
                  margin: const EdgeInsets.only(top: 8),
                  color: PherkColors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.grey.shade700),
                  ),
                  child: ListTile(
                    title: Text(switch (entry['type']) {
                      'redemption' => "Redemption · ${entry['description']}",
                      'purchase' =>
                        "Purchase · ${_usd(entry['amountCents'] as int)}",
                      _ => entry['description'] as String,
                    }),
                    subtitleTextStyle: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: PherkColors.stone),
                    subtitle: Text(
                      "${entry['memberId']} · ${_reportTime(context, entry['createdAt'] as String)}",
                    ),
                    trailing: Text(
                      '${(entry['delta'] as int) > 0 ? '+' : ''}${entry['delta']} pts',
                      style: const TextStyle(color: PherkColors.espresso),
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

class _EarningRule extends StatefulWidget {
  const _EarningRule({required this.api, required this.cafeId});

  final ApiClient api;
  final int cafeId;

  @override
  State<_EarningRule> createState() => _EarningRuleState();
}

class _EarningRuleState extends State<_EarningRule> {
  final form = GlobalKey<FormState>();
  final rate = TextEditingController();
  String mode = 'FLOOR';
  bool loading = true;
  bool saving = false;
  String? error;

  String get _path => '/api/v1/cafes/${widget.cafeId}/earning-rule';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    rate.dispose();
    super.dispose();
  }

  void _applyRule(Map<String, dynamic> response) {
    final rule = response['earningRule'] as Map<String, dynamic>;
    rate.text = '${rule['pointsPerDollar']}';
    mode = rule['roundingMode'] as String;
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final response = await widget.api.get(_path);
      if (mounted) _applyRule(response);
    } catch (failure) {
      if (mounted) {
        error = apiErrorMessage(
          failure,
          fallback: 'Could not load the earning rule.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final response = await widget.api.put(_path, {
        'pointsPerDollar': int.parse(rate.text.trim()),
        'roundingMode': mode,
      });
      if (!mounted) return;
      _applyRule(response);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Earning rule saved.')));
    } catch (failure) {
      if (mounted) {
        error = apiErrorMessage(
          failure,
          fallback: 'Could not save the earning rule.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Earning rule',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Refresh earning rule',
                onPressed: loading || saving ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Each purchase earns points using its USD amount and this rate. Choose how to round fractional points.',
          ),
          const SizedBox(height: 16),
          if (loading)
            const Center(child: CircularProgressIndicator())
          else if (error != null && rate.text.isEmpty) ...[
            _OwnerError(error!),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _load,
                child: const Text('Retry earning rule'),
              ),
            ),
          ] else
            Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: 230,
                        child: TextFormField(
                          key: const Key('earning-rate-field'),
                          controller: rate,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Points per dollar',
                          ),
                          validator: (value) {
                            final input = value?.trim() ?? '';
                            final parsed = int.tryParse(input);
                            return !RegExp(r'^\d+$').hasMatch(input) ||
                                    parsed == null ||
                                    parsed < 1 ||
                                    parsed > 1000000
                                ? 'Enter a whole number from 1 to 1,000,000.'
                                : null;
                          },
                        ),
                      ),
                      SizedBox(
                        width: 230,
                        child: PherkDropdown<String>(
                          key: const Key('earning-rounding-field'),
                          label: 'Rounding mode',
                          value: mode,
                          options: const {
                            'FLOOR': 'FLOOR',
                            'HALF_UP': 'HALF_UP',
                          },
                          onChanged: saving
                              ? null
                              : (value) => setState(() => mode = value),
                        ),
                      ),
                      FilledButton(
                        onPressed: saving ? null : _save,
                        child: Text(saving ? 'Saving…' : 'Save rule'),
                      ),
                    ],
                  ),
                  if (error case final message?)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: _OwnerError(message),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
