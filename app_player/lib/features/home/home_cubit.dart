import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/game_snapshot.dart';
import 'snapshot_repository.dart';

sealed class HomeState extends Equatable {
  const HomeState();

  @override
  List<Object?> get props => [];
}

class HomeIdle extends HomeState {
  const HomeIdle();
}

class HomeLoading extends HomeState {
  const HomeLoading();
}

class HomeReady extends HomeState {
  const HomeReady(this.snapshot);

  final GameSnapshot snapshot;

  // Identity comparison: every fetched snapshot is a new state, even when the
  // team id and task count are unchanged.
  @override
  List<Object?> get props => [snapshot];
}

class HomeError extends HomeState {
  const HomeError(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

class HomeCubit extends Cubit<HomeState> {
  HomeCubit(this._repository) : super(const HomeIdle());

  final SnapshotRepository _repository;

  Future<void> load() async {
    emit(const HomeLoading());
    try {
      emit(HomeReady(await _repository.fetch()));
    } on SnapshotFailure catch (error) {
      emit(HomeError(error.message));
    } catch (_) {
      emit(const HomeError('Could not load the game. Try again.'));
    }
  }

  /// Reloads without blanking the screen. Failures keep the last snapshot.
  Future<void> refresh() async {
    try {
      emit(HomeReady(await _repository.fetch()));
    } on SnapshotFailure catch (error) {
      if (state is! HomeReady) emit(HomeError(error.message));
    } catch (_) {
      if (state is! HomeReady) {
        emit(const HomeError('Could not load the game. Try again.'));
      }
    }
  }
}
