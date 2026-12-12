// #db-only
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/database/isar_provider.dart';
import 'datasources/message_local_data_source.dart';

final messageLocalDataSourceProvider = Provider<MessageLocalDataSource>(
  (ref) => MessageLocalDataSource(ref.watch(isarProvider)),
);
