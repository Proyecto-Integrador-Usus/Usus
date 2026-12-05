import 'package:flutter/material.dart';

import '../../../core/format/money.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/file_download.dart';
import '../../../core/validation/form_validators.dart';
import '../../auth/data/auth_repository.dart';
import '../../cart/data/cart_controller.dart';
import '../../catalog/domain/rental_product.dart';
import '../../catalog/presentation/product_photo.dart';
import '../../rentals/data/rentals_controller.dart';
import '../../rentals/presentation/shipment_tracking_page.dart';

enum _Section {
  profile('Mi perfil', Icons.person_outline_rounded),
  favorites('Favoritos', Icons.favorite_border_rounded),
  listings('Lo que puse en renta', Icons.storefront_outlined),
  ownerRentals('Mis artículos que otros rentaron', Icons.assignment_return_outlined),
  analytics('Analítica y gráficas', Icons.bar_chart_rounded),
  ownerReports('Reportes recibidos', Icons.report_problem_outlined),
  admin('Panel Administrador', Icons.admin_panel_settings_outlined),
  history('Lo que pedí en renta', Icons.history_rounded),
  coupons('Cupones', Icons.confirmation_number_outlined),
  billing('Facturación', Icons.receipt_long_outlined),
  settings('Configuración', Icons.tune_rounded),
  help('Ayuda', Icons.support_agent_rounded),
  faq('Preguntas frecuentes', Icons.quiz_outlined),
  terms('Términos y condiciones', Icons.description_outlined),
  about('Acerca de', Icons.info_outline_rounded);

