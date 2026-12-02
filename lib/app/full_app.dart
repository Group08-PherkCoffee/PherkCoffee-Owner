import 'dart:async';
import 'dart:math';

import 'package:fl_chart/fl_chart.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'design.dart';
import '../core/account_validation.dart';
import '../core/api_client.dart';
import '../purchases/data/purchase_repository.dart';
import '../purchases/presentation/purchase_entry_form.dart';
import '../rewards/data/reward_repository.dart';
import '../rewards/presentation/manage_rewards_page.dart';

part 'owner_auth.dart';
part 'owner_workspace.dart';
part 'owner_staff.dart';
part 'owner_reporting.dart';
part 'owner_charts.dart';

const coffee = PherkColors.espresso;
const rust = PherkColors.caramel;
const cream = PherkColors.white;
const paper = PherkColors.white;
const green = PherkColors.success;

class PherkCoffeeApplication extends StatefulWidget {
  const PherkCoffeeApplication({super.key, required this.api});
  final ApiClient api;

  @override
  State<PherkCoffeeApplication> createState() => _PherkCoffeeApplicationState();
}

typedef _ManagedCafe = ({int id, String name});

class _PherkCoffeeApplicationState extends State<PherkCoffeeApplication> {
  ApiClient get api => widget.api;
  final navigator = GlobalKey<NavigatorState>();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  List<_ManagedCafe> cafes = const [];
  String? authNotice;

  @override
  void initState() {
    super.initState();
    api.onSessionExpired = _expireSession;
  }

  @override
  void dispose() {
    api.onSessionExpired = null;
    super.dispose();
  }

  void _expireSession() {
    if (mounted && cafes.isNotEmpty) {
      _clearWorkspace('Your session ended. Sign in again.');
    }
  }

  void _clearWorkspace(String? notice) {
    navigator.currentState?.popUntil((route) => route.isFirst);
    messenger.currentState?.clearSnackBars();
    setState(() {
      cafes = const [];
      authNotice = notice;
    });
  }

  Future<void> _signOut() async {
    final session = api.token;
    String? notice;
    try {
      await api.delete('/api/v1/sessions/current');
    } on ApiError catch (error) {
      if (error.status != 401) {
        notice =
            'Signed out on this device. The server could not confirm sign-out.';
      }
    } finally {
      if (api.token == session || api.token == null) {
        api.token = null;
        if (mounted) _clearWorkspace(notice);
      }
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'PherkCoffee',
    navigatorKey: navigator,
    scaffoldMessengerKey: messenger,
    theme: pherkTheme(),
    themeMode: ThemeMode.light,
    home: cafes.isEmpty
        ? _AuthPage(
            api: api,
            initialNotice: authNotice,
            onSignedIn: (value, notice) {
              setState(() {
                cafes = value;
                authNotice = null;
              });
              if (notice != null) {
                messenger.currentState?.showSnackBar(
                  SnackBar(content: Text(notice)),
                );
              }
            },
          )
        : _OwnerHome(api: api, cafes: cafes, onLogout: _signOut),
  );
}

class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key, required this.api});
  final ApiClient api;
  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: tab == 0
          ? CafeList(api: widget.api)
          : ActivityPage(api: widget.api),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (value) => setState(() => tab = value),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Cafes',
        ),
        NavigationDestination(
          icon: Icon(Icons.schedule_outlined),
          selectedIcon: Icon(Icons.schedule),
          label: 'Activity',
        ),
      ],
    ),
  );
}

class CafeList extends StatefulWidget {
  const CafeList({super.key, required this.api});
  final ApiClient api;
  @override
  State<CafeList> createState() => _CafeListState();
}

