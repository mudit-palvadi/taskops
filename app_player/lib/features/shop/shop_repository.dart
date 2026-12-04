import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/ids.dart';
import '../../core/supabase_bootstrap.dart';

class ShopFailure implements Exception {
  const ShopFailure(this.message, {this.code});

  final String message;

  /// The server error code, when one was returned.
  final String? code;

  @override
  String toString() => message;
}

class PurchaseResult {
  const PurchaseResult({
    required this.itemCode,
    required this.qty,
    required this.energy,
  });

  final String itemCode;
  final int qty;
  final int energy;

  factory PurchaseResult.fromJson(Map<String, dynamic> json) {
    return PurchaseResult(
      itemCode: json['item_code'] as String? ?? '',
      qty: _int(json['qty']),
      energy: _int(json['energy']),
    );
  }
}

class HintResult {
  const HintResult({
    required this.taskId,
    required this.hint,
    required this.alreadyUsed,
  });

  final String taskId;
  final String hint;

  /// True when this riddle already had a hint; using it again is free.
  final bool alreadyUsed;

  factory HintResult.fromJson(Map<String, dynamic> json) {
    return HintResult(
      taskId: json['task_id'] as String? ?? '',
      hint: json['hint'] as String? ?? '',
      alreadyUsed: json['already_used'] as bool? ?? false,
    );
  }
}

class RadarTeamView {
  const RadarTeamView({
    required this.teamId,
    required this.name,
    required this.color,
    this.lat,
    this.lng,
    this.accuracyM,
    this.updatedAt,
  });

  final String teamId;
  final String name;
  final String color;
  final double? lat;
  final double? lng;
  final double? accuracyM;
  final DateTime? updatedAt;

  factory RadarTeamView.fromJson(Map<String, dynamic> json) {
    return RadarTeamView(
      teamId: json['team_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      color: json['color'] as String? ?? '#3FA9F5',
      lat: _double(json['lat']),
      lng: _double(json['lng']),
      accuracyM: _double(json['accuracy_m']),
      updatedAt: _date(json['updated_at']),
    );
  }
}

class ItemUseResult {
  const ItemUseResult({
    required this.itemCode,
    required this.effect,
    this.shieldUntil,
    this.expiresAt,
    this.teams = const [],
  });

  final String itemCode;
  final String effect;
  final DateTime? shieldUntil;
  final DateTime? expiresAt;
  final List<RadarTeamView> teams;

  bool get isShield => itemCode == 'shield' && effect == 'active';
  bool get isRadar => itemCode == 'radar' && effect == 'radar';

  factory ItemUseResult.fromJson(Map<String, dynamic> json) {
    return ItemUseResult(
      itemCode: json['item_code'] as String? ?? '',
      effect: json['effect'] as String? ?? '',
      shieldUntil: _date(json['shield_until']),
      expiresAt: _date(json['expires_at']),
      teams: ((json['teams'] as List?) ?? [])
          .map(
            (team) =>
                RadarTeamView.fromJson((team as Map).cast<String, dynamic>()),
          )
          .toList(),
    );
  }
}

abstract class ShopRepository {
  /// Buys one item. Pass the same [idempotencyKey] when retrying an action so
  /// the server can recognise the replay; a fresh key is generated when none
  /// is supplied.
  Future<PurchaseResult> purchase(String itemCode, {String? idempotencyKey});

  /// Uses a hint on [taskId]. Pass the same [idempotencyKey] when retrying.
  Future<HintResult> useHint(String taskId, {String? idempotencyKey});

  /// Uses a shield or radar. Pass the same [idempotencyKey] when retrying.
  Future<ItemUseResult> useItem(String itemCode, {String? idempotencyKey});
}

class SupabaseShopRepository implements ShopRepository {
  @override
  Future<PurchaseResult> purchase(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    try {
      final map = await _rpc('rpc_purchase', {
        'p_item_code': itemCode,
        'p_idempotency_key': idempotencyKey ?? newIdempotencyKey(),
      });
      _throwOnError(map);
      return PurchaseResult.fromJson(map);
    } on ShopFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw ShopFailure(shopFailureMessage(error.message), code: error.message);
    } catch (_) {
      throw const ShopFailure('Could not complete the purchase. Try again.');
    }
  }

  @override
  Future<HintResult> useHint(String taskId, {String? idempotencyKey}) async {
    try {
      final map = await _rpc('rpc_use_item', {
        'p_item_code': 'hint',
        'p_target': taskId,
        'p_idempotency_key': idempotencyKey ?? newIdempotencyKey(),
      });
      _throwOnError(map);
      return HintResult.fromJson(map);
    } on ShopFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw ShopFailure(shopFailureMessage(error.message), code: error.message);
    } catch (_) {
      throw const ShopFailure('Could not get a hint. Try again.');
    }
  }

  @override
  Future<ItemUseResult> useItem(
    String itemCode, {
    String? idempotencyKey,
  }) async {
    try {
      final map = await _rpc('rpc_use_item', {
        'p_item_code': itemCode,
        'p_target': null,
        'p_idempotency_key': idempotencyKey ?? newIdempotencyKey(),
      });
      _throwOnError(map);
      return ItemUseResult.fromJson(map);
    } on ShopFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw ShopFailure(shopFailureMessage(error.message), code: error.message);
    } catch (_) {
      throw const ShopFailure('Could not use that item. Try again.');
    }
  }

  Future<Map<String, dynamic>> _rpc(
    String name,
    Map<String, dynamic> params,
  ) async {
    final data = await supabaseClient.rpc(name, params: params);
    return (data as Map).cast<String, dynamic>();
  }
}

void _throwOnError(Map<String, dynamic> map) {
  final error = map['error'] as String?;
  if (error != null) {
    throw ShopFailure(shopFailureMessage(error), code: error);
  }
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

double? _double(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

DateTime? _date(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}

String shopFailureMessage(String code) {
  return switch (code) {
    'team_not_found' => 'This account is not linked to a team.',
    'event_not_live' => 'The event is not open right now.',
    'not_authenticated' => 'Your session expired. Sign in again.',
    'item_not_found' => 'That item is not in the shop.',
    'item_not_configured' => 'This item is not available yet.',
    'purchase_limit_reached' =>
      "You've reached the purchase limit for this item.",
    'insufficient_energy' => 'Not enough energy. Complete tasks to earn more.',
    'idempotency_key_required' => 'Could not confirm that. Try again.',
    'item_not_owned' => "You don't own that item.",
    'shield_active' => 'A shield is already active.',
    'radar_active' => 'A radar is already active.',
    'task_not_found' => 'This riddle no longer exists.',
    'hint_not_available' => 'No hint is available for this riddle.',
    _ => 'Something went wrong. Try again.',
  };
}
