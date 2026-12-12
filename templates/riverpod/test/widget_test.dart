import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_template/app/app.dart';
import 'package:app_template/core/config/app_config.dart';
import 'package:app_template/core/storage/preferences_provider.dart';
import 'package:app_template/core/storage/storage_keys.dart';
import 'package:app_template/l10n/app_localizations_en.dart';

import 'support/memory_settings_store.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('未配置 API_BASE_URL 时停留在启动页并给出提示', (tester) async {
    // 冒烟测试不走 bootstrap：通过 ProviderScope overrides 替换依赖
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvironmentProvider.overrideWithValue(
            const AppEnvironment(flavor: 'test', apiBaseUrl: ''),
          ),
          preferencesProvider.overrideWithValue(
            MemorySettingsStore({StorageKeys.locale: 'en'}),
          ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppLocalizationsEn().startupNotConfigured), findsOneWidget);
  });
}
