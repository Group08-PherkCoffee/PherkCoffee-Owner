import 'package:flutter/foundation.dart';

import '../../core/api_client.dart';
import '../data/reward_repository.dart';
import '../domain/reward.dart';

enum RewardsLoadState { loading, success, empty, error }

class ManageRewardsController extends ChangeNotifier {
  ManageRewardsController({required this.repository, required this.cafeId});

  final RewardRepository repository;
  final int cafeId;

  RewardsLoadState state = RewardsLoadState.loading;
  List<Reward> rewards = const [];
  String? errorMessage;
  bool isSubmitting = false;
  bool _disposed = false;
  bool _loading = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    if (_disposed || _loading || isSubmitting) return;
    _loading = true;
    state = RewardsLoadState.loading;
    errorMessage = null;
    notifyListeners();
    try {
      rewards = await repository.getRewards(cafeId);
      state = rewards.isEmpty
          ? RewardsLoadState.empty
          : RewardsLoadState.success;
    } catch (error) {
      state = RewardsLoadState.error;
      errorMessage = _message(error);
    }
    _loading = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> create({
    required String name,
    String? description,
    required int pointsCost,
  }) async {
    await _submit(
      () => repository.createReward(
        cafeId,
        name: name,
        description: description,
        pointsCost: pointsCost,
      ),
    );
  }

  Future<void> edit(
    Reward reward, {
    required String name,
    String? description,
    required int pointsCost,
  }) async {
    await _submit(
      () => repository.updateReward(cafeId, reward.id, {
        'name': name,
        'description': description,
        'pointsCost': pointsCost,
      }),
    );
  }

  Future<void> setActive(Reward reward, bool active) async {
    await _submit(
      () => repository.updateReward(cafeId, reward.id, {'isActive': active}),
    );
  }

  Future<void> _submit(Future<Reward> Function() action) async {
    if (_disposed || _loading || isSubmitting) return;
    isSubmitting = true;
    notifyListeners();
    try {
      final changed = await action();
      rewards = [
        if (!rewards.any((reward) => reward.id == changed.id)) changed,
        for (final reward in rewards)
          if (reward.id == changed.id) changed else reward,
      ];
      state = rewards.isEmpty
          ? RewardsLoadState.empty
          : RewardsLoadState.success;
    } finally {
      isSubmitting = false;
      if (!_disposed) notifyListeners();
    }
  }

  String _message(Object error) =>
      apiErrorMessage(error, fallback: 'Could not load rewards. Try again.');
}
