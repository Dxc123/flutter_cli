import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:app_template/api/api_exception.dart';
import 'package:app_template/core/utils/extensions/context_extensions.dart';
import 'package:app_template/core/widgets/empty_view.dart';
import 'package:app_template/core/widgets/error_view.dart';
import 'package:app_template/core/widgets/loading_view.dart';
import '../cubit/home_cubit.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.homeTitle), centerTitle: true),
      body: BlocBuilder<HomeCubit, HomeState>(
        builder: (context, state) => switch (state.status) {
          HomeStatus.initial || HomeStatus.loading => const LoadingView(),
          HomeStatus.failure => ErrorView(
              message: state.error?.localizedMessage(context.l10n) ?? context.l10n.errorUnknown,
              onRetry: context.read<HomeCubit>().load,
            ),
          HomeStatus.success when state.users.isEmpty => const EmptyView(),
          HomeStatus.success => RefreshIndicator(
              onRefresh: context.read<HomeCubit>().load,
              child: ListView.separated(
                itemCount: state.users.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final user = state.users[index];
                  return ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(user.nickName),
                    subtitle: Text(user.id),
                  );
                },
              ),
            ),
        },
      ),
    );
  }
}
