import 'package:flutter/material.dart';

import '../../app/design.dart';

import '../../core/api_client.dart';
import '../data/reward_repository.dart';
import '../domain/reward.dart';
import 'manage_rewards_controller.dart';

class ManageRewardsPage extends StatefulWidget {
  const ManageRewardsPage({
    super.key,
    required this.repository,
    required this.cafeId,
    required this.cafeName,
    this.embedded = false,
  });

  final RewardRepository repository;
  final int cafeId;
  final String cafeName;
  final bool embedded;

  @override
  State<ManageRewardsPage> createState() => _ManageRewardsPageState();
}

class _ManageRewardsPageState extends State<ManageRewardsPage> {
  late final ManageRewardsController controller;

  @override
  void initState() {
    super.initState();
    controller = ManageRewardsController(
      repository: widget.repository,
      cafeId: widget.cafeId,
    )..load();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = AnimatedBuilder(
      animation: controller,
      builder: (context, _) => RefreshIndicator(
        onRefresh: controller.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: widget.embedded
              ? const EdgeInsets.fromLTRB(35, 14, 35, 20)
              : const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: widget.embedded ? double.infinity : 1000,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Manage rewards',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        key: const Key('create-reward-button'),
                        onPressed:
                            controller.isSubmitting ||
                                controller.state == RewardsLoadState.loading ||
                                controller.state == RewardsLoadState.error
                            ? null
                            : () => _openForm(),
                        icon: const Icon(Icons.add),
                        label: const Text('Create reward'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _CatalogCard(
                      controller: controller,
                      onEdit: _openForm,
                      onToggle: _toggle,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return widget.embedded
        ? content
        : Scaffold(
            appBar: AppBar(title: Text(widget.cafeName)),
            body: content,
          );
  }

  Future<void> _openForm([Reward? reward]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RewardFormDialog(
        reward: reward,
        save: (value) => reward == null
            ? controller.create(
                name: value.name,
                description: value.description,
                pointsCost: value.pointsCost,
              )
            : controller.edit(
                reward,
                name: value.name,
                description: value.description,
                pointsCost: value.pointsCost,
              ),
      ),
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(reward == null ? 'Reward created.' : 'Reward updated.'),
      ),
    );
  }

  Future<void> _toggle(Reward reward) async {
    try {
      await controller.setActive(reward, !reward.isActive);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              reward.isActive ? 'Reward paused.' : 'Reward resumed.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              apiErrorMessage(
                error,
                fallback: 'The change could not be saved.',
              ),
            ),
          ),
        );
      }
    }
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.controller,
    required this.onEdit,
    required this.onToggle,
  });

  final ManageRewardsController controller;
  final ValueChanged<Reward> onEdit;
  final ValueChanged<Reward> onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 270),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PherkColors.white,
        border: Border.all(color: PherkColors.line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Reward catalog',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              IconButton(
                tooltip: 'Refresh rewards',
                onPressed:
                    controller.state == RewardsLoadState.loading ||
                        controller.isSubmitting
                    ? null
                    : controller.load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) =>
                _content(context, constraints.maxWidth),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, double width) {
    switch (controller.state) {
      case RewardsLoadState.loading:
        return const Center(
          key: Key('rewards-loading'),
          child: Padding(
            padding: EdgeInsets.all(54),
            child: CircularProgressIndicator(),
          ),
        );
      case RewardsLoadState.empty:
        return const Center(
          key: Key('rewards-empty'),
          child: Padding(
            padding: EdgeInsets.all(38),
            child: Column(
              children: [
                Icon(
                  Icons.card_giftcard_outlined,
                  size: 40,
                  color: Color(0xFFA68C7D),
                ),
                SizedBox(height: 10),
                Text(
                  'No rewards yet',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text('Create the first reward for this café.'),
              ],
            ),
          ),
        );
      case RewardsLoadState.error:
        return Center(
          key: const Key('rewards-error'),
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 38,
                  color: Color(0xFFA83F23),
                ),
                const SizedBox(height: 10),
                Text(controller.errorMessage ?? 'Could not load rewards.'),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: controller.load,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        );
      case RewardsLoadState.success:
        final compact = width < 850;
        if (compact) {
          return Column(
            children: [
              for (final reward in controller.rewards)
                _RewardTile(
                  reward: reward,
                  disabled: controller.isSubmitting,
                  onEdit: () => onEdit(reward),
                  onToggle: () => onToggle(reward),
                ),
            ],
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            dataRowMinHeight: 64,
            dataRowMaxHeight: 76,
            columns: const [
              DataColumn(label: Text('REWARD')),
              DataColumn(label: Text('POINT COST')),
              DataColumn(label: Text('STATUS')),
              DataColumn(label: Text('ACTIONS')),
            ],
            rows: [
              for (final reward in controller.rewards)
                DataRow(
                  cells: [
                    DataCell(
                      SizedBox(
                        width: 240,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              reward.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (reward.description case final description?)
                              Text(
                                description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                    ),
                    DataCell(Text('${reward.pointsCost} pts')),
                    DataCell(_StatusChip(active: reward.isActive)),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit ${reward.name}',
                            onPressed: controller.isSubmitting
                                ? null
                                : () => onEdit(reward),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          TextButton(
                            key: Key('toggle-${reward.id}'),
                            onPressed: controller.isSubmitting
                                ? null
                                : () => onToggle(reward),
                            child: Text(reward.isActive ? 'Pause' : 'Resume'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
    }
  }
}

class _RewardTile extends StatelessWidget {
  const _RewardTile({
    required this.reward,
    required this.disabled,
    required this.onEdit,
    required this.onToggle,
  });

  final Reward reward;
  final bool disabled;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reward.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (reward.description case final description?) Text(description),
            Text('${reward.pointsCost} points'),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                _StatusChip(active: reward.isActive),
                IconButton(
                  tooltip: 'Edit ${reward.name}',
                  onPressed: disabled ? null : onEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
                TextButton(
                  key: Key('toggle-${reward.id}'),
                  onPressed: disabled ? null : onToggle,
                  child: Text(reward.isActive ? 'Pause' : 'Resume'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? const Color(0xFFDCEBDD) : const Color(0xFFE9E1DA),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        active ? 'ACTIVE' : 'PAUSED',
        style: TextStyle(
          color: active ? const Color(0xFF39704A) : const Color(0xFF735C50),
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _RewardFormValue {
  const _RewardFormValue(this.name, this.description, this.pointsCost);

  final String name;
  final String? description;
  final int pointsCost;
}

class _RewardFormDialog extends StatefulWidget {
  const _RewardFormDialog({this.reward, required this.save});

  final Reward? reward;
  final Future<void> Function(_RewardFormValue) save;

  @override
  State<_RewardFormDialog> createState() => _RewardFormDialogState();
}

class _RewardFormDialogState extends State<_RewardFormDialog> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController nameController;
  late final TextEditingController descriptionController;
  late final TextEditingController costController;
  bool saving = false;
  String? error;
  Map<String, String> fields = const {};

  Future<void> _submit() async {
    if (saving || !formKey.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
      fields = const {};
    });
    final description = descriptionController.text.trim();
    try {
      await widget.save(
        _RewardFormValue(
          nameController.text.trim(),
          description.isEmpty ? null : description,
          int.parse(costController.text.trim()),
        ),
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        fields = failure is ApiError ? failure.fields : const {};
        if (fields.isEmpty) {
          error = apiErrorMessage(
            failure,
            fallback: 'The change could not be saved.',
          );
        }
      });
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _clearField(String key) {
    if (fields.containsKey(key)) {
      setState(() => fields = {...fields}..remove(key));
    }
  }

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.reward?.name);
    descriptionController = TextEditingController(
      text: widget.reward?.description,
    );
    costController = TextEditingController(
      text: widget.reward?.pointsCost.toString(),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    descriptionController.dispose();
    costController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.reward == null ? 'Create reward' : 'Edit reward'),
      content: SizedBox(
        width: 430,
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('reward-name-field'),
                  controller: nameController,
                  maxLength: 120,
                  enabled: !saving,
                  onChanged: (_) => _clearField('name'),
                  decoration: InputDecoration(
                    labelText: 'Name *',
                    errorText: fields['name'],
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Name is required.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('reward-description-field'),
                  controller: descriptionController,
                  maxLength: 500,
                  maxLines: 3,
                  enabled: !saving,
                  onChanged: (_) => _clearField('description'),
                  decoration: InputDecoration(
                    labelText: 'Description (optional)',
                    errorText: fields['description'],
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('reward-cost-field'),
                  controller: costController,
                  keyboardType: TextInputType.number,
                  enabled: !saving,
                  onChanged: (_) => _clearField('pointsCost'),
                  decoration: InputDecoration(
                    labelText: 'Points cost *',
                    suffixText: 'pts',
                    errorText: fields['pointsCost'],
                  ),
                  validator: (value) {
                    final input = value?.trim() ?? '';
                    final parsed = int.tryParse(input);
                    return !RegExp(r'^\d+$').hasMatch(input) ||
                            parsed == null ||
                            parsed <= 0 ||
                            parsed > 2147483647
                        ? 'Enter a positive whole number.'
                        : null;
                  },
                ),
                if (error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save-reward-button'),
          onPressed: saving ? null : _submit,
          child: Text(
            saving
                ? 'Saving…'
                : widget.reward == null
                ? 'Create reward'
                : 'Save changes',
          ),
        ),
      ],
    );
  }
}
