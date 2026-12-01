import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/network/api_client.dart';
import 'core/settings/app_settings.dart';
import 'core/storage/local_catalog_store.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/rentals/data/rest_rentals_repository.dart';
import 'features/auth/data/rest_auth_repository.dart';
import 'features/catalog/data/catalog_api_config.dart';
import 'features/catalog/data/catalog_repository.dart';
import 'features/catalog/data/demo_catalog_repository.dart';
import 'features/catalog/data/offline_first_catalog_repository.dart';
import 'features/catalog/data/rest_catalog_repository.dart';
import 'features/catalog/presentation/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final apiClient = ApiClient(baseUrl: CatalogApiConfig.baseUrl);
  final savedToken = preferences.getString('usus_jwt_token');
  if (savedToken != null && savedToken.isNotEmpty) {
    apiClient.setAccessToken(savedToken);
  }

  final store = LocalCatalogStore(preferences: preferences);
  final catalogRepository = OfflineFirstCatalogRepository(
    remote: RestCatalogRepository(
      baseUrl: CatalogApiConfig.baseUrl,
      getJson: apiClient.getJson,
      deleteJson: apiClient.deleteJson,
      postJson: apiClient.postJson,
    ),
    localStore: store,
  );

  final authRepository = RestAuthRepository(
    apiClient: apiClient,
    preferences: preferences,
  );

  runApp(
    UsusApp(
      auth: authRepository,
      initialAccount: authRepository.savedProfile,
      rentalsFor: (account) => RestRentalsRepository(apiClient, store, account),
      catalogRepository: catalogRepository,
      preferences: preferences,
    ),
  );
}

class UsusApp extends StatefulWidget {
  const UsusApp({
    super.key,
    required this.auth,
    this.catalogRepository,
    this.rentalsFor,
    this.initialAccount,
    this.preferences,
  });

  final AccountProfile? initialAccount;
  final RestRentalsRepository Function(String)? rentalsFor;
  final AuthRepository auth;
  final CatalogRepository? catalogRepository;
  final SharedPreferences? preferences;

  @override
  State<UsusApp> createState() => _UsusAppState();
}

class _UsusAppState extends State<UsusApp> {
  late final _settings = AppSettings(widget.preferences);
  late final CatalogRepository _catalog =
      widget.catalogRepository ?? DemoCatalogRepository();

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _settings,
    child: HomePage(
      repository: _catalog,
      auth: widget.auth,
      initialAccount: widget.initialAccount,
      settings: _settings,
      rentalsFor: widget.rentalsFor,
    ),
    builder: (context, home) => MaterialApp(
      title: 'Usus | Renta lo que necesitas',
      debugShowCheckedModeBanner: false,
      locale: const Locale('es', 'MX'),
      supportedLocales: const [Locale('es', 'MX')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _settings.darkMode ? ThemeMode.dark : ThemeMode.light,
      home: home,
    ),
  );
}
