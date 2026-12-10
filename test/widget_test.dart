import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planify_mobile/all_activities_screen.dart';
import 'package:planify_mobile/home_screen.dart';
import 'package:planify_mobile/main.dart';
import 'package:planify_mobile/services/activities_api.dart';
import 'package:planify_mobile/services/auth_api.dart';

void main() {
  testWidgets('shows the presentation image and login form', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PlanifyApp());

    expect(find.byKey(const Key('presentation-image')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('presentation-image'))).dy,
      lessThan(40),
    );
    expect(find.text('Iniciar sesión'), findsWidgets);
    expect(find.text('Correo electrónico'), findsOneWidget);
    expect(find.text('Recordar mi cuenta'), findsOneWidget);
    final loginTabSize = tester.getSize(find.byKey(const Key('login-tab')));
    final registerTabSize = tester.getSize(
      find.byKey(const Key('register-tab')),
    );
    expect(loginTabSize.height, greaterThanOrEqualTo(48));
    expect((loginTabSize.width - registerTabSize.width).abs(), lessThan(1));
    final modeButtonsCenter =
        (tester.getTopLeft(find.byKey(const Key('login-tab'))).dx +
            tester.getTopRight(find.byKey(const Key('register-tab'))).dx) /
        2;
    expect(modeButtonsCenter, closeTo(187.5, 1));
    final tabToFormGap =
        tester.getTopLeft(find.text('Correo electrónico')).dy -
        tester.getBottomLeft(find.byKey(const Key('login-tab'))).dy;
    expect(tabToFormGap, lessThan(65));
    final emailToPasswordGap =
        tester.getTopLeft(find.text('Contraseña')).dy -
        tester.getBottomLeft(find.byKey(const Key('email-field'))).dy;
    expect(emailToPasswordGap, lessThan(65));
    expect(
      tester.getBottomLeft(find.byKey(const Key('submit-button'))).dy,
      greaterThan(760),
    );
  });

  testWidgets('switches to account creation fields', (tester) async {
    await tester.pumpWidget(const PlanifyApp());
    await tester.tap(find.byKey(const Key('register-tab')));
    await tester.pumpAndSettle();

    expect(find.text('Identificación'), findsOneWidget);
    expect(find.text('Nombres'), findsOneWidget);
    expect(find.text('Apellidos'), findsOneWidget);
    expect(find.byKey(const Key('register-password-field')), findsOneWidget);
    expect(find.text('Recordar mi cuenta'), findsNothing);
    expect(find.byKey(const Key('presentation-image')), findsOneWidget);

    final tabToFormGap =
        tester.getTopLeft(find.text('Identificación')).dy -
        tester.getBottomLeft(find.byKey(const Key('register-tab'))).dy;
    final identificationToNameGap =
        tester.getTopLeft(find.text('Nombres')).dy -
        tester.getBottomLeft(find.byKey(const Key('identification-field'))).dy;
    expect(tabToFormGap, greaterThanOrEqualTo(24));
    expect(identificationToNameGap, greaterThanOrEqualTo(18));
  });

  testWidgets('validates login fields before contacting the backend', (
    tester,
  ) async {
    var requestSent = false;
    final client = MockClient((_) async {
      requestSent = true;
      return http.Response('{}', 400);
    });
    addTearDown(client.close);
    final authApi = AuthApi(client: client, baseUrl: 'http://test.local:8000');

    await tester.pumpWidget(
      MaterialApp(home: AuthDesignScreen(authApi: authApi)),
    );
    final submitButton = find.byKey(const Key('submit-button'));
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();

    expect(find.text('Ingresa tu correo electrónico.'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña.'), findsOneWidget);
    expect(requestSent, isFalse);
  });

  testWidgets('requests a recovery code and resets the password', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/auth/password/forgot') {
        expect(jsonDecode(request.body), {'email': 'ana@example.com'});
        return http.Response('{"message":"Código enviado."}', 200);
      }
      if (request.url.path == '/auth/password/reset') {
        expect(jsonDecode(request.body), {
          'email': 'ana@example.com',
          'code': '123456',
          'password': 'nueva-password-segura',
        });
        return http.Response('{"message":"Contraseña restablecida."}', 200);
      }
      throw StateError('Unexpected endpoint: ${request.url.path}');
    });
    addTearDown(client.close);
    final authApi = AuthApi(client: client, baseUrl: 'http://test.local:8000');

    await tester.pumpWidget(
      MaterialApp(home: AuthDesignScreen(authApi: authApi)),
    );
    await tester.enterText(
      find.byKey(const Key('email-field')),
      'Ana@Example.com',
    );
    final forgotButton = find.byKey(const Key('forgot-password-button'));
    await tester.ensureVisible(forgotButton);
    await tester.tap(forgotButton);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('recovery-email-field')))
          .controller
          ?.text,
      'Ana@Example.com',
    );
    await tester.tap(find.byKey(const Key('recovery-submit-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('recovery-code-field')), findsOneWidget);
    expect(find.byKey(const Key('recovery-information')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('recovery-code-field')),
      '123456',
    );
    await tester.enterText(
      find.byKey(const Key('recovery-new-password-field')),
      'nueva-password-segura',
    );
    await tester.tap(find.byKey(const Key('recovery-reset-button')));
    await tester.pumpAndSettle();

    expect(find.text('Tu contraseña fue actualizada.'), findsOneWidget);
    expect(find.byKey(const Key('recovery-finish-button')), findsOneWidget);
  });

  testWidgets('submits registration and returns to login after success', (
    tester,
  ) async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'accessToken': 'test-token',
          'user': {'id': 1},
        }),
        201,
      );
    });
    addTearDown(client.close);
    final authApi = AuthApi(client: client, baseUrl: 'http://test.local:8000');

    await tester.pumpWidget(
      MaterialApp(home: AuthDesignScreen(authApi: authApi)),
    );
    await tester.tap(find.byKey(const Key('register-tab')));
    await tester.pumpAndSettle();

    Future<void> fillField(String id, String value) async {
      final field = find.byKey(Key('$id-field'));
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
    }

    await fillField('identification', '1234567890');
    await fillField('first-name', 'Ana');
    await fillField('last-name', 'Pérez');
    await fillField('register-email', 'ana@example.com');
    await fillField('register-password', 'password-segura');
    await tester.ensureVisible(find.byKey(const Key('submit-button')));
    await tester.tap(find.byKey(const Key('submit-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Cuenta creada. Ya puedes iniciar sesión.'),
      findsOneWidget,
    );
    expect(find.text('Recordar mi cuenta'), findsOneWidget);
    final loginEmailField = tester.widget<TextFormField>(
      find.byKey(const Key('email-field')),
    );
    expect(loginEmailField.controller?.text, 'ana@example.com');
  });

  testWidgets('successful login opens the home screen', (tester) async {
    final client = MockClient((request) async {
      expect(request.url, Uri.parse('http://test.local:8000/auth/login'));
      return http.Response(
        jsonEncode({
          'accessToken': 'test-token',
          'user': {'nombres': 'Ana María'},
        }),
        201,
      );
    });
    addTearDown(client.close);
    final authApi = AuthApi(client: client, baseUrl: 'http://test.local:8000');
    final activitiesApi = ActivitiesApi(
      client: MockClient((_) async => http.Response('[]', 200)),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AuthDesignScreen(authApi: authApi, activitiesApi: activitiesApi),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('email-field')),
      'ana@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('password-field')),
      'password-segura',
    );
    await tester.ensureVisible(find.byKey(const Key('submit-button')));
    await tester.tap(find.byKey(const Key('submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('¡Hola, Ana!'), findsOneWidget);
    expect(find.byKey(const Key('today-summary')), findsOneWidget);
    expect(find.byKey(const Key('upcoming-activities')), findsOneWidget);
    expect(find.byKey(const Key('assistant-card-image')), findsOneWidget);
    expect(find.text('¿Necesitas ayuda?'), findsOneWidget);
    expect(find.text('Chatear con IA'), findsOneWidget);
    final assistantCard = tester.widget<ClipRRect>(
      find.byKey(const Key('assistant-card')),
    );
    expect(assistantCard.borderRadius, BorderRadius.circular(16));
    expect(find.byKey(const Key('home-hero')), findsOneWidget);
    final introBottom = tester
        .getBottomLeft(
          find.text(
            'Aquí tienes un resumen de tus actividades y recordatorios de hoy.',
          ),
        )
        .dy;
    final summaryTop = tester
        .getTopLeft(find.byKey(const Key('today-summary')))
        .dy;
    expect(summaryTop - introBottom, greaterThanOrEqualTo(8));
    final heroClip = tester.widget<ClipRRect>(
      find.byKey(const Key('home-hero-clip')),
    );
    expect(heroClip.borderRadius, BorderRadius.circular(20));
    final summaryOverlap = tester.widget<Transform>(
      find.byKey(const Key('summary-overlap')),
    );
    expect(summaryOverlap.transform.getTranslation().y, -12);
    expect(find.text('Solicitar\nAgente IA'), findsOneWidget);
  });

  testWidgets('create activity action opens the activity form', (tester) async {
    final activitiesApi = ActivitiesApi(
      client: MockClient((_) async => http.Response('[]', 200)),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-create-activity')));
    await tester.pumpAndSettle();

    expect(find.text('Crear actividad'), findsOneWidget);
    expect(find.byKey(const Key('create-activity-banner')), findsOneWidget);
    expect(find.byKey(const Key('activity-title-field')), findsOneWidget);
    expect(find.byKey(const Key('activity-date-picker')), findsOneWidget);
    expect(find.byKey(const Key('reminder-offset-dropdown')), findsOneWidget);

    final otherCategoryButton = find.byKey(const Key('category-otros-button'));
    await tester.ensureVisible(otherCategoryButton);
    await tester.tap(otherCategoryButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('custom-category-field')), findsOneWidget);
  });

  testWidgets('newly saved activity immediately updates the home summary', (
    tester,
  ) async {
    final now = DateTime.now();
    var saved = false;
    final activitiesApi = ActivitiesApi(
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response('[]', 200);
        }

        expect(request.method, 'POST');
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final activity = {
          'idActividad': 42,
          'nombreActividad': payload['nombreActividad'],
          'descripcion': payload['descripcion'],
          'fechaActividad': payload['fechaActividad'],
          'horaActividad': '${payload['horaActividad']}:00',
          'categoria': payload['categoria'],
          'prioridad': payload['prioridad'],
          'recordatorioHabilitado': payload['recordatorioHabilitado'],
          'recordatorioMinutosAntes': payload['recordatorioMinutosAntes'],
          'completada': false,
          'idUsuario': 1,
        };
        saved = true;
        return http.Response(jsonEncode(activity), 201);
      }),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-create-activity')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('activity-title-field')),
      'Nueva actividad',
    );

    await tester.tap(find.byKey(const Key('activity-date-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('${now.day}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('activity-time-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final saveButton = find.byKey(const Key('save-activity-button'));
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(saved, isTrue);
    expect(find.text('Nueva actividad'), findsOneWidget);
    expect(find.text('1 actividades'), findsOneWidget);
  });

  testWidgets('opens the complete activity list from the home screen', (
    tester,
  ) async {
    final activity = _activityResponse(id: 19, title: 'Reunión de equipo');
    final activitiesApi = ActivitiesApi(
      client: MockClient(
        (_) async => http.Response(jsonEncode([activity]), 200),
      ),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final viewAll = find.byKey(const Key('view-all-activities-summary'));
    await tester.ensureVisible(viewAll);
    await tester.tap(viewAll);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('all-activities-title')), findsOneWidget);
    expect(find.text('Reunión de equipo'), findsOneWidget);
    expect(find.byKey(const Key('all-activity-card-19')), findsOneWidget);
    expect(find.byKey(const Key('back-from-all-activities')), findsOneWidget);
  });

  testWidgets('all activities keeps today count from the home screen', (
    tester,
  ) async {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final time =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    final activity = {
      ..._activityResponse(id: 22, title: 'Actividad de hoy'),
      'fechaActividad': date,
      'horaActividad': time,
      'recordatorioHabilitado': false,
    };
    var getCount = 0;
    final activitiesApi = ActivitiesApi(
      client: MockClient((request) async {
        expect(request.method, 'GET');
        getCount++;
        return http.Response(jsonEncode(getCount == 1 ? [activity] : []), 200);
      }),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final viewAll = find.byKey(const Key('view-all-activities-summary'));
    await tester.ensureVisible(viewAll);
    await tester.tap(viewAll);
    await tester.pumpAndSettle();

    expect(find.text('Actividad de hoy'), findsOneWidget);
    expect(find.text('¡Tienes 1 actividades para hoy!'), findsOneWidget);
  });

  testWidgets('marks an activity completed from the complete list', (
    tester,
  ) async {
    var completed = false;
    final activity = _activityResponse(id: 20, title: 'Entregar informe');
    final activitiesApi = ActivitiesApi(
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode([
              {...activity, 'completada': completed},
            ]),
            200,
          );
        }
        expect(request.method, 'PATCH');
        expect(request.url, Uri.parse('http://test.local:8000/activities/20'));
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        completed = payload['completada'] as bool;
        return http.Response(
          jsonEncode({...activity, 'completada': completed}),
          200,
        );
      }),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: AllActivitiesScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('complete-activity-20')));
    await tester.pumpAndSettle();

    expect(completed, isTrue);
    expect(find.text('Reabrir'), findsOneWidget);
  });

  testWidgets('home sorts upcoming activities by next notification time', (
    tester,
  ) async {
    final now = DateTime.now();
    final earlierNotification = now.add(const Duration(hours: 23));
    final laterNotification = now.add(const Duration(days: 1));
    String dateString(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    String timeString(DateTime date) =>
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';

    final activitiesApi = ActivitiesApi(
      client: MockClient((_) async {
        return http.Response(
          jsonEncode([
            {
              'idActividad': 1,
              'nombreActividad': 'Notificación más tarde',
              'descripcion': '',
              'fechaActividad': dateString(laterNotification),
              'horaActividad': timeString(laterNotification),
              'categoria': 'Estudio',
              'prioridad': 'Media',
              'recordatorioHabilitado': true,
              'recordatorioMinutosAntes': 15,
              'idUsuario': 1,
            },
            {
              'idActividad': 2,
              'nombreActividad': 'Notificación más próxima',
              'descripcion': '',
              'fechaActividad': dateString(earlierNotification),
              'horaActividad': timeString(earlierNotification),
              'categoria': 'Trabajo',
              'prioridad': 'Alta',
              'recordatorioHabilitado': true,
              'recordatorioMinutosAntes': 15,
              'idUsuario': 1,
            },
          ]),
          200,
        );
      }),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final earlierTitle = tester.getTopLeft(
      find.text('Notificación más próxima'),
    );
    final laterTitle = tester.getTopLeft(find.text('Notificación más tarde'));
    expect(earlierTitle.dy, lessThan(laterTitle.dy));
  });

  testWidgets('home shows and counts activities scheduled earlier today', (
    tester,
  ) async {
    final now = DateTime.now();
    final date =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final time =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    final activity = {
      ..._activityResponse(id: 21, title: 'Actividad de hoy'),
      'fechaActividad': date,
      'horaActividad': time,
      'recordatorioHabilitado': false,
    };
    final activitiesApi = ActivitiesApi(
      client: MockClient(
        (_) async => http.Response(jsonEncode([activity]), 200),
      ),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Actividad de hoy'), findsOneWidget);
    expect(find.text('1 actividades'), findsOneWidget);
  });

  testWidgets('activity menu opens the prefilled edit form', (tester) async {
    var activity = _activityResponse(id: 12, title: 'Tarea original');
    final activitiesApi = ActivitiesApi(
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(jsonEncode([activity]), 200);
        }
        expect(request.method, 'PATCH');
        expect(request.url, Uri.parse('http://test.local:8000/activities/12'));
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        expect(payload['nombreActividad'], 'Tarea actualizada');
        activity = {
          ...activity,
          ...Map<String, Object?>.from(payload),
          'horaActividad': '${payload['horaActividad']}:00',
        };
        return http.Response(jsonEncode(activity), 200);
      }),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final menuButton = find.byKey(const Key('activity-actions-12'));
    await tester.ensureVisible(menuButton);
    await tester.tap(menuButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-activity-option')));
    await tester.pumpAndSettle();

    expect(find.text('Editar actividad'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('activity-title-field')))
          .controller
          ?.text,
      'Tarea original',
    );
    expect(find.text('Guardar cambios'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('activity-title-field')),
      'Tarea actualizada',
    );
    final saveButton = find.byKey(const Key('save-activity-button'));
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Tarea actualizada'), findsOneWidget);
    expect(find.text('Tarea original'), findsNothing);
  });

  testWidgets('activity deletion requires confirmation and removes the row', (
    tester,
  ) async {
    var deleted = false;
    final activity = _activityResponse(id: 12, title: 'Tarea para eliminar');
    final activitiesApi = ActivitiesApi(
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(jsonEncode(deleted ? [] : [activity]), 200);
        }
        expect(request.method, 'DELETE');
        expect(request.url, Uri.parse('http://test.local:8000/activities/12'));
        deleted = true;
        return http.Response('', 204);
      }),
      baseUrl: 'http://test.local:8000',
    );
    addTearDown(activitiesApi.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: const AuthSession(accessToken: 'test-token'),
          activitiesApi: activitiesApi,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final menuButton = find.byKey(const Key('activity-actions-12'));
    await tester.ensureVisible(menuButton);
    await tester.tap(menuButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-activity-option')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        '¿Deseas eliminar "Tarea para eliminar"? Ya no aparecerá en tus actividades.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('cancel-delete-activity')));
    await tester.pumpAndSettle();
    expect(deleted, isFalse);
    expect(find.text('Tarea para eliminar'), findsOneWidget);

    await tester.tap(menuButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-activity-option')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-activity')));
    await tester.pumpAndSettle();

    expect(deleted, isTrue);
    expect(find.byKey(const Key('activities-empty')), findsOneWidget);
  });
}

Map<String, Object?> _activityResponse({
  required int id,
  required String title,
}) => {
  'idActividad': id,
  'nombreActividad': title,
  'descripcion': 'Detalle',
  'fechaActividad': '2030-01-02',
  'horaActividad': '12:00:00',
  'categoria': 'Estudio',
  'prioridad': 'Media',
  'recordatorioHabilitado': true,
  'recordatorioMinutosAntes': 15,
  'completada': false,
  'idUsuario': 1,
};
