part of 'full_app.dart';

const _phnomPenhOffset = Duration(hours: 7);

String _usd(int cents) =>
    '\$${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

String _reportDate(DateTime day) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).toIso8601String().substring(0, 10);

String _reportTime(BuildContext context, String timestamp) {
  final local = DateTime.parse(timestamp).toUtc().add(_phnomPenhOffset);
  final labels = MaterialLocalizations.of(context);
  return '${labels.formatCompactDate(local)}, '
      '${labels.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

enum _ReportPreset {
  all('All time'),
  today('Today'),
  week('Last 7 days'),
  month('Last 30 days'),
  custom('Custom range');

  const _ReportPreset(this.label);
  final String label;
}

class _ReportingPeriod {
  const _ReportingPeriod({this.preset = _ReportPreset.all, this.range});

  final _ReportPreset preset;
  final DateTimeRange? range;

  Map<String, String> get query => {
    if (range case final days?) ...{
      'startDate': _reportDate(days.start),
      'endDate': _reportDate(days.end),
    },
  };
}

class _ReportPeriodPicker extends StatelessWidget {
  const _ReportPeriodPicker({required this.period, required this.onChanged});

  final _ReportingPeriod period;
  final ValueChanged<_ReportingPeriod> onChanged;

  Future<void> _select(BuildContext context, _ReportPreset? preset) async {
    if (preset == null) return;
    final now = DateTime.now().toUtc().add(_phnomPenhOffset);
    final today = DateTime.utc(now.year, now.month, now.day);
    final range = switch (preset) {
      _ReportPreset.all => null,
      _ReportPreset.today => DateTimeRange(start: today, end: today),
      _ReportPreset.week => DateTimeRange(
        start: today.subtract(const Duration(days: 6)),
        end: today,
      ),
      _ReportPreset.month => DateTimeRange(
        start: today.subtract(const Duration(days: 29)),
        end: today,
      ),
      _ReportPreset.custom => await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year + 1, 12, 31),
        currentDate: today,
        initialDateRange: period.range,
      ),
    };
    if (!context.mounted || (preset == _ReportPreset.custom && range == null)) {
      return;
    }
    onChanged(_ReportingPeriod(preset: preset, range: range));
  }

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 6,
    children: [
      SizedBox(
        width: 200,
        child: PherkDropdown<_ReportPreset>(
          key: const Key('reporting-period'),
          label: 'Reporting period',
          value: period.preset,
          options: {
            for (final preset in _ReportPreset.values) preset: preset.label,
          },
          onChanged: (preset) => _select(context, preset),
        ),
      ),
      Text(switch (period.range) {
        final range? =>
          '${_reportDate(range.start)} – ${_reportDate(range.end)} · Phnom Penh time',
        null => 'Phnom Penh time',
      }),
    ],
  );
}

class _OwnerRecords extends StatefulWidget {
  const _OwnerRecords({required this.api, required this.cafeId});

  final ApiClient api;
  final int cafeId;

  @override
  State<_OwnerRecords> createState() => _OwnerRecordsState();
}

class _OwnerRecordsState extends State<_OwnerRecords> {
  bool purchases = true;
  _ReportingPeriod period = const _ReportingPeriod();
  final cursors = <String?>[null];
  late Future<_OwnerResult<Map<String, dynamic>>> records = _load();

  Future<_OwnerResult<Map<String, dynamic>>> _load() => _readOwnerData(
    () => widget.api.get(
      '/api/v1/cafes/${widget.cafeId}/manage/${purchases ? 'purchases' : 'redemptions'}',
      query: {...period.query, 'cursor': ?cursors.last},
    ),
  );

  void _reset() {
    cursors
      ..clear()
      ..add(null);
    records = _load();
  }

