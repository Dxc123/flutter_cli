import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/core/widgets/app_empty_view.dart';
import 'package:app_template/core/widgets/app_error_view.dart';
import 'package:app_template/core/widgets/app_loading_view.dart';
import 'package:app_template/l10n/locale_keys.dart';
import '../controllers/message_controller.dart';
import '../widgets/message_list.dart';

class MessageView extends GetView<MessageController> {
  const MessageView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(LocaleKeys.messageTitle.tr), centerTitle: true),
      body: controller.obx(
        (state) => RefreshIndicator(
          onRefresh: controller.refreshMessages,
          child: MessageList(items: state!.items),
        ),
        onLoading: const AppLoadingView(),
        onEmpty: const AppEmptyView(),
        onError: (kind) => AppErrorView(kind: kind, onRetry: controller.refreshMessages),
      ),
    );
  }
}