class _CafeListState extends State<CafeList> {
  late Future<List<dynamic>> future = load();
  Future<List<dynamic>> load() async =>
      (await widget.api.get('/api/v1/cafes'))['cafes'] as List<dynamic>;
  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {
      setState(() => future = load());
      await future;
    },
    child: FutureBuilder<List<dynamic>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ErrorState(
            error: snapshot.error,
            retry: () => setState(() => future = load()),
          );
        }
        final cafes = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
          children: [
            const Brand(),
            const SizedBox(height: 42),
            const Text(
              'THE NEIGHBORHOOD COFFEE CLUB',
              style: TextStyle(
                color: rust,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            Text(
              'Find your next cup',
              style: Theme.of(context).textTheme.displaySmall,
            ),
            const Text('Your cafes, points, and rewards in one place.'),
            const SizedBox(height: 32),
            Text('My Cafes', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            ...cafes
                .where((c) => c['isMember'] == true)
                .map(
                  (c) => CafeCard(
                    cafe: c as Map<String, dynamic>,
                    onTap: () => openCafe(context, c, true),
                  ),
                ),
            const SizedBox(height: 24),
            Text(
              'Discover Cafes',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            ...cafes
                .where((c) => c['isMember'] != true)
                .map(
                  (c) => CafeCard(
                    cafe: c as Map<String, dynamic>,
                    onTap: () => openCafe(context, c, false),
                  ),
                ),
            if (cafes.isEmpty)
              const EmptyState(
                title: 'No cafes yet',
                message: 'Participating cafes will appear here.',
              ),
          ],
        );
      },
    ),
  );

  Future<void> openCafe(
    BuildContext context,
    Map<String, dynamic> cafe,
    bool member,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CafeDetail(api: widget.api, cafeId: cafe['id'] as int),
      ),
    );
    setState(() => future = load());
  }
}

class CafeCard extends StatelessWidget {
  const CafeCard({super.key, required this.cafe, required this.onTap});
  final Map<String, dynamic> cafe;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: ListTile(
      contentPadding: const EdgeInsets.all(14),
      onTap: onTap,
      leading: Container(
        width: 62,
        height: 62,
        decoration: BoxDecoration(
          color: const Color(0xFFF1DDC4),
          borderRadius: BorderRadius.circular(15),
        ),
        child: const Icon(Icons.coffee, size: 32, color: rust),
      ),
      title: Text(
        cafe['name'] as String,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
      ),
      subtitle: Text(
        cafe['isMember'] == true
            ? '${cafe['location']}\n${cafe['pointsBalance']} points'
            : '${cafe['location']}\nExplore membership',
      ),
      trailing: const Icon(Icons.chevron_right),
    ),
  );
}

class CafeDetail extends StatefulWidget {
  const CafeDetail({super.key, required this.api, required this.cafeId});
  final ApiClient api;
  final int cafeId;
  @override
  State<CafeDetail> createState() => _CafeDetailState();
}

class _CafeDetailState extends State<CafeDetail> {
  late Future<(Map<String, dynamic>, List<dynamic>)> future = load();
  Future<(Map<String, dynamic>, List<dynamic>)> load() async {
    final cafe =
        (await widget.api.get('/api/v1/cafes/${widget.cafeId}'))['cafe']
            as Map<String, dynamic>;
    final rewards =
        (await widget.api.get(
              '/api/v1/cafes/${widget.cafeId}/rewards',
            ))['rewards']
            as List<dynamic>;
    return (cafe, rewards);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Cafe membership')),
    body: FutureBuilder<(Map<String, dynamic>, List<dynamic>)>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ErrorState(
            error: snapshot.error,
            retry: () => setState(() => future = load()),
          );
        }
        final cafe = snapshot.data!.$1;
        final rewards = snapshot.data!.$2;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Container(
              height: 170,
              decoration: BoxDecoration(
                color: const Color(0xFFE9C7A6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.coffee, size: 90, color: Colors.white),
            ),
            const SizedBox(height: 20),
            Text(
              cafe['location'] as String? ?? '',
              style: const TextStyle(color: rust, fontWeight: FontWeight.bold),
            ),
            Text(
              cafe['name'] as String,
              style: Theme.of(context).textTheme.displaySmall,
            ),
            Text(cafe['description'] as String? ?? ''),
            const SizedBox(height: 22),
            if (cafe['isMember'] == true) ...[
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: coffee,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOUR POINTS',
                      style: TextStyle(color: Color(0xFFF2B07C)),
                    ),
                    Text(
                      '${cafe['pointsBalance']} pts',
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Jakarta',
                        fontSize: 42,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MembershipCard(api: widget.api, cafe: cafe),
                  ),
                ),
                child: const Text('Show member QR'),
              ),
            ] else
              FilledButton(
                onPressed: () async {
                  await widget.api.post(
                    '/api/v1/cafes/${widget.cafeId}/membership',
                  );
                  setState(() => future = load());
                },
                child: Text('Join ${cafe['name']}'),
              ),
            const SizedBox(height: 28),
            Text('Rewards', style: Theme.of(context).textTheme.headlineMedium),
            if (rewards.isEmpty)
              const EmptyState(
                title: 'No rewards yet',
                message: 'This cafe is preparing its catalog.',
              ),
            ...rewards.map((item) {
              final reward = item as Map<String, dynamic>;
              final eligible = reward['eligibility'] == 'ELIGIBLE';
              return Card(
                child: ListTile(
                  leading: Icon(
                    eligible ? Icons.local_cafe : Icons.lock_outline,
                    color: eligible ? rust : Colors.grey,
                  ),
                  title: Text(
                    reward['name'] as String,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    reward['description'] as String? ??
                        (eligible
                            ? 'Available now'
                            : '${reward['pointsCost']} points to unlock'),
                  ),
                  trailing: Text('${reward['pointsCost']} pts'),
                  onTap: eligible ? () => createRewardCode(reward, cafe) : null,
                ),
              );
            }),
          ],
        );
      },
    ),
  );
  Future<void> createRewardCode(
    Map<String, dynamic> reward,
    Map<String, dynamic> cafe,
  ) async {
    try {
      final data = await widget.api.post(
        '/api/v1/cafes/${widget.cafeId}/redemption-requests',
        {'rewardId': reward['id']},
      );
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                RewardCodePage(cafe: cafe, reward: reward, data: data),
          ),
        );
      }
      setState(() => future = load());
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }
}