  const _Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.account,
    this.cartAction,
    required this.settings,
    required this.rentals,
    required this.products,
    required this.loadMyProducts,
    required this.onEdit,
    required this.onDelete,
    required this.favorites,
    required this.onRemoveFavorite,
    required this.onOpenProduct,
    required this.onSortChanged,
    this.initialSection,
    this.onSectionChanged,
    this.onUpdateProfile,
  });

  final AccountProfile account;
  final Widget? cartAction;
  final AppSettings settings;
  final RentalsController rentals;
  final List<RentalProduct> products;
  final Future<List<RentalProduct>> Function() loadMyProducts;
  final Future<bool> Function(RentalProduct) onEdit;
  final Future<void> Function(RentalProduct) onDelete;
  final Set<String> favorites;
  final ValueChanged<RentalProduct> onRemoveFavorite;
  final ValueChanged<RentalProduct> onOpenProduct;
  final ValueChanged<String> onSortChanged;
  final String? initialSection;
  final ValueChanged<String>? onSectionChanged;
  final Future<AccountProfile> Function(AccountProfile)? onUpdateProfile;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  _Section _section = _Section.profile;

  Future<List<RentalProduct>>? _listings;
  Map<String, dynamic>? _analyticsSummary;
  bool _analyticsLoading = false;
  String? _analyticsError;
  int _analyticsStamp = 0;

  List<Map<String, dynamic>> _ownerReports = const [];
  bool _reportsLoading = false;
  String? _reportsError;

  Map<String, dynamic>? _couponStatus;
  bool _couponLoading = false;

  Map<String, dynamic>? _adminOverview;
  Map<String, dynamic>? _adminAnalytics;
  bool _adminLoading = false;
  String? _adminError;
  int _adminStamp = 0;

  late AccountProfile _profile = widget.account;
  bool _editingProfile = false;
  bool _savingProfile = false;
  final _profileFormKey = GlobalKey<FormState>();
  late final TextEditingController _firstNameCtrl = TextEditingController(
    text: widget.account.firstName,
  );
  late final TextEditingController _lastNameCtrl = TextEditingController(
    text: widget.account.lastName,
  );
  late final TextEditingController _addressCtrl = TextEditingController(
    text: widget.account.address,
  );

  final TextEditingController _chatController = TextEditingController();
  bool _chatSending = false;
  final List<({bool isUser, String text})> _chatMessages = [
    (
      isUser: false,
      text:
          'Hola, soy el asistente virtual de Usus. Pregúntame sobre rentas, envíos, cupones de \$50 MXN, pagos, reportes o cómo publicar artículos.',
    ),
  ];
  List<String> _chatSuggestions = const [
    '¿Cómo rentar un artículo?',
    'Cupones de descuento',
    '¿Cómo reporto un problema?',
    '¿Cómo publicar un artículo?',
  ];

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _addressCtrl.dispose();
    _chatController.dispose();
    super.dispose();
  }

  Future<void> _saveProfileChanges() async {
    if (_savingProfile) return;
    if (!(_profileFormKey.currentState?.validate() ?? false)) return;
    final updater = widget.onUpdateProfile;
    if (updater == null) return;
    setState(() => _savingProfile = true);
    try {
      final updated = await updater(
        AccountProfile(
          _firstNameCtrl.text.trim(),
          _lastNameCtrl.text.trim(),
          _profile.email,
          _addressCtrl.text.trim(),
          userId: _profile.userId,
          role: _profile.role,
        ),
      );
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _editingProfile = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Datos personales actualizados.'),
          duration: Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar: $e')),
      );
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final target = _Section.values
        .where((s) => s.name == widget.initialSection)
        .firstOrNull;
    if (widget.account.isAdmin &&
        (target == null ||
            (target != _Section.admin &&
                target != _Section.profile &&
                target != _Section.settings))) {
      _section = _Section.admin;
      _loadAdmin();
      return;
    }
    if (target != null && target != _Section.profile) {
      _section = target;
      if (target == _Section.listings) _listings = widget.loadMyProducts();
      if (target == _Section.ownerRentals) widget.rentals.loadOwnerRentals();
      if (target == _Section.analytics) _loadAnalytics();
      if (target == _Section.ownerReports) _loadOwnerReports();
      if (target == _Section.coupons) _loadCoupon();
      if (target == _Section.admin && widget.account.isAdmin) _loadAdmin();
    }
  }

  void _select(_Section section) {
    setState(() {
      _section = section;
      if (section == _Section.listings) _listings = widget.loadMyProducts();
      if (section == _Section.ownerRentals) widget.rentals.loadOwnerRentals();
      if (section == _Section.analytics) _loadAnalytics();
      if (section == _Section.ownerReports) _loadOwnerReports();
      if (section == _Section.coupons) _loadCoupon();
      if (section == _Section.admin && widget.account.isAdmin) _loadAdmin();
    });
    widget.onSectionChanged?.call(section.name);
  }

  Uri _apiUri(String baseUrl, String path) =>
      Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$path');

  Future<void> _loadAnalytics({bool sync = false}) async {
    final remote = widget.rentals.remote;
    if (remote == null || _analyticsLoading) return;
    setState(() {
      _analyticsLoading = true;
      _analyticsError = null;
    });
    try {
      final uri = _apiUri(
        remote.client.baseUrl,
        sync ? 'analytics/sync' : 'analytics/summary',
      );
      final data = sync
          ? await remote.client.postJson(uri, const {})
          : await remote.client.getJson(uri);
      if (!mounted) return;
      setState(() {
        _analyticsSummary = data is Map<String, dynamic> ? data : null;
        _analyticsStamp = DateTime.now().millisecondsSinceEpoch;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _analyticsError = e.toString());
    } finally {
      if (mounted) setState(() => _analyticsLoading = false);
    }
  }

  Future<void> _loadOwnerReports() async {
    final remote = widget.rentals.remote;
    if (remote == null || _reportsLoading) return;
    setState(() {
      _reportsLoading = true;
      _reportsError = null;
    });
    try {
      final uri = _apiUri(remote.client.baseUrl, 'reports/owner');
      final data = await remote.client.getJson(uri);
      if (!mounted) return;
      final list = data is List
          ? data.whereType<Map<String, dynamic>>().toList()
          : <Map<String, dynamic>>[];
      setState(() => _ownerReports = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _reportsError = e.toString());
    } finally {
      if (mounted) setState(() => _reportsLoading = false);
    }
  }

  Future<void> _loadCoupon() async {
    final remote = widget.rentals.remote;
    if (remote == null || _couponLoading) return;
    setState(() => _couponLoading = true);
    try {
      final uri = _apiUri(remote.client.baseUrl, 'coupons/me');
      final data = await remote.client.getJson(uri);
      if (!mounted) return;
      if (data is Map<String, dynamic>) {
        setState(() => _couponStatus = data);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _couponLoading = false);
    }
  }

  Future<void> _sendChat(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _chatSending) return;
    _chatController.clear();
    setState(() {
      _chatMessages.add((isUser: true, text: text));
      _chatSending = true;
    });
    final remote = widget.rentals.remote;
    if (remote == null) {
      setState(() {
        _chatMessages.add((
          isUser: false,
          text:
              'Puedo ayudarte con rentas, envíos, cupones de \$50 MXN, pagos, reportes o publicación de artículos. Conéctate al servidor para respuestas completas.',
        ));
        _chatSending = false;
      });
      return;
    }
    try {
      final uri = _apiUri(remote.client.baseUrl, 'support/chat');
      final res = await remote.client.postJson(uri, {'message': text});
      if (!mounted) return;
      if (res is Map<String, dynamic>) {
        final reply = '${res['reply'] ?? ''}';
        final suggestions = (res['suggestions'] as List?)
            ?.whereType<String>()
            .toList();
        setState(() {
          if (reply.isNotEmpty) {
            _chatMessages.add((isUser: false, text: reply));
          }
          if (suggestions != null && suggestions.isNotEmpty) {
            _chatSuggestions = suggestions;
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _chatMessages.add((
          isUser: false,
          text: 'No pude consultar al asistente en este momento. Intenta de nuevo.',
        ));
      });
    } finally {
      if (mounted) setState(() => _chatSending = false);
    }
  }

  Future<void> _loadAdmin() async {
    final remote = widget.rentals.remote;
    if (remote == null || _adminLoading) return;
    setState(() {
      _adminLoading = true;
      _adminError = null;
    });
    try {
      final uri = _apiUri(remote.client.baseUrl, 'admin/overview');
      final data = await remote.client.getJson(uri);
      if (!mounted) return;
      setState(() {
        _adminOverview = data is Map<String, dynamic> ? data : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _adminError = e.toString());
    } finally {
      if (mounted) setState(() => _adminLoading = false);
    }
  }

  Future<void> _syncAdminAnalytics() async {
    final remote = widget.rentals.remote;
    if (remote == null || _adminLoading) return;
    setState(() {
      _adminLoading = true;
      _adminError = null;
    });
    try {
      final uri = _apiUri(remote.client.baseUrl, 'admin/analytics/sync');
      final data = await remote.client.postJson(uri, const {});
      if (!mounted) return;
      setState(() {
        _adminAnalytics = data is Map<String, dynamic> ? data : null;
        _adminStamp = DateTime.now().millisecondsSinceEpoch;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _adminError = e.toString());
    } finally {
      if (mounted) setState(() => _adminLoading = false);
    }
  }

  Future<void> _updateAdminReport(int reportId, String estado) async {
    final remote = widget.rentals.remote;
    if (remote == null) return;
    try {
      final uri = _apiUri(remote.client.baseUrl, 'admin/reports/$reportId');
      await remote.client.patchJson(uri, {'estado': estado});
      await _loadAdmin();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo actualizar el reporte: $e')),
      );
    }
  }

  Future<void> _downloadExport(String fileName, {bool admin = false}) async {
    final remote = widget.rentals.remote;
    if (remote == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final prefix = admin ? 'admin/analytics/exports' : 'analytics/exports';
      final stamp = admin ? _adminStamp : _analyticsStamp;
      final uri = _apiUri(
        remote.client.baseUrl,
        '$prefix/$fileName?t=$stamp',
      );
      final token = remote.client.accessToken;
      final msg = await downloadExportFile(
        uri.toString(),
        fileName,
        headers: (token != null && token.isNotEmpty)
            ? {'Authorization': 'Bearer $token'}
            : null,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('No se pudo descargar $fileName: $e'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final menu = _ProfileMenu(
      selected: _section,
      isAdmin: widget.account.isAdmin,
      onSelect: (section) {
        if (!wide) Navigator.pop(context);
        _select(section);
      },
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.brandPanel,
        foregroundColor: AppColors.white,
        leading: wide
            ? const BackButton()
            : Builder(
                builder: (context) => IconButton(
                  tooltip: 'Menú del perfil',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                ),
              ),
        title: const Text(
          'Mi cuenta',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (_section == _Section.favorites && widget.cartAction != null)
            widget.cartAction!,
          IconButton(
            tooltip: 'Actualizar información',
            color: AppColors.white,
            onPressed: () {
              setState(() {
                if (_section == _Section.listings) {
                  _listings = widget.loadMyProducts();
                } else if (_section == _Section.ownerRentals) {
                  widget.rentals.loadOwnerRentals();
                } else if (_section == _Section.analytics) {
                  _loadAnalytics();
                } else if (_section == _Section.ownerReports) {
                  _loadOwnerReports();
                } else if (_section == _Section.coupons) {
                  _loadCoupon();
                } else if (_section == _Section.admin && widget.account.isAdmin) {
                  _loadAdmin();
                } else {
                  widget.rentals.refresh();
                }
              });
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Volver al inicio',
            color: AppColors.mustard,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.home_outlined),
          ),
        ],
      ),
      drawer: wide ? null : Drawer(child: SafeArea(child: menu)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (wide) ...[
                  SizedBox(width: 248, child: menu),
                  VerticalDivider(
                    width: 1,
                    color: context.colors.outlineVariant,
                  ),
                ],
                Expanded(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([
                      widget.settings,
                      widget.rentals,
                    ]),
                    builder: (context, _) => ListView(
                      key: ValueKey(_section),
                      padding: EdgeInsets.all(wide ? 32 : 16),
                      children: [
                        if (_section == _Section.profile)
                          _identity(context)
                        else
                          Text(
                            _section.label,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        const SizedBox(height: 20),
                        _sectionBody(context),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _identity(BuildContext context) {
    final account = _profile;
    final initials = [account.firstName, account.lastName]
        .where((name) => name.trim().isNotEmpty)
        .map((name) => name.trim().characters.first.toUpperCase())
        .join();
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: context.brandPanel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 29,
            backgroundColor: AppColors.mustard,
            foregroundColor: AppColors.espresso,
            child: Text(
              initials,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MI PERFIL',
                  style: TextStyle(
                    color: AppColors.mustard,
                    letterSpacing: 1.2,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${account.firstName} ${account.lastName}',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(color: AppColors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _deleting = false;

  Future<void> _confirmDelete(RentalProduct product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar publicación?'),
        content: Text('Se eliminará «${product.name}». Las rentas ya registradas se conservan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar eliminación')),
        ],
      ),
    );
    if (!mounted || confirmed != true || _deleting) return;
    setState(() => _deleting = true);
    try {
      await widget.onDelete(product);
      if (!mounted) return;
      _listings = widget.loadMyProducts();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Publicación eliminada')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar la publicación. Intenta de nuevo.')),
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Widget _sectionBody(BuildContext context) {
    final account = _profile;
    final orders = widget.rentals.orders;
    switch (_section) {
      case _Section.profile:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Panel(
              title: 'Datos personales y de contacto',
              children: [
                if (!_editingProfile) ...[
                  ListTile(
                    leading: const Icon(Icons.alternate_email_rounded),
                    title: const Text('Correo electrónico'),
                    subtitle: Text(account.email),
                  ),
                  ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: const Text('Dirección registrada'),
                    subtitle: Text(account.address),
                    trailing: widget.onUpdateProfile == null
                        ? null
                        : IconButton(
                            tooltip: 'Editar datos personales',
                            onPressed: () {
                              _firstNameCtrl.text = account.firstName;
                              _lastNameCtrl.text = account.lastName;
                              _addressCtrl.text = account.address;
                              setState(() => _editingProfile = true);
                            },
                            icon: const Icon(Icons.edit_outlined),
                          ),
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Form(
                      key: _profileFormKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _firstNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nombre(s)',
                            ),
                            validator: (v) => FormValidators.personName(
                              v,
                              fieldName: 'nombre',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _lastNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Apellidos',
                            ),
                            validator: (v) => FormValidators.personName(
                              v,
                              fieldName: 'apellido',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _addressCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Dirección registrada',
                            ),
                            validator: (v) =>
                                FormValidators.address(v, minLength: 8),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed:
                                    _savingProfile ? null : _saveProfileChanges,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.mustard,
                                  foregroundColor: AppColors.espresso,
                                ),
                                icon: const Icon(Icons.save_outlined, size: 18),
                                label: Text(
                                  _savingProfile
                                      ? 'Guardando...'
                                      : 'Guardar cambios',
                                ),
                              ),
                              OutlinedButton(
                                onPressed: _savingProfile
                                    ? null
                                    : () =>
                                        setState(() => _editingProfile = false),
                                child: const Text('Cancelar'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (!account.isAdmin) ...[
              const SizedBox(height: 16),
              _Panel(
                title: 'Mi actividad',
                children: [
                  _link(
                    _Section.favorites,
                    widget.favorites.length == 1
                        ? '1 artículo guardado'
                        : '${widget.favorites.length} artículos guardados',
                  ),
                  _link(
                    _Section.history,
                    orders.length == 1
                        ? '1 renta registrada'
                        : '${orders.length} rentas registradas',
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.onSurface,
                ),
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Cerrar sesión'),
              ),
            ),
          ],
        );
      case _Section.favorites:
        final products = widget.products
            .where((p) => widget.favorites.contains(p.id))
            .toList();
        if (products.isEmpty) {
          return const _Empty(
            Icons.favorite_border_rounded,
            'Aún no tienes favoritos',
            'Toca el corazón de un artículo en el catálogo para guardarlo aquí.',
          );
        }
        return _Panel(
          children: [
            for (final product in products)
              ListTile(
                leading: Icon(product.imageIcon),
                title: Text(product.name),
                subtitle: Text('${pesos(product.pricePerDay)} por día'),
                onTap: () => widget.onOpenProduct(product),
                trailing: IconButton(
                  tooltip: 'Quitar de favoritos',
                  icon: const Icon(Icons.favorite_rounded),
                  onPressed: () =>
                      setState(() => widget.onRemoveFavorite(product)),
                ),
              ),
          ],
        );
      case _Section.listings:
        return FutureBuilder<List<RentalProduct>>(
          future: _listings,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Column(
                children: [
                  const Text('No se pudieron cargar tus publicaciones.'),
                  TextButton(
                    onPressed: () => _select(_Section.listings),
                    child: const Text('Reintentar'),
                  ),
                ],
              );
            }
            final products = snapshot.requireData;
            if (products.isEmpty) {
              return const _Empty(
                Icons.storefront_outlined,
                'Aún no tienes publicaciones',
                'Los artículos que publiques aparecerán aquí.',
              );
            }
            return LayoutBuilder(
              builder: (context, bounds) {
                final columns = bounds.maxWidth >= 580 ? 2 : 1;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final product in products)
                      SizedBox(
                        width: (bounds.maxWidth - 12 * (columns - 1)) / columns,
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                height: 140,
                                child: ProductPhoto(
                                  product.imageUrl,
                                  placeholder: Center(
                                    child: Icon(product.imageIcon, size: 40),
                                  ),
                                ),
                              ),
                              ListTile(
                                title: Text(product.name),
                                subtitle: Text(
                                  "${pesos(product.pricePerDay)} por día · ${product.isAvailable ? 'Disponible' : 'No disponible'}\n${product.location}",
                                ),
                              ),
                              Wrap(
                                alignment: WrapAlignment.end,
                                children: [
                                  TextButton(
                                    onPressed: () =>
                                        widget.onOpenProduct(product),
                                    child: const Text('Ver publicación'),
                                  ),
                                  TextButton.icon(
                                    onPressed: _deleting ? null : () => _confirmDelete(product),
                                    icon: const Icon(Icons.delete_outline),
                                    label: const Text('Eliminar'),
                                  ),
                                  TextButton.icon(
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('Editar'),
                                    onPressed: () async {
                                      if (await widget.onEdit(product) &&
                                          mounted) {
                                        _select(_Section.listings);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        );
      case _Section.ownerRentals:
        return ListenableBuilder(
          listenable: widget.rentals,
          builder: (context, _) {
            if (widget.rentals.ownerLoading) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            if (widget.rentals.ownerError != null) {
              return _Empty(
                Icons.cloud_off_rounded,
                'No pudimos cargar tus artículos rentados',
                widget.rentals.ownerError!,
              );
            }
            final ownerItems = widget.rentals.ownerRentals;
            if (ownerItems.isEmpty) {
              return const _Empty(
                Icons.assignment_return_outlined,
                'Aún no te han rentado artículos',
                'Cuando un cliente rente tus publicaciones, aquí podrás despachar y confirmar devoluciones.',
              );
            }
            String fmtDate(DateTime d) =>
                '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
            String fmtTime(DateTime? d) => d == null
                ? 'Pendiente'
                : '${fmtDate(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Rentas de mis artículos (${ownerItems.length})',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                for (final item in ownerItems) ...[
                  Builder(
                    builder: (context) {
                      final product = widget.products
                          .where(
                            (p) =>
                                p.id == item.idArticulo.toString() ||
                                p.name == item.articuloNombre,
                          )
                          .firstOrNull;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        color: context.colors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: context.colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  width: 78,
                                  height: 78,
                                  child: product != null
                                      ? ProductPhoto(
                                          product.imageUrl,
                                          placeholder: Container(
                                            color: context
                                                .colors
                                                .surfaceContainerLow,
                                            child: Icon(
                                              product.imageIcon,
                                              size: 32,
                                            ),
                                          ),
                                        )
                                      : Container(
                                          color: context.colors.surfaceContainerLow,
                                          child: const Icon(
                                            Icons.inventory_2_outlined,
                                            size: 32,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${item.articuloNombre} (x${item.cantidad})',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                        Chip(label: Text(item.folio)),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Cliente: ${item.clienteNombre} · ${pesos(item.montoTotal)}\n'
                                      'Periodo: ${fmtDate(item.fechaInicio)} al ${fmtDate(item.fechaFin)} '
                                      '(Devolución prevista: ${fmtDate(item.fechaFin)})\n'
                                      'Modalidad: ${item.tipoEnvio == 'domicilio' ? 'Envío a domicilio' : 'Recolección en persona'} · Estado: ${item.envioEstado}\n'
                                      'Despacho: ${fmtTime(item.fechaEnvio)} · Entrega: ${fmtTime(item.fechaEntrega)}\n'
                                      'Inicio devolución: ${fmtTime(item.fechaInicioDevolucion)}'
                                      '${item.guiaDevolucion.isNotEmpty ? ' (Guía: ${item.guiaDevolucion})' : ''}'
                                      ' · Recibido de vuelta: ${fmtTime(item.fechaDevolucionRecibida)}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: context.colors.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    if (item.idEnvio != null &&
                                        item.envioEstado == 'preparando')
                                      FilledButton.icon(
                                        onPressed: () => widget.rentals
                                            .transitionOwnerShipment(
                                          item,
                                          item.tipoEnvio == 'domicilio'
                                              ? 'en_camino'
                                              : 'listo_para_recoger',
                                        ),
                                        icon: const Icon(
                                          Icons.local_shipping_outlined,
                                          size: 18,
                                        ),
                                        label: Text(
                                          item.tipoEnvio == 'domicilio'
                                              ? 'Despachar'
                                              : 'Listo para recoger',
                                        ),
                                      )
                                    else if (item.idEnvio != null &&
                                        item.envioEstado == 'devolucion_en_camino')
                                      FilledButton.icon(
                                        onPressed: () => widget.rentals
                                            .transitionOwnerShipment(
                                          item,
                                          'devolucion_recibida',
                                        ),
                                        icon: const Icon(
                                          Icons.assignment_turned_in_outlined,
                                          size: 18,
                                        ),
                                        label: const Text(
                                          'Confirmar devolución recibida',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            );
          },
        );
      case _Section.analytics:
        final remote = widget.rentals.remote;
        if (remote == null) {
          return const _Empty(
            Icons.bar_chart_rounded,
            'Analítica disponible con conexión activa',
            'Inicia sesión con conexión al servidor para consultar tus estadísticas y gráficas de ingresos.',
          );
        }
        final summary = _analyticsSummary;
        final totalRentas = summary?['total_rentas'] ?? 0;
        final ingresos = (summary?['ingresos_totales'] as num?)?.toDouble() ?? 0;
        final charts = (summary?['charts'] as List?)
                ?.whereType<String>()
                .where((c) => c != 'tendencia_mensual.png')
                .toList() ??
            const <String>[];
        final baseUrl = remote.client.baseUrl.replaceFirst(RegExp(r'/+$'), '');
        final token = remote.client.accessToken;
        final authHeaders = (token != null && token.isNotEmpty)
            ? {'Authorization': 'Bearer $token'}
            : null;
        const descriptions = <String, String>{
          'ingresos_por_zona.png':
              'Compara los ingresos generados por tus artículos en las tres zonas (Norte, Centro y Sur).',
          'rentas_por_categoria.png':
              'Muestra qué categorías de tus publicaciones tienen mayor demanda.',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Panel(
              title: 'Resumen de tus ingresos y rentas',
              children: [
                if (_analyticsLoading) const LinearProgressIndicator(),
                if (_analyticsError != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _analyticsError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rentas activas/finalizadas: $totalRentas',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Ingresos totales: ${pesos(ingresos)}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _analyticsLoading
                                ? null
                                : () => _loadAnalytics(sync: true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.mustard,
                              foregroundColor: AppColors.espresso,
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Sincronizar y generar gráficas'),
                          ),
                          OutlinedButton.icon(
                            onPressed: (_analyticsLoading || charts.isEmpty)
                                ? null
                                : () => _downloadExport('resumen_analitica.json'),
                            icon: const Icon(Icons.data_object_rounded, size: 18),
                            label: const Text('Descargar JSON'),
                          ),
                          OutlinedButton.icon(
                            onPressed: (_analyticsLoading || charts.isEmpty)
                                ? null
                                : () => _downloadExport('ingresos_por_zona.csv'),
                            icon: const Icon(Icons.table_chart_outlined, size: 18),
                            label: const Text('Descargar CSV'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (charts.isEmpty)
              const _Empty(
                Icons.insights_outlined,
                'Aún no hay gráficas generadas',
                'Presiona "Sincronizar y generar gráficas" para actualizar tus estadísticas y reportes.',
              )
            else
              for (final chartName in charts) ...[
                _Panel(
                  title: chartName.replaceAll('.png', '').replaceAll('_', ' ').toUpperCase(),
                  children: [
                    if (descriptions.containsKey(chartName))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Text(descriptions[chartName]!),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          '$baseUrl/analytics/charts/$chartName?t=$_analyticsStamp',
                          headers: authHeaders,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('No se pudo cargar la gráfica.'),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
          ],
        );
      case _Section.ownerReports:
        if (widget.rentals.remote == null) {
          return const _Empty(
            Icons.report_problem_outlined,
            'Reportes privados del arrendador',
            'Inicia sesión con conexión activa para consultar los reportes recibidos sobre tus artículos.',
          );
        }
        if (_reportsLoading) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          );
        }
        if (_reportsError != null) {
          return _Empty(
            Icons.cloud_off_rounded,
            'No pudimos cargar tus reportes',
            _reportsError!,
          );
        }
        if (_ownerReports.isEmpty) {
          return const _Empty(
            Icons.verified_user_outlined,
            'Sin reportes en tus artículos',
            'Cuando un arrendatario levante un reporte sobre alguno de tus artículos, aparecerá aquí de forma privada.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final rep in _ownerReports)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                color: context.colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: context.colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${rep['articulo_titulo'] ?? 'Artículo'} · Folio #${rep['id_renta']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Chip(label: Text('${rep['estado'] ?? 'abierto'}')),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Motivo: ${rep['tipo'] ?? 'Incidencia'} · Zona ${rep['zona'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text('${rep['descripcion'] ?? ''}'),
                      const SizedBox(height: 6),
                      Text(
                        'Reportado por: ${rep['reportante_nombre'] ?? ''} ${rep['reportante_apellido'] ?? ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      case _Section.admin:
        final remote = widget.rentals.remote;
        if (!account.isAdmin || remote == null) {
          return const _Empty(
            Icons.admin_panel_settings_outlined,
            'Panel exclusivo de administrador',
            'Inicia sesión con una cuenta con rol administrador para ver el estado global.',
          );
        }
        final ov = _adminOverview;
        final totals = ov?['totals'] as Map<String, dynamic>? ?? const {};
        final nodes = (ov?['nodes'] as List?)?.whereType<Map<String, dynamic>>().toList() ??
            const <Map<String, dynamic>>[];
        final zones = (ov?['zones'] as List?)?.whereType<Map<String, dynamic>>().toList() ??
            const <Map<String, dynamic>>[];
        final reports = (ov?['reports'] as List?)?.whereType<Map<String, dynamic>>().toList() ??
            const <Map<String, dynamic>>[];
        final mongo = ov?['mongo'] as Map<String, dynamic>? ?? const {};
        final charts = (_adminAnalytics?['charts'] as List?)?.whereType<String>().toList() ??
            const <String>[];
        final baseUrl = remote.client.baseUrl.replaceFirst(RegExp(r'/+$'), '');
        final token = remote.client.accessToken;
        final authHeaders = (token != null && token.isNotEmpty)
            ? {'Authorization': 'Bearer $token'}
            : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_adminLoading) const LinearProgressIndicator(),
            if (_adminError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _adminError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            _Panel(
              title: 'Totales globales del sistema',
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _AdminKpi('Usuarios', '${totals['total_usuarios'] ?? 0}'),
                      _AdminKpi('Artículos', '${totals['total_articulos'] ?? 0}'),
                      _AdminKpi('Rentas totales', '${totals['total_rentas'] ?? 0}'),
                      _AdminKpi('Rentas activas', '${totals['rentas_activas'] ?? 0}'),
                      _AdminKpi(
                        'Ingresos globales',
                        pesos((totals['ingresos_totales'] as num?)?.toDouble() ?? 0),
                      ),
                      _AdminKpi('Pagos', '${totals['total_pagos'] ?? 0}'),
                      _AdminKpi('Reseñas', '${totals['total_resenas'] ?? 0}'),
                      _AdminKpi(
                        'Reportes abiertos',
                        '${totals['reportes_abiertos'] ?? 0} / ${totals['total_reportes'] ?? 0}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Panel(
              title: 'Estado del clúster 2+1 y MongoDB',
              children: [
                ListTile(
                  leading: Icon(
                    Icons.storage_rounded,
                    color: mongo['status'] == 'online'
                        ? const Color(0xFF2A9D8F)
                        : Theme.of(context).colorScheme.error,
                  ),
                  title: Text('MongoDB analítico: ${mongo['status'] ?? 'desconocido'}'),
                  subtitle: Text(
                    'Snapshots: ${mongo['analytics_snapshots'] ?? 0} · Cupones rastreados: ${mongo['coupons_tracked'] ?? 0} (desbloqueados: ${mongo['coupons_unlocked'] ?? 0})',
                  ),
                ),
                if (nodes.isEmpty)
                  const ListTile(
                    leading: Icon(Icons.dns_outlined),
                    title: Text('Nodos Patroni no disponibles en este momento'),
                  )
                else
                  for (final node in nodes)
                    ListTile(
                      leading: Icon(
                        Icons.dns_rounded,
                        color: node['state'] == 'running' || node['state'] == 'streaming'
                            ? const Color(0xFF2A9D8F)
                            : Colors.amber,
                      ),
                      title: Text('${node['name']} (${node['role']})'),
                      subtitle: Text(
                        '${node['host']}:${node['port']} · Estado: ${node['state']} · Timeline: ${node['timeline'] ?? '-'} · Lag: ${node['lag'] ?? 0}',
                      ),
                    ),
              ],
            ),
            const SizedBox(height: 16),
            _Panel(
              title: 'Fragmentación y operación por zona',
              children: [
                for (final z in zones)
                  ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text('Zona ${z['zona']}'),
                    subtitle: Text(
                      '${z['articulos']} artículos · ${z['rentas']} rentas',
                    ),
                    trailing: Text(
                      pesos((z['ingresos'] as num?)?.toDouble() ?? 0),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Panel(
              title: 'Gráficas globales del sistema',
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _adminLoading ? null : _syncAdminAnalytics,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.mustard,
                          foregroundColor: AppColors.espresso,
                        ),
                        icon: const Icon(Icons.insights_rounded, size: 18),
                        label: const Text('Generar gráficas globales'),
                      ),
                      OutlinedButton.icon(
                        onPressed: (_adminLoading || charts.isEmpty)
                            ? null
                            : () => _downloadExport(
                                'resumen_analitica.json',
                                admin: true,
                              ),
                        icon: const Icon(Icons.data_object_rounded, size: 18),
                        label: const Text('JSON global'),
                      ),
                      OutlinedButton.icon(
                        onPressed: (_adminLoading || charts.isEmpty)
                            ? null
                            : () => _downloadExport(
                                'ingresos_por_zona.csv',
                                admin: true,
                              ),
                        icon: const Icon(Icons.table_chart_outlined, size: 18),
                        label: const Text('CSV global'),
                      ),
                    ],
                  ),
                ),
                for (final chartName in charts.where(
                  (c) => c != 'tendencia_mensual.png',
                ))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        '$baseUrl/admin/analytics/charts/$chartName?t=$_adminStamp',
                        headers: authHeaders,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Panel(
              title: 'Gestión de reportes (${reports.length})',
              children: [
                if (reports.isEmpty)
                  const ListTile(
                    title: Text('No hay reportes registrados en el sistema.'),
                  )
                else
                  for (final rep in reports)
                    ListTile(
                      title: Text(
                        '${rep['articulo_nombre'] ?? 'Artículo'} · ${rep['tipo']}',
                      ),
                      subtitle: Text(
                        '${rep['descripcion']}\nReportó: ${rep['reportante_nombre']} ${rep['reportante_apellido']} · Zona ${rep['zona']}',
                      ),
                      trailing: DropdownButton<String>(
                        value: ['abierto', 'en_revision', 'resuelto']
                                .contains(rep['estado'])
                            ? rep['estado'] as String
                            : 'abierto',
                        items: const [
                          DropdownMenuItem(value: 'abierto', child: Text('abierto')),
                          DropdownMenuItem(value: 'en_revision', child: Text('en_revision')),
                          DropdownMenuItem(value: 'resuelto', child: Text('resuelto')),
                        ],
                        onChanged: (val) {
                          if (val != null && rep['id_reporte'] is int) {
                            _updateAdminReport(rep['id_reporte'] as int, val);
                          }
                        },
                      ),
                    ),
              ],
            ),
          ],
        );
      case _Section.history:
        if (orders.isEmpty) {
          return const _Empty(
            Icons.history_rounded,
            'Tu historial de rentas está vacío',
            'Aquí podrás consultar cada renta y seguir su entrega.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final order in orders)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                color: context.colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: context.colors.outlineVariant),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ShipmentTrackingPage(
                        rentals: widget.rentals,
                        orderId: order.idRenta,
                        account: account,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 72,
                            height: 72,
                            child: order.items.isNotEmpty
                                ? ProductPhoto(
                                    order.items.first.product.imageUrl,
                                    placeholder: Container(
                                      color: context.colors.surfaceContainerLow,
                                      child: Icon(
                                        order.items.first.product.imageIcon,
                                        size: 30,
                                      ),
                                    ),
                                  )
                                : Container(
                                    color: context.colors.surfaceContainerLow,
                                    child: const Icon(Icons.local_shipping_outlined),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.items.map((item) => item.product.name).join(', '),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Folio #${order.idRenta} · ${order.estadoRenta}\n'
                                'Entrega: ${order.shipment.deliveryMethod.label} · ${pesos(order.totalAmount)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      case _Section.coupons:
        if (widget.rentals.remote == null) {
          return const _Empty(
            Icons.confirmation_number_outlined,
            'Sin cupones disponibles',
            'Actualmente no hay promociones activas para tu cuenta.',
          );
        }
        if (_couponLoading && _couponStatus == null) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          );
        }
        final st = _couponStatus;
        final secs = (st?['browsing_seconds'] as num?)?.toInt() ?? 0;
        final req = (st?['required_seconds'] as num?)?.toInt() ?? 600;
        final rem = (st?['remaining_seconds'] as num?)?.toInt() ?? req;
        final unlocked = st?['unlocked'] == true;
        final used = st?['used'] == true;
        final progress = (secs / req).clamp(0.0, 1.0);
        final remMin = (rem / 60).ceil();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Panel(
              title: 'Recompensa por tiempo navegando',
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        unlocked
                            ? (used
                                  ? 'Ya utilizaste tu cupón USUS50 de \$50 MXN.'
                                  : '¡Felicidades! Desbloqueaste tu cupón USUS50 de \$50 MXN para tu próxima renta.')
                            : 'Navega más de 10 minutos en Usus para recibir \$50 MXN de descuento en tu próxima renta (te faltan aprox. $remMin min).',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tiempo acumulado: ${(secs / 60).toStringAsFixed(1)} / ${(req / 60).toStringAsFixed(0)} min',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (unlocked) ...[
              const SizedBox(height: 16),
              Card(
                color: used ? context.colors.surface : AppColors.espresso,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppColors.mustard, width: 1.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.confirmation_number_rounded,
                        color: AppColors.mustard,
                        size: 36,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'USUS50 · \$50 MXN',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: used
                                    ? context.colors.onSurface
                                    : AppColors.mustard,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              used
                                  ? 'Cupón canjeado'
                                  : 'Aplícalo automáticamente al confirmar tu próxima renta en el carrito.',
                              style: TextStyle(
                                color: used
                                    ? context.colors.onSurfaceVariant
                                    : AppColors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Chip(label: Text(used ? 'Usado' : 'Disponible')),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      case _Section.billing:
        if (orders.isEmpty) {
          return const _Empty(
            Icons.receipt_long_outlined,
            'Aún no tienes comprobantes',
            'Cuando confirmes una renta, podrás consultar su desglose de pago aquí.',
          );
        }
        return _Panel(
          title: 'Comprobantes de renta',
          children: [
            for (final order in orders)
              ExpansionTile(
                title: Text(order.idRenta),
                subtitle: Text(
                  '${pesos(order.totalAmount)} · ${order.payment.estado}',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(order.payment.fechaPago),
                  ),
                  Text(
                    'Pago ${order.payment.idPago} · ${order.payment.metodoPago.label}',
                  ),
                  Text('Renta · ${pesos(order.rentalSubtotal)}'),
                  Text('Envío · ${pesos(order.shippingCost)}'),
                  Text(
                    'Depósito reembolsable por separado · ${pesos(order.depositTotal)}',
                  ),
                ],
              ),
          ],
        );
      case _Section.settings:
        final settings = widget.settings;
        return _Panel(
          title: 'Preferencias de este dispositivo',
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.dark_mode_outlined),
              title: const Text('Tema oscuro'),
              subtitle: const Text('Usar un fondo negro en toda la app.'),
              value: settings.darkMode,
              onChanged: settings.setDarkMode,
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: DropdownButtonFormField<String>(
                initialValue: settings.catalogSort,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Orden del catálogo',
                ),
                items: [
                  for (final sort in AppSettings.sortOptions)
                    DropdownMenuItem(value: sort, child: Text(sort)),
                ],
                onChanged: (value) {
                  if (value != null) widget.onSortChanged(value);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: DropdownButtonFormField<DeliveryMethod>(
                initialValue: settings.preferredDelivery,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Entrega para nuevos carritos',
                ),
                items: [
                  for (final method in DeliveryMethod.values)
                    DropdownMenuItem(value: method, child: Text(method.label)),
                ],
                onChanged: (value) {
                  if (value != null) settings.setPreferredDelivery(value);
                },
              ),
            ),
          ],
        );
      case _Section.help:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Panel(
              title: 'Asistente virtual Usus',
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final msg in _chatMessages)
                        Align(
                          alignment: msg.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            constraints: const BoxConstraints(maxWidth: 520),
                            decoration: BoxDecoration(
                              color: msg.isUser
                                  ? AppColors.mustard
                                  : context.colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              msg.text,
                              style: TextStyle(
                                color: msg.isUser
                                    ? AppColors.espresso
                                    : context.colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      if (_chatSending) const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in _chatSuggestions)
                            ActionChip(
                              label: Text(s),
                              onPressed: () => _sendChat(s),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _chatController,
                              decoration: const InputDecoration(
                                hintText: 'Escribe tu duda aquí...',
                                border: OutlineInputBorder(),
                              ),
                              onSubmitted: _sendChat,
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: _chatSending
                                ? null
                                : () => _sendChat(_chatController.text),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.mustard,
                              foregroundColor: AppColors.espresso,
                            ),
                            icon: const Icon(Icons.send_rounded, size: 18),
                            label: const Text('Enviar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Panel(
              title: 'Accesos rápidos',
              children: [
                _link(
                  _Section.history,
                  'Consulta los artículos que pediste en renta y su envío.',
                ),
                _link(
                  _Section.faq,
                  'Revisa preguntas frecuentes sobre fechas y entregas.',
                ),
              ],
            ),
          ],
        );
      case _Section.faq:
        return const _Panel(
          children: [
            _Question(
              '¿Cómo elijo las fechas de renta?',
              'Abre el artículo en el catálogo, elige el primer y el último día y agrégalo al carrito. El periodo incluye ambos días.',
            ),
            _Question(
              '¿Dónde encuentro mis artículos guardados?',
              'Toca el corazón en la tarjeta del artículo. Puedes volver a abrirlo o quitarlo desde Favoritos en tu perfil.',
            ),
            _Question(
              '¿Puedo recoger mi pedido?',
              'Sí. En el carrito elige recoger con el arrendador. También puedes guardar esa opción en Configuración para tus próximas rentas.',
            ),
            _Question(
              '¿Cómo reporto un problema?',
              'En Historial, abre la renta correspondiente y selecciona Reportar en la pantalla de seguimiento.',
            ),
          ],
        );
      case _Section.terms:
        return const _Panel(
          title: 'Términos y condiciones de Usus',
          children: [
            ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('1. Uso de la plataforma y cuenta'),
              subtitle: Text(
                'El usuario se compromete a proporcionar datos verídicos, mantener la confidencialidad de sus credenciales y utilizar la plataforma únicamente para la renta lícita de herramientas, mobiliario y equipo.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.event_available_outlined),
              title: Text('2. Reservas, fechas y tarifas'),
              subtitle: Text(
                'El cálculo de renta incluye tanto el día de inicio como el último día seleccionado. No está permitido rentar artículos publicados por la misma cuenta propietaria.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.local_shipping_outlined),
              title: Text('3. Entrega a domicilio y recolección'),
              subtitle: Text(
                'El arrendatario puede elegir envío a domicilio en zonas operativas de Aguascalientes o recolección directa en el punto indicado por el arrendador cuando esté habilitado.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.shield_outlined),
              title: Text('4. Depósito en garantía y cuidado del artículo'),
              subtitle: Text(
                'Cuando un artículo requiere depósito en garantía, este se muestra desglosado antes del pago y es reembolsable al confirmarse la devolución en buen estado físico y con todos sus accesorios.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.update_outlined),
              title: Text('5. Cancelaciones, extensión y devoluciones'),
              subtitle: Text(
                'Las rentas en preparación pueden cancelarse o ajustarse desde el seguimiento. Una vez entregado el artículo, pueden extenderse días o iniciar el flujo de devolución hasta su recepción confirmada.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.lock_outline_rounded),
              title: Text('6. Reportes y privacidad de datos'),
              subtitle: Text(
                'Los reportes de incidencias son privados entre el reportante y el arrendador. Usus protege contraseñas, teléfonos y sesiones mediante cifrado y control de acceso por roles.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.science_outlined),
              title: Text('Uso de la demostración'),
              subtitle: Text(
                'Durante pruebas académicas utiliza datos y tarjetas de prueba; todos los movimientos y comprobantes se registran para validación operativa.',
              ),
            ),
          ],
        );
      case _Section.about:
        return const _Panel(
          title: 'Acerca de Usus',
          children: [
            ListTile(
              leading: Icon(Icons.swap_horiz_rounded),
              title: Text('Usus · Renta lo que necesitas'),
              subtitle: Text(
                'Plataforma distribuida y multiplataforma nacida para digitalizar "Renta de Mesas y Sillas Arriaga" en Aguascalientes, conectando a personas y negocios que rentan mobiliario, herramientas, audio, jardinería y equipo.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.school_outlined),
              title: Text('Proyecto Integrador · UAA'),
              subtitle: Text(
                'Desarrollado en la Universidad Autónoma de Aguascalientes (UAA), Centro de Ciencias Básicas, Ingeniería en Sistemas Computacionales (7° semestre, Plan 2023) por Juan Daniel Arriaga Vera y Omar Romero López.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.layers_outlined),
              title: Text('Arquitectura y tecnología'),
              subtitle: Text(
                'Cliente único en Flutter (Android, Web y Escritorio), API REST en Python (FastAPI, pandas, Matplotlib), clúster distribuido PostgreSQL 16 con alta disponibilidad (Patroni + etcd 2+1 sobre Tailscale), MongoDB analítico y seguridad con Argon2id, Fernet, Ed25519, JWT y HTTPS.',
              ),
            ),
          ],
        );
    }
  }

  Widget _link(_Section section, String description) => ListTile(
    leading: Icon(section.icon),
    title: Text(section.label),
    subtitle: Text(description),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: () => _select(section),
  );
}

class _ProfileMenu extends StatelessWidget {
  const _ProfileMenu({
    required this.selected,
    required this.onSelect,
    this.isAdmin = false,
  });
  final _Section selected;
  final ValueChanged<_Section> onSelect;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    child: ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      children: [
        for (final section in _Section.values) ...[
          if (isAdmin &&
              section != _Section.admin &&
              section != _Section.profile &&
              section != _Section.settings)
            const SizedBox.shrink()
          else if (!isAdmin && section == _Section.admin)
            const SizedBox.shrink()
          else ...[
            if (section == _Section.help || section == _Section.terms)
              Divider(height: 24, color: context.colors.outlineVariant),
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              selected: selected == section,
              selectedTileColor: AppColors.mustard.withValues(alpha: .18),
              selectedColor: context.colors.onSurface,
              leading: Icon(section.icon, size: 20),
              title: Text(
                section.label,
                style: TextStyle(
                  fontWeight: selected == section
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
              onTap: () => onSelect(section),
            ),
          ],
        ],
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: context.colors.outlineVariant),
    ),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                title!,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ...children,
        ],
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.icon, this.title, this.detail);
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => _Panel(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: Column(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: context.colors.surfaceContainerLow,
              child: Icon(icon, color: context.colors.secondary),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(detail, textAlign: TextAlign.center),
          ],
        ),
      ),
    ],
  );
}

class _Question extends StatelessWidget {
  const _Question(this.question, this.answer);
  final String question;
  final String answer;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(question),
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    expandedAlignment: Alignment.centerLeft,
    children: [Text(answer)],
  );
}

class _AdminKpi extends StatelessWidget {
  const _AdminKpi(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 175,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: context.colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}
