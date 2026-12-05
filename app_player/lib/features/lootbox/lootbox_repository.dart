import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/ids.dart';
import '../../core/supabase_bootstrap.dart';

class LootboxFailure implements Exception {
  const LootboxFailure(this.message, {this.code});

  final String message;

  /// The server error code, when one was returned.
  final String? code;

  @override
  String toString() => message;
}

class LootboxOpenResult {
  const LootboxOpenResult({
    required this.lootboxId,
    required this.rewardKind,
    required this.rewardAmount,
    required this.energy,
    required this.points,
    required this.isImposter,
    this.claimedAt,
  });

  final String lootboxId;
  final String rewardKind;
  final int rewardAmount;
  final int energy;
  final int points;
  final bool isImposter;
  final DateTime? claimedAt;

  bool get isEnergy => rewardKind == 'energy';
  bool get isPoints => rewardKind == 'points';
  bool get isImposterReward => rewardKind == 'imposter';

  factory LootboxOpenResult.fromJson(Map<String, dynamic> json) {
    final reward = (json['reward'] as Map?)?.cast<String, dynamic>() ?? {};
    return LootboxOpenResult(
      lootboxId: json['lootbox_id'] as String? ?? '',
      rewardKind: reward['kind'] as String? ?? '',
      rewardAmount: _int(reward['amount']),
      energy: _int(json['energy']),
      points: _int(json['points']),
      isImposter: json['is_imposter'] as bool? ?? false,
      claimedAt: _date(json['claimed_at']),
    );
  }
}

abstract class LootboxRepository {
  /// Opens [lootboxId]. Pass the same [idempotencyKey] when retrying an action
  /// so the server can recognise the replay; a fresh key is generated when none
  /// is supplied.
  Future<LootboxOpenResult> open(String lootboxId, {String? idempotencyKey});
}

class SupabaseLootboxRepository implements LootboxRepository {
  @override
  Future<LootboxOpenResult> open(
    String lootboxId, {
    String? idempotencyKey,
  }) async {
    try {
      final data = await supabaseClient.rpc(
        'rpc_open_lootbox',
        params: {
          'p_lootbox_id': lootboxId,
          'p_idempotency_key': idempotencyKey ?? newIdempotencyKey(),
        },
      );
      final map = (data as Map).cast<String, dynamic>();
      final error = map['error'] as String?;
      if (error != null) {
        throw LootboxFailure(lootboxFailureMessage(error), code: error);
      }
      return LootboxOpenResult.fromJson(map);
    } on LootboxFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw LootboxFailure(
        lootboxFailureMessage(error.message),
        code: error.message,
      );
    } catch (_) {
      throw const LootboxFailure('Could not open the lootbox. Try again.');
    }
  }
}

String lootboxFailureMessage(String code) {
  return switch (code) {
    'lootbox_unavailable' => 'This lootbox is no longer available.',
    'already_looted' => 'Another team opened this lootbox first.',
    'arrival_required' => 'Move to the lootbox to open it.',
    'lootbox_too_far' => 'Move closer to the lootbox.',
    'gate_required' => 'Pass the mini-game gate first.',
    'lootbox_not_found' => 'This lootbox no longer exists.',
    'gate_not_required' => 'This lootbox has no gate.',
    'event_not_live' => 'The event is not open right now.',
    'not_authenticated' => 'Your session expired. Sign in again.',
    'team_not_found' => 'This account is not linked to a team.',
    'idempotency_key_required' => 'Could not confirm that. Try again.',
    'config_not_configured' => 'Lootboxes are not configured for this event.',
    'lootbox_config' => 'Lootboxes are not configured for this event.',
    _ => 'Something went wrong. Try again.',
  };
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

DateTime? _date(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}
