import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/game_snapshot.dart';
import '../home/snapshot_repository.dart';

sealed class LeaderboardState extends Equatable {
  const LeaderboardState();

  @override
  List<Object?> get props => [];
}

class LeaderboardLoading extends LeaderboardState {
  const LeaderboardLoading();
}

class LeaderboardReady extends LeaderboardState {
  const LeaderboardReady(this.snapshot);

  final GameSnapshot snapshot;

  @override
  List<Object?> get props => [snapshot];
}

class LeaderboardError extends LeaderboardState {
  const LeaderboardError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

class LeaderboardCubit extends Cubit<LeaderboardState> {
  LeaderboardCubit(this._repository) : super(const LeaderboardLoading());

  final SnapshotRepository _repository;

  Future<void> load() async {
    if (state is! LeaderboardReady) {
      final cached =
          _repository.latestCached ?? await _repository.readCachedSnapshot();
      if (cached != null) {
        emit(LeaderboardReady(cached));
      } else {
        emit(const LeaderboardLoading());
      }
    }
    await refresh();
  }

  Future<void> refresh() async {
    try {
      emit(LeaderboardReady(await _repository.fetch()));
    } on SnapshotFailure catch (error) {
      if (state is! LeaderboardReady) emit(LeaderboardError(error.message));
    } catch (_) {
      if (state is! LeaderboardReady) {
        emit(const LeaderboardError('Could not load the leaderboard.'));
      }
    }
  }
}