class MembershipCard extends StatefulWidget {
  const MembershipCard({super.key, required this.api, required this.cafe});
  final ApiClient api;
  final Map<String, dynamic> cafe;
  @override
  State<MembershipCard> createState() => _MembershipCardState();
}

class _MembershipCardState extends State<MembershipCard> {
  late Future<Map<String, dynamic>> future = load();
  Future<Map<String, dynamic>> load() async =>
      (await widget.api.get(
            '/api/v1/cafes/${widget.cafe['id']}/membership',
          ))['membership']
          as Map<String, dynamic>;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Membership card')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final member = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(28),
          children: [
            const Text(
              'MEMBER QR',
              style: TextStyle(color: rust, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.cafe['name'] as String,
              style: Theme.of(context).textTheme.displaySmall,
            ),
            const Text('Show this code when you make a purchase.'),
            const SizedBox(height: 28),
            CodeCard(
              payload: member['qrPayload'] as String,
              label: 'Member ID · ${member['memberId']}',
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back to cafe'),
            ),
          ],
        );
      },
    ),
  );
}

class RewardCodePage extends StatefulWidget {
  const RewardCodePage({
    super.key,
    required this.cafe,
    required this.reward,
    required this.data,
  });
  final Map<String, dynamic> cafe, reward, data;
  @override
  State<RewardCodePage> createState() => _RewardCodePageState();
}

