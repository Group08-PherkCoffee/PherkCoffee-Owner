import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pherkcoffee/app/full_app.dart';
import 'package:pherkcoffee/core/api_client.dart';

void main() {
  testWidgets('uses only manager assignments and switches dashboard context', (
    tester,
  ) async {
    final paths = <String>[];
    final app = _app((request) {
      final path = request.url.path;
      paths.add(path);
      if (path.endsWith('/sessions')) {
        return _session([
          {'cafeId': 11, 'cafeName': 'Counter only', 'role': 'staff'},
          {'cafeId': 43, 'cafeName': 'Café Forty Three', 'role': 'manager'},
          {'cafeId': 82, 'cafeName': 'Café Eighty Two', 'role': 'manager'},
        ]);
      }
      expect(request.headers['authorization'], 'Bearer fixture-token');
      if (path.endsWith('/dashboard')) {
        return _json({
          'metrics': {
            'totalMembers': 0,
            'recordedPurchases': 0,
            'totalPointsIssued': 0,
            'confirmedRedemptions': 0,
          },
          'recentActivity': [],
        });
      }
      if (path.endsWith('/earning-rule')) {
        return _json({
          'earningRule': {'pointsPerDollar': 1, 'roundingMode': 'FLOOR'},
        });
      }
      if (path.endsWith('/current')) return http.Response('', 204);
      throw StateError('Unexpected path $path');
    });
    await tester.pumpWidget(app);
    await _signIn(tester);
    expect(paths, contains('/api/v1/cafes/43/dashboard'));
    await tester.tap(find.byTooltip('Switch café'));
    await tester.pumpAndSettle();
    expect(find.text('Counter only'), findsNothing);
    await tester.tap(find.widgetWithText(MenuItemButton, 'Café Eighty Two'));
    await tester.pumpAndSettle();
    expect(paths, contains('/api/v1/cafes/82/dashboard'));
    expect(paths, isNot(contains('/api/v1/cafes/11/dashboard')));
    await tester.tap(find.widgetWithText(ListTile, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(app.api.token, isNull);
  });

  for (final (label, roles) in [
    (
      'staff-only',
      [
        {'cafeId': 11, 'cafeName': 'Counter only', 'role': 'staff'},
      ],
    ),
    ('customer-only', <Map<String, Object>>[]),
  ]) {
    testWidgets(
      'revokes the session and denies management for $label accounts',
      (tester) async {
        final paths = <String>[];
        final app = _app((request) {
          paths.add(request.url.path);
          if (request.method == 'POST') return _session(roles);
          expect(request.method, 'DELETE');
          expect(request.headers['authorization'], 'Bearer fixture-token');
          return http.Response('', 204);
        });
        await tester.pumpWidget(app);
        await _signIn(tester);
        expect(
          find.text('This account has no café manager access.'),
          findsOneWidget,
        );
        expect(paths, ['/api/v1/sessions', '/api/v1/sessions/current']);
        expect(app.api.token, isNull);
      },
    );
  }
}

PherkCoffeeApplication _app(http.Response Function(http.Request) respond) =>
    PherkCoffeeApplication(
      api: ApiClient(
        Uri.parse('https://test.invalid'),
        httpClient: MockClient((request) async => respond(request)),
      ),
    );

Future<void> _signIn(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first, 'fixture@example.test');
  await tester.enterText(find.byType(TextField).last, 'Fixture1!');
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

http.Response _session(List<Map<String, Object>> roles) => _json({
  'token': 'fixture-token',
  'user': {'roles': roles},
}, 201);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
