import 'package:http/http.dart' as http;

import '../../core/api_client.dart';
import '../domain/reward.dart';

abstract interface class RewardRepository {
  Future<List<Reward>> getRewards(int cafeId);

  Future<Reward> createReward(
    int cafeId, {
    required String name,
    String? description,
    required int pointsCost,
  });

  Future<Reward> updateReward(
    int cafeId,
    int rewardId,
    Map<String, Object?> changes,
  );
}

class RewardApiException extends ApiError {
  const RewardApiException(super.message, {super.code, super.fields});
}

class HttpRewardRepository implements RewardRepository {
  HttpRewardRepository({
    required Uri baseUri,
    required String sessionToken,
    http.Client? client,
  }) : this.shared(ApiClient(baseUri, token: sessionToken, httpClient: client));

  HttpRewardRepository.shared(this._api);

  final ApiClient _api;

  String _path(int cafeId) => '/api/v1/cafes/$cafeId/manage/rewards';

  @override
  Future<List<Reward>> getRewards(int cafeId) async {
    final body = await _api.get(_path(cafeId));
    return (body['rewards'] as List)
        .map((item) => Reward.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Reward> createReward(
    int cafeId, {
    required String name,
    String? description,
    required int pointsCost,
  }) async {
    final body = await _api.post(_path(cafeId), {
      'name': name,
      'description': description,
      'pointsCost': pointsCost,
    });
    return Reward.fromJson(body['reward'] as Map<String, dynamic>);
  }

  @override
  Future<Reward> updateReward(
    int cafeId,
    int rewardId,
    Map<String, Object?> changes,
  ) async {
    final body = await _api.patch('${_path(cafeId)}/$rewardId', changes);
    return Reward.fromJson(body['reward'] as Map<String, dynamic>);
  }
}