class _RewardCodePageState extends State<RewardCodePage> {
  Timer? timer;
  late Duration remaining;
  @override
  void initState() {
    super.initState();
    tick();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void tick() {
    final expiry = DateTime.parse(widget.data['expiresAt'] as String).toLocal();
    if (mounted) setState(() => remaining = expiry.difference(DateTime.now()));
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = max(0, remaining.inSeconds);
    return Scaffold(
      appBar: AppBar(title: const Text('Redeem at counter')),
      body: ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const Text(
            'ONE-TIME REWARD QR',
            style: TextStyle(color: rust, fontWeight: FontWeight.bold),
          ),
          Text(
            widget.reward['name'] as String,
            style: Theme.of(context).textTheme.displaySmall,
          ),
          Text('Show this QR to the cashier at ${widget.cafe['name']}.'),
          const SizedBox(height: 26),
          CodeCard(
            payload: widget.data['qrPayload'] as String,
            label:
                'Expires in ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
          ),
          const SizedBox(height: 18),
          InfoBox(
            icon: Icons.schedule,
            message:
                '${widget.reward['pointsCost']} points will be deducted only after cashier confirmation.',
          ),
          const SizedBox(height: 22),
          OutlinedButton(
            onPressed: () => Clipboard.setData(
              ClipboardData(text: widget.data['qrPayload'] as String),
            ),
            child: const Text('Copy code for manual entry'),
          ),
        ],
      ),
    );
  }
}

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  late Future<List<dynamic>> future = load();
  Future<List<dynamic>> load() async {
    final cafes =
        (await widget.api.get('/api/v1/cafes'))['cafes'] as List<dynamic>;
    final out = <dynamic>[];
    for (final c in cafes.where((c) => c['isMember'] == true)) {
      final data = await widget.api.get(
        '/api/v1/cafes/${c['id']}/membership/activity',
      );
      for (final a in data['activity'] as List<dynamic>) {
        out.add({...a as Map<String, dynamic>, 'cafeName': c['name']});
      }
    }
    out.sort(
      (a, b) => (b['createdAt'] as String).compareTo(a['createdAt'] as String),
    );
    return out;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return ErrorState(
          error: snapshot.error,
          retry: () => setState(() => future = load()),
        );
      }
      final items = snapshot.data!;
      return RefreshIndicator(
        onRefresh: () async {
          setState(() => future = load());
          await future;
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
          children: [
            const Brand(),
            const SizedBox(height: 40),
            const Text(
              'YOUR MEMBERSHIP',
              style: TextStyle(
                color: rust,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            Text('Activity', style: Theme.of(context).textTheme.displaySmall),
            const Text('Points earned and rewards redeemed.'),
            const SizedBox(height: 32),
            if (items.isEmpty)
              const EmptyState(
                title: 'No activity yet',
                message: 'Purchases and redeemed rewards will appear here.',
              ),
            ...items.map(
              (a) => Card(
                child: ListTile(
                  title: Text(a['description'] as String),
                  subtitle: Text(
                    '${a['cafeName']} · ${formatTime(a['createdAt'] as String)}',
                  ),
                  trailing: Text(
                    '${(a['delta'] as int) > 0 ? '+' : ''}${a['delta']} pts',
                    style: TextStyle(
                      color: (a['delta'] as int) > 0 ? green : rust,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class CashierWorkspace extends StatefulWidget {
  const CashierWorkspace({
    super.key,
    required this.api,
    required this.cafeId,
    required this.cafeName,
  });
  final ApiClient api;
  final int cafeId;
  final String cafeName;
  @override
  State<CashierWorkspace> createState() => _CashierWorkspaceState();
}

class _CashierWorkspaceState extends State<CashierWorkspace> {
  final reward = TextEditingController();
  String? scannedMember;
  Map<String, dynamic>? preview, result;
  String? error;
  bool busy = false;

  Future<void> scanReward() async => run(
    () => widget.api.post('/api/v1/cafes/${widget.cafeId}/redemption-preview', {
      'token': reward.text,
    }),
    (d) => preview = d['redemption'] as Map<String, dynamic>,
  );
  Future<void> confirm() async => run(
    () => widget.api.post('/api/v1/cafes/${widget.cafeId}/redemptions', {
      'token': reward.text,
    }),
    (d) {
      result = d;
      preview = null;
    },
  );
  Future<void> camera() async {
    final value = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const CameraScannerPage()),
    );
    if (value == null || !mounted) return;
    setState(() {
      if (value.startsWith('PHERK_MEMBER:') || value.startsWith('M')) {
        scannedMember = value;
      } else {
        reward.text = value;
      }
    });
  }

  Future<void> run(
    Future<Map<String, dynamic>> Function() action,
    void Function(Map<String, dynamic>) done,
  ) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      done(await action());
    } catch (e) {
      error = e is ApiError ? e.message : e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StaffShell(
    title: 'Cashier workspace',
    cafeName: widget.cafeName,
    selected: 'Counter',
    children: [
      const Text(
        '01 / AT THE COUNTER',
        style: TextStyle(color: rust, fontWeight: FontWeight.bold),
      ),
      Text(
        'Scan or enter a code',
        style: Theme.of(context).textTheme.displaySmall,
      ),
      const Text(
        'Membership codes award points. Reward codes preview a redemption.',
      ),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        onPressed: busy ? null : camera,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Open camera scanner'),
      ),
      const SizedBox(height: 12),
      if (error != null)
        InfoBox(icon: Icons.error_outline, message: error!, error: true),
      LayoutBuilder(
        builder: (context, c) {
          final width = c.maxWidth > 800 ? (c.maxWidth - 20) / 2 : c.maxWidth;
          return Wrap(
            spacing: 20,
            runSpacing: 20,
            children: [
              SizedBox(
                width: width,
                child: PurchaseEntryForm(
                  repository: HttpPurchaseRepository(
                    baseUri: widget.api.baseUri,
                    sessionToken: widget.api.token ?? '',
                  ),
                  cafeId: widget.cafeId,
                  cafeName: widget.cafeName,
                  initialMemberCode: scannedMember,
                  onScanCamera: camera,
                ),
              ),
              SizedBox(
                width: width,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Redeem reward',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: reward,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Reward QR or token',
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: busy ? null : scanReward,
                          child: const Text('Preview reward'),
                        ),
                        if (preview != null) ...[
                          const SizedBox(height: 18),
                          Text(
                            preview!['rewardName'] as String,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            '${preview!['memberId']} · ${preview!['pointsCost']} points\nBalance after: ${preview!['balanceAfter']}',
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: busy ? null : confirm,
                            child: const Text('Confirm redemption'),
                          ),
                        ],
                        if (result?['pointsSpent'] != null)
                          InfoBox(
                            icon: Icons.check,
                            message:
                                'Redemption confirmed · ${result!['pointsSpent']} points deducted',
                          ),
                      ],
                    ),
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

class StaffShell extends StatelessWidget {
  const StaffShell({
    super.key,
    required this.title,
    required this.cafeName,
    required this.selected,
    required this.children,
    this.secondary,
    this.onSecondary,
  });
  final String title, cafeName, selected;
  final List<Widget> children;
  final String? secondary;
  final VoidCallback? onSecondary;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Row(
      children: [
        if (MediaQuery.sizeOf(context).width > 760)
          Container(
            width: 260,
            color: coffee,
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Brand(light: true),
                const SizedBox(height: 70),
                Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFFE8B18C),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  cafeName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'Jakarta',
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 38),
                NavPill(label: selected, selected: true),
                if (secondary != null)
                  NavPill(label: secondary!, onTap: onSecondary),
                const Spacer(),
                const Text(
                  'PHERKCOFFEE / DEMO',
                  style: TextStyle(color: Color(0xFFE8B18C), fontSize: 11),
                ),
              ],
            ),
          ),
        Expanded(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(42),
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}

class NavPill extends StatelessWidget {
  const NavPill({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFF765044) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );
}

class MetricCard extends StatelessWidget {
  const MetricCard(this.label, this.value, {super.key, required this.color});
  final String label;
  final Object? value;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: color,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 128),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(color: PherkColors.coffeeMuted)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 36,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    '$value',
                    style: TextStyle(
                      fontFamily: 'Jakarta',
                      fontSize: 28,
                      height: 1.15,
                      fontFeatures: pherkNumerals,
                      fontWeight: FontWeight.w700,
                      color: PherkColors.coffeeInk,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.light = false});
  final bool light;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: rust,
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(Icons.coffee_outlined, color: Colors.white),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'PherkCoffee',
            style: TextStyle(
              fontFamily: 'Jakarta',
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: light ? Colors.white : coffee,
            ),
          ),
        ),
      ),
    ],
  );
}

class InfoBox extends StatelessWidget {
  const InfoBox({
    super.key,
    required this.icon,
    required this.message,
    this.error = false,
  });
  final IconData icon;
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 10),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: error ? const Color(0xFFFBE5DF) : const Color(0xFFE2F0E7),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Icon(icon, color: error ? rust : green),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: error ? rust : green,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class CodeCard extends StatelessWidget {
  const CodeCard({super.key, required this.payload, required this.label});
  final String payload, label;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          QrImageView(data: payload, size: 220, backgroundColor: Colors.white),
          const SizedBox(height: 14),
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          SelectText(payload),
        ],
      ),
    ),
  );
}