  @override
  Widget build(BuildContext context) => _OwnerPage(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Transaction records',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          IconButton(
            tooltip: 'Refresh records',
            onPressed: () => setState(_reset),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final option in [true, false])
            ChoiceChip(
              label: Text(option ? 'Purchases' : 'Redemptions'),
              selected: purchases == option,
              onSelected: (_) {
                if (purchases == option) return;
                setState(() {
                  purchases = option;
                  _reset();
                });
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
      _ReportPeriodPicker(
        period: period,
        onChanged: (next) => setState(() {
          period = next;
          _reset();
        }),
      ),
      const SizedBox(height: 12),
      FutureBuilder(
        future: records,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final result = snapshot.data!;
          if (result.error != null) {
            return ErrorState(
              error: result.error,
              retry: () => setState(() {
                records = _load();
              }),
            );
          }
          final data = result.data!;
          final items = (data['records'] as List).cast<Map<String, dynamic>>();
          final next = data['nextCursor'] as String?;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (items.isEmpty)
                Text(
                  purchases
                      ? 'No purchases in this period.'
                      : 'No redemptions in this period.',
                ),
              for (final item in items)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          purchases
                              ? "Purchase #${item['id']} · ${item['receiptReference']}"
                              : "Redemption #${item['id']} · ${item['rewardName']}",
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          purchases
                              ? "${_usd(item['amountCents'] as int)} · +${item['awardedPoints']} points"
                              : "${item['pointsSpent']} points deducted",
                        ),
                        if (purchases)
                          Text(
                            "${item['pointsPerDollar']} pts/USD · ${item['roundingMode']}",
                          ),
                        Text("Member ${item['memberId']}"),
                        Text(
                          "Staff ${item['staffName']} (#${item['staffAccountId']})",
                        ),
                        Text(
                          _reportTime(
                            context,
                            (item['createdAt'] ?? item['confirmedAt'])
                                as String,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (cursors.length > 1 || next != null)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: cursors.length == 1
                          ? null
                          : () => setState(() {
                              cursors.removeLast();
                              records = _load();
                            }),
                      child: const Text('Previous'),
                    ),
                    Text('Page ${cursors.length}'),
                    OutlinedButton(
                      onPressed: next == null
                          ? null
                          : () => setState(() {
                              cursors.add(next);
                              records = _load();
                            }),
                      child: const Text('Next'),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _OwnerSubscription extends StatefulWidget {
  const _OwnerSubscription({required this.api, required this.cafeId});

  final ApiClient api;
  final int cafeId;

  @override
  State<_OwnerSubscription> createState() => _OwnerSubscriptionState();
}

class _OwnerSubscriptionState extends State<_OwnerSubscription> {
  String get _path => '/api/v1/cafes/${widget.cafeId}/manage/subscription';
  late Future<_OwnerResult<Map<String, dynamic>>> subscription = _load();
  bool activating = false;
  String? error;

  Future<_OwnerResult<Map<String, dynamic>>> _load() =>
      _readOwnerData(() => widget.api.get(_path));

  void _refresh() => setState(() {
    error = null;
    subscription = _load();
  });

  Future<void> _activate() async {
    setState(() {
      error = null;
      activating = true;
    });
    final result = await _readOwnerData(() => widget.api.post(_path));
    if (!mounted) return;
    setState(() {
      activating = false;
      if (result.error != null) {
        error = apiErrorMessage(
          result.error,
          fallback: 'Activation failed. Try again.',
        );
      } else {
        subscription = Future.value(result);
      }
    });
  }

  @override
  Widget build(BuildContext context) => _OwnerPage(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Subscription',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          IconButton(
            tooltip: 'Refresh subscription',
            onPressed: activating ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      const Text(
        'Simulated billing for this academic demo. No payment is collected.',
      ),
      const SizedBox(height: 12),
      FutureBuilder(
        future: subscription,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final result = snapshot.data!;
          if (result.error != null) {
            return ErrorState(error: result.error, retry: _refresh);
          }
          final plan = result.data!['subscription'] as Map<String, dynamic>;
          final status = plan['status'];
          final label = switch (status) {
            'ACTIVE' => 'Active',
            'EXPIRED' => 'Expired',
            _ => 'Not activated',
          };
          return Card(
            color: PherkColors.espresso,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white, height: 1.5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan['planName'] as String,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(color: PherkColors.gold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "${plan['currency']} ${_usd(plan['monthlyPriceCents'] as int)} per month",
                    ),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      style: const TextStyle(
                        color: PherkColors.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(switch (status) {
                      'ACTIVE' => 'Your café is publicly available. Eligible staff can use the counter.',
                      'EXPIRED' => 'Your café is temporarily unavailable for loyalty activity. You can still manage it and view historical records.',
                      _ => 'Your café is in preparation mode. You can configure staff, rewards and earning rules. Starting the demo subscription opens the café to customers and staff.',
                    }),
                    if (plan['startedAt'] case final String started)
                      Text('Started ${_reportTime(context, started)}'),
                    if (plan['renewsAt'] case final String renews)
                      Text(
                        '${status == 'EXPIRED' ? 'Expired' : 'Renewal due'} ${_reportTime(context, renews)}',
                      ),
                    if (status == 'NOT_ACTIVATED') ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: activating ? null : _activate,
                        style: FilledButton.styleFrom(
                          backgroundColor: PherkColors.gold,
                          foregroundColor: PherkColors.espresso,
                        ),
                        child: Text(
                          activating
                              ? 'Activating…'
                              : 'Start Demo Subscription',
                        ),
                      ),
                    ],
                    if (error case final message?) _OwnerError(message),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ],
  );
}
