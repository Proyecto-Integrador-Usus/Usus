import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usus/features/auth/data/auth_repository.dart';
import 'package:usus/main.dart';
import 'package:usus/features/catalog/data/rest_catalog_repository.dart';
import 'package:usus/features/catalog/domain/rental_product.dart';
import 'package:usus/features/cart/presentation/cart_flight_target.dart';

void main() {
  for (final wide in [false, true]) {
    testWidgets('Registro y acceso en ${wide ? 'escritorio' : 'móvil'}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = wide
          ? const Size(1280, 900)
          : const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(UsusApp(auth: DemoAuthRepository()));
      await tester.pumpAndSettle();

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final fields = find.byType(TextFormField);
      final submit = find.byType(ElevatedButton);
      await tap(find.text(wide ? 'Crear cuenta' : 'Crear'));
      expect(find.text('Quiero publicar'), findsNothing);
      final values = [
        'Ana123',
        'Luna',
        '   ',
        'ana@example.org',
        'ClaveSegura12',
        'ClaveSegura12',
      ];
      for (var i = 0; i < values.length; i++) {
        await tester.enterText(fields.at(i), values[i]);
      }
      await tap(submit);
      expect(find.text('El nombre no puede contener números.'), findsOneWidget);
      expect(find.text('Completa este campo.'), findsOneWidget);
      await tester.enterText(fields.at(0), 'Ana');
      await tester.enterText(fields.at(2), 'Calle Luna 12, Centro, CDMX');
      final publish = wide
          ? find.text('Publicar artículo')
          : find.byTooltip('Publicar artículo');
      await tap(submit);
      expect(publish, findsOneWidget);
      await tap(find.byTooltip('Mi perfil'));
      await tap(find.text('Cerrar sesión'));
      await tap(
        wide ? find.text('Iniciar sesión') : find.byTooltip('Iniciar sesión'),
      );
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.first, 'ANA@example.org');
      await tester.enterText(fields.last, 'ClaveSegura12');
      await tester.enterText(fields.last, 'Incorrecta');
      await tap(submit);
      expect(find.text('Revisa tu correo y contraseña.'), findsOneWidget);
      await tester.enterText(fields.last, 'ClaveSegura12');
      await tap(submit);
      expect(find.byTooltip('Carrito'), findsOneWidget);
      expect(publish, findsOneWidget);
    });
  }

  for (final wide in [false, true]) {
    testWidgets(
      'Carrito solo visible tras iniciar sesión en ${wide ? 'escritorio' : 'móvil'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = wide
            ? const Size(1280, 900)
            : const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(UsusApp(auth: DemoAuthRepository()));
        await tester.pumpAndSettle();

        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        // Sin sesión iniciada, el botón de carrito no aparece.
        expect(find.byTooltip('Carrito'), findsNothing);
        expect(find.text('Agregar al carrito'), findsNothing);

        // Registrar usuario para iniciar sesión.
        await tap(find.text(wide ? 'Crear cuenta' : 'Crear'));
        final fields = find.byType(TextFormField);
        final values = [
          'Juan',
          'Arriaga',
          'Av. Universidad 940, Centro, Aguascalientes',
          'juan@example.org',
          'ClaveSegura12',
          'ClaveSegura12',
        ];
        for (var i = 0; i < values.length; i++) {
          await tester.enterText(fields.at(i), values[i]);
        }
        await tap(find.byType(ElevatedButton));

        // Con sesión iniciada, el botón de carrito es visible.
        expect(find.byTooltip('Carrito'), findsOneWidget);

        final add = find
            .widgetWithText(OutlinedButton, 'Agregar al carrito')
            .first;
        await tester.ensureVisible(add);
        final start = tester.getCenter(add);
        final end = tester.getCenter(find.byTooltip('Carrito'));
        await tester.tap(add);
        await tester.pump();
        final flight = find.descendant(
          of: find.byType(CartFlightTarget),
          matching: find.byType(FittedBox),
        );
        expect(flight, findsOneWidget);
        expect((tester.getCenter(flight) - start).distance, lessThan(1));
        await tester.pump(const Duration(milliseconds: 535));
        expect((tester.getCenter(flight) - end).distance, lessThan(1));
        // La acción del aviso también funciona mientras vuela la miniatura.
        await tap(find.text('Ver carrito'));

        expect(find.text('Carrito de rentas'), findsOneWidget);
        expect(find.text('Taladro percutor profesional'), findsOneWidget);
        expect(find.text('\$180 MXN'), findsWidgets);

        await tap(find.textContaining(' · 1 día').first);
        expect(find.byType(DateRangePickerDialog), findsOneWidget);
        final picker = find.byType(DateRangePickerDialog);
        final today = tester.widget<DateRangePickerDialog>(picker).firstDate;
        final locale = MaterialLocalizations.of(tester.element(picker));
        await tap(find.byTooltip(locale.inputDateModeButtonLabel));
        final dates = find.descendant(
          of: picker,
          matching: find.byType(TextField),
        );
        await tester.enterText(
          dates.last,
          locale.formatCompactDate(today.add(const Duration(days: 1))),
        );
        await tap(find.text('Aplicar'));
        expect(find.textContaining(' · 2 días'), findsOneWidget);
        expect(find.text('\$360 MXN'), findsWidgets);

        // Vaciar carrito.
        await tap(find.text('Vaciar'));
        expect(find.text('Tu carrito de rentas está vacío'), findsOneWidget);

        await tap(find.byTooltip('Volver al inicio'));
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(
              disableAnimations: wide,
              reduceMotion: !wide,
            );
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await tester.pump();
        await tester.ensureVisible(add);
        await tester.tap(add);
        await tester.pump();
        await tester.tap(add);
        await tester.pump();
        expect(flight, findsNothing);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Ver carrito'), findsOneWidget);
      },
    );
  }

  for (final wide in [false, true]) {
    testWidgets(
      'Publicar artículo solo disponible tras iniciar sesión en ${wide ? 'escritorio' : 'móvil'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = wide
            ? const Size(1280, 900)
            : const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          UsusApp(
            auth: DemoAuthRepository(),
            catalogRepository: RestCatalogRepository(
              baseUrl: 'http://localhost/api/v1',
              getJson: (_) async => [],
              postJson: (_, body) async {
                expect(body['category'], 'other');
                return {...body, 'id': '210'};
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        final publishButton = wide
            ? find.text('Publicar artículo')
            : find.byTooltip('Publicar artículo');

        // Sin sesión iniciada, el botón + / Publicar artículo no aparece.
        expect(publishButton, findsNothing);

        // Registrar usuario para iniciar sesión.
        await tap(find.text(wide ? 'Crear cuenta' : 'Crear'));
        final authFields = find.byType(TextFormField);
        final authValues = [
          'Juan',
          'Arriaga',
          'Av. Universidad 940, Centro, Aguascalientes',
          'juan.pub@example.org',
          'ClaveSegura12',
          'ClaveSegura12',
        ];
        for (var i = 0; i < authValues.length; i++) {
          await tester.enterText(authFields.at(i), authValues[i]);
        }
        await tap(find.byType(ElevatedButton));

        // Abrir formulario de publicación.
        await tap(publishButton);
        expect(find.text('Publicar artículo en renta'), findsOneWidget);

        // Validar campos vacíos (título y descripción).
        await tap(find.byType(ElevatedButton));
        expect(find.text('Completa este campo.'), findsNWidgets(2));

        await tap(find.byType(DropdownButtonFormField<RentalCategory>));
        await tap(find.text('Otros').last);

        // Llenar título, descripción, precio y depósito.
        final formFields = find.byType(TextFormField);
        // 0: URL de imagen, 1: Título, 2: Descripción, 3: Precio, 4: Depósito, 5: Ubicación
        await tester.enterText(
          formFields.at(1),
          'Tablón rectangular para 8 personas',
        );
        await tester.enterText(
          formFields.at(2),
          'Tablón plegable resistente para eventos y fiestas con mantel.',
        );
        await tester.enterText(formFields.at(3), '1200');
        await tester.enterText(formFields.at(4), '300');

        // Tocar la zona Norte (parte superior) del mapa interactivo.
        final mapFinder = find.byType(CustomPaint).last;
        await tester.ensureVisible(mapFinder);
        final topLeft = tester.getTopLeft(mapFinder);
        final size = tester.getSize(mapFinder);
        await tester.tapAt(Offset(topLeft.dx + size.width / 2, topLeft.dy + 20));
        await tester.pumpAndSettle();
        await tap(find.byType(ElevatedButton));

        // La respuesta de la API conserva Otros al aplicar el filtro del catálogo.
        if (wide) await tap(find.text('Otros').first);
        expect(find.text('OTROS'), findsOneWidget);
        expect(find.text('Tablón rectangular para 8 personas'), findsOneWidget);
      },
    );
  }

  for (final wide in [false, true]) {
    testWidgets(
      'Flujo completo pago, envío, reseña y reporte en ${wide ? 'escritorio' : 'móvil'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = wide
            ? const Size(1280, 900)
            : const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(UsusApp(auth: DemoAuthRepository()));
        await tester.pumpAndSettle();

        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        // Registrar usuario para iniciar sesión.
        await tap(find.text(wide ? 'Crear cuenta' : 'Crear'));
        final authFields = find.byType(TextFormField);
        final authValues = [
          'Juan',
          'Arriaga',
          'Av. Universidad 940, Centro, Aguascalientes',
          'juan.flow@example.org',
          'ClaveSegura12',
          'ClaveSegura12',
        ];
        for (var i = 0; i < authValues.length; i++) {
          await tester.enterText(authFields.at(i), authValues[i]);
        }
        await tap(find.byType(ElevatedButton));

        // Agregar producto y abrir carrito -> Continuar renta.
        await tap(find.text('Agregar al carrito').first);
        await tap(find.text('Ver carrito'));
        await tap(find.text('Continuar renta'));

        // Pantalla de Checkout / Pago con formularios restaurados.
        expect(find.text('Finalizar y pagar renta'), findsOneWidget);
        expect(find.text('2. Forma de pago'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Número de tarjeta'),
          '4111111111111111',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Vencimiento'),
          '12/28',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'CVV'),
          '123',
        );
        await tap(find.text('Confirmar renta'));

        // Pantalla de Envío estilo Mercado Libre y botón de volver al inicio.
        expect(find.byTooltip('Volver al inicio'), findsOneWidget);
        expect(find.text('Preparando pedido'), findsWidgets);
        expect(find.text('Seguimiento paso a paso'), findsOneWidget);

        // Modificar días de renta antes del envío (1 -> 2 días).
        await tap(find.text('Modificar días'));
        await tap(find.byTooltip('Más días'));
        await tap(find.text('Guardar cambios'));
        expect(find.text('Duración actualizada'), findsOneWidget);
        expect(find.text('\$360 MXN'), findsWidgets);

        // Avanzar etapas hasta finalizar renta.
        await tap(find.text('Avanzar estado del envío'));
        expect(find.text('En camino'), findsWidgets);
        await tap(find.text('Avanzar estado del envío'));
        expect(find.text('Entregado'), findsWidgets);
        await tap(find.text('Avanzar estado del envío'));
        expect(find.text('Devolución en camino'), findsWidgets);
        await tap(find.text('Avanzar estado del envío'));
        expect(find.text('Renta finalizada'), findsWidgets);

        // Enviar reseña.
        await tester.enterText(
          find.widgetWithText(TextField, 'Tu reseña'),
          'Excelente servicio y entrega puntual.',
        );
        await tap(find.text('Enviar reseña'));
        expect(
          find.text('Excelente servicio y entrega puntual.'),
          findsOneWidget,
        );

        // Levantar reporte.
        await tap(find.text('Reportar'));
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Descripción del problema'),
          'Faltaba una extensión en la caja.',
        );
        await tap(find.text('Enviar reporte'));
        expect(find.text('Faltaba una extensión en la caja.'), findsOneWidget);

        await tap(find.byTooltip('Volver al inicio'));
        await tap(find.byTooltip('Mi perfil'));
        await tap(find.widgetWithText(ListTile, '1 renta registrada'));
        expect(find.textContaining('Finalizada'), findsOneWidget);
        if (!wide) await tap(find.byTooltip('Menú del perfil'));
        await tap(find.text('Facturación'));
        await tap(find.byType(ExpansionTile));
        expect(find.textContaining('Renta · \$360 MXN'), findsOneWidget);
      },
    );
  }
}