class SelectText extends StatelessWidget {
  const SelectText(this.value, {super.key});
  final String value;
  @override
  Widget build(BuildContext context) => SelectableText(
    value,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 11, color: Colors.grey),
  );
}

class CameraScannerPage extends StatefulWidget {
  const CameraScannerPage({super.key});
  @override
  State<CameraScannerPage> createState() => _CameraScannerPageState();
}

class _CameraScannerPageState extends State<CameraScannerPage> {
  bool handled = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: coffee,
    appBar: AppBar(title: const Text('Scan a QR code')),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          onDetect: (capture) {
            if (handled || capture.barcodes.isEmpty) return;
            final value = capture.barcodes.first.rawValue;
            if (value == null) return;
            handled = true;
            Navigator.pop(context, value);
          },
        ),
        Center(
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFF1B17E), width: 4),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        const Positioned(
          left: 24,
          right: 24,
          bottom: 42,
          child: Text(
            'Position the membership or reward QR inside the frame. If camera access is denied, return to use manual entry.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, required this.retry});
  final Object? error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, size: 48, color: rust),
          const SizedBox(height: 12),
          Text(
            apiErrorMessage(error, fallback: 'Could not load data. Try again.'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, required this.message});
  final String title, message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 30),
    child: Column(
      children: [
        const Icon(Icons.coffee_outlined, size: 42, color: rust),
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

String formatTime(String value) {
  final dt = DateTime.parse(value).toLocal();
  return '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

void showError(BuildContext context, Object error) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(apiErrorMessage(error)), backgroundColor: rust),
    );
