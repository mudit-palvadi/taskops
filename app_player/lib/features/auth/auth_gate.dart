import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../home/home_cubit.dart';
import '../home/home_screen.dart';
import '../home/snapshot_repository.dart';
import 'auth_cubit.dart';
import 'login_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state is AuthAuthenticated) {
          return BlocProvider(
            create: (context) =>
                HomeCubit(context.read<SnapshotRepository>())..load(),
            child: const HomeScreen(),
          );
        }
        return const LoginScreen();
      },
    );
  }
}
