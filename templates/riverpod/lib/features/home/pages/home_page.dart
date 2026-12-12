import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/widgets/app_empty_view.dart';
import 'package:app_template/core/widgets/app_error_view.dart';
import 'package:app_template/core/widgets/app_loading_view.dart';
import 'package:app_template/l10n/app_localizations.dart';
import '../providers/home_provider.dart';
import '../widgets/message_list.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeProvider);
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).homeTitle), centerTitle: true),
      body: state.when(
        data: (data) => data.items.isEmpty
            ? const AppEmptyView()
            : RefreshIndicator(
                onRefresh: ref.read(homeProvider.notifier).refresh,
                child: MessageList(items: data.items),
              ),
        loading: () => const AppLoadingView(),
        error: (error, _) => AppErrorView(
          error: error,
          onRetry: () => ref.invalidate(homeProvider),
        ),
      ),
    );
  }
}
