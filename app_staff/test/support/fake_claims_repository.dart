import 'package:staff/features/claims/claim_models.dart';
import 'package:staff/features/claims/claims_repository.dart';

class FakeClaimsRepository implements ClaimsRepository {
  ClaimPreview preview = samplePreview();
  ClaimAward award = sampleAward();
  ClaimFailure? lookupError;
  ClaimFailure? redeemError;

  int lookupCalls = 0;
  int redeemCalls = 0;
  String? lastCode;
  String? lastClaimId;
  int? lastPoints;
  String? lastQuality;

  @override
  Future<ClaimPreview> lookup({String? code, String? claimId}) async {
    lookupCalls++;
    lastCode = code;
    lastClaimId = claimId;
    if (lookupError != null) throw lookupError!;
    return preview;
  }

  @override
  Future<ClaimAward> redeem({
    required String claimId,
    required int volunteerPoints,
    String? quality,
  }) async {
    redeemCalls++;
    lastClaimId = claimId;
    lastPoints = volunteerPoints;
    lastQuality = quality;
    if (redeemError != null) throw redeemError!;
    return award;
  }
}

ClaimPreview samplePreview({
  String state = 'live',
  String teamName = 'Demo Team',
  int basePoints = 100,
  int projectedBaseTotal = 80,
}) {
  return ClaimPreview(
    claimId: '11111111-1111-1111-1111-111111111111',
    state: state,
    eventId: 'event-1',
    eventPhase: 'live',
    teamName: teamName,
    teamColor: '#3FA9F5',
    taskId: 'task-1',
    zoneLabel: 'A1',
    basePoints: basePoints,
    elapsedSeconds: 620,
    timeMult: 0.8,
    rushMult: 1,
    projectedBaseTotal: projectedBaseTotal,
  );
}

ClaimAward sampleAward({
  int total = 100,
  int volunteerPoints = 20,
  int teamTotal = 540,
}) {
  return ClaimAward(
    checkinId: 'checkin-1',
    teamId: 'team-1',
    taskId: 'task-1',
    elapsedSeconds: 620,
    basePoints: 100,
    timeMult: 0.8,
    rushMult: 1,
    volunteerPoints: volunteerPoints,
    total: total,
    teamTotal: teamTotal,
    energyAwarded: 50,
    energy: 90,
  );
}
