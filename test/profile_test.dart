import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usus/core/settings/app_settings.dart';
import 'package:usus/features/auth/data/auth_repository.dart';
import 'package:usus/features/cart/data/cart_controller.dart';
import 'package:usus/main.dart';
import 'package:usus/features/catalog/domain/rental_product.dart';
import 'package:usus/features/catalog/data/demo_catalog_repository.dart';

void main() {
  for (final wide in [false, true]) {
    testWidgets(
      'Perfil, favoritos y preferencias en ${wide ? 'escritorio' : 'móvil'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = wide
            ? const Size(1280, 900)
            : const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final preferences = await SharedPreferences.getInstance();
        final auth = DemoAuthRepository();
        await auth.register(
          const AccountProfile(
            'Ana',
            'Luna',
            'ana@example.org',
            'Calle Luna 12',
          ),
          'ClaveSegura12',
        );
        final catalog = DemoCatalogRepository();
        await catalog.publishFor(
          'ana@example.org',
          RentalProduct.fromJson({
            ...demoProducts.first.toJson(),
            'id': 'own',
            'name': 'Escalera propia',
            'is_available': false,
          }),
        );
        await catalog.publishFor(
          'otro@example.org',
          RentalProduct.fromJson({
            ...demoProducts.last.toJson(),
            'id': 'other',
            'name': 'Escalera ajena',
            'is_available': false,
          }),
        );
        await tester.pumpWidget(
          UsusApp(
            auth: auth,
            preferences: preferences,
            catalogRepository: catalog,
          ),
        );
        await tester.pumpAndSettle();

        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        Future<void> section(String name) async {
          if (!wide) await tap(find.byTooltip('Menú del perfil'));
          final item = find.text(name).first;
          if (!wide) {
            await tap(item);
          } else {
            await tester.scrollUntilVisible(
              item,
              120,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            await tap(item);
          }
        }

        await tap(
          wide ? find.text('Iniciar sesión') : find.byTooltip('Iniciar sesión'),
        );
        await tester.enterText(
          find.byType(TextFormField).first,
          'ana@example.org',
        );
        await tester.enterText(find.byType(TextFormField).last, 'ClaveSegura12');
        await tap(find.byType(ElevatedButton));
        await tap(find.byTooltip('Guardar en favoritos').first);
        await tap(find.byTooltip('Mi perfil'));
        expect(find.text('Ana Luna'), findsOneWidget);
        expect(find.text('Calle Luna 12'), findsOneWidget);

        await tap(find.widgetWithText(ListTile, '1 artículo guardado'));
        expect(find.text('Taladro percutor profesional'), findsOneWidget);
        await tap(find.byTooltip('Quitar de favoritos'));
        expect(find.text('Aún no tienes favoritos'), findsOneWidget);

        await section('Lo que puse en renta');
        expect(find.text('Escalera propia'), findsOneWidget);
        expect(find.textContaining('No disponible'), findsOneWidget);
        expect(find.text('Escalera ajena'), findsNothing);

        await tap(find.text('Editar'));
        expect(find.text('Editar publicación'), findsOneWidget);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(1), 'Escalera actualizada');
        await tester.enterText(fields.at(3), '225');
        await tap(find.byType(SwitchListTile));
        await tap(find.text('Guardar cambios'));
        expect(find.text('Escalera actualizada'), findsOneWidget);
        final mine = await catalog.getMyProducts('ana@example.org');
        expect(mine.single.id, 'own');
        expect(mine.single.pricePerDay, 225);
        expect(mine.single.isAvailable, isTrue);
        await tap(find.text('Eliminar'));
        await tap(find.text('Cancelar'));
        expect(find.text('Escalera actualizada'), findsOneWidget);
        await tap(find.text('Eliminar'));
        await tap(find.text('Confirmar eliminación'));
        expect(find.text('Aún no tienes publicaciones'), findsOneWidget);

        await section('Ayuda');
        expect(find.text('Asistente virtual Usus'), findsOneWidget);
        final faqTile = find.widgetWithText(
          ListTile,
          'Revisa preguntas frecuentes sobre fechas y entregas.',
        );
        if (!wide) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -400));
          await tester.pumpAndSettle();
        }
        await tap(faqTile);
        await tap(find.text('¿Cómo elijo las fechas de renta?'));
        expect(
          find.textContaining('El periodo incluye ambos días'),
          findsOneWidget,
        );
        await section('Cupones');
        expect(find.text('Sin cupones disponibles'), findsOneWidget);
        await section('Términos y condiciones');
        expect(find.text('Pagos de prueba'), findsOneWidget);
        await section('Acerca de');
        expect(find.text('Acerca de Usus'), findsOneWidget);
        await section('Configuración');
        await tap(find.text('Tema oscuro'));
        expect(
          Theme.of(tester.element(find.text('Tema oscuro'))).brightness,
          Brightness.dark,
        );
        await tap(find.text('Recomendados'));
        await tap(find.text('Menor precio').last);
        await tap(find.text('Recoger con el arrendador'));
        await tap(find.text('Envío a domicilio').last);
        final saved = AppSettings(preferences);
        expect(saved.darkMode, isTrue);
        expect(saved.catalogSort, 'Menor precio');
        expect(saved.preferredDelivery, DeliveryMethod.delivery);
        saved.dispose();
        await tap(find.byTooltip('Volver al inicio'));
        expect(
          Theme.of(tester.element(find.byTooltip('Carrito'))).brightness,
          Brightness.dark,
        );
        expect(find.text('Menor precio'), findsOneWidget);
        await tap(find.text('Agregar al carrito').first);
        await tap(find.byTooltip('Carrito'));
        final delivery = tester.widget<RadioGroup<DeliveryMethod>>(
          find.byType(RadioGroup<DeliveryMethod>),
        );
        expect(delivery.groupValue, DeliveryMethod.delivery);
      },
    );
  }
}
