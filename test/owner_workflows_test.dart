import 'dart:async';
import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pherkcoffee/app/full_app.dart';
import 'package:pherkcoffee/core/api_client.dart';

void main() {
  testWidgets('registers a café on a narrow screen and signs in separately', (
    tester,
  ) async {
    _narrow(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 245);
    addTearDown(tester.view.resetViewInsets);
    final calls = <String>[];
    final registration = Completer<http.Response>();
    final app = _app((request) async {
      calls.add('${request.method} ${request.url.path}');
      switch (request.url.path) {
        case '/api/v1/cafes':
          expect(_body(request), {
            'owner': {
              'name': 'Ari Owner',
              'email': 'ari@example.test',
              'password': 'Fixture1!',
            },
            'cafe': {
              'name': 'Morning Café',
              'location': 'Phnom Penh',
              'description': 'Neighborhood café',
            },
          });
          return registration.future;
        case '/api/v1/sessions':
          expect(_body(request), {
            'email': 'ari@example.test',
            'password': 'Fixture1!',
          });
          expect(request.headers['authorization'], isNull);
          return _session();
        default:
          return _overview(request);
      }
    });
    await tester.pumpWidget(app);
    await _openRegistration(tester);
    await _registrationFields(tester);
    await _tap(
      tester,
      find.byKey(const Key('owner-auth-submit')),
      settle: false,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('owner-auth-submit')))
          .onPressed,
      isNull,
    );
    expect(calls, ['POST /api/v1/cafes']);
    registration.complete(
      _json({
        'owner': {'id': 9},
        'cafe': {'id': 43},
      }, 201),
    );
    await tester.pumpAndSettle();
    expect(find.text('Café registered successfully.'), findsOneWidget);
    expect(find.text('Morning Café'), findsOneWidget);
    expect(calls.take(2), ['POST /api/v1/cafes', 'POST /api/v1/sessions']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'validates registration and keeps a retryable form after duplicate, network and field errors',
    (tester) async {
      var submissions = 0;
      final app = _app((request) async {
        expect(request.url.path, '/api/v1/cafes');
        return switch (++submissions) {
          1 => _error(409, 'DUPLICATE_EMAIL'),
          2 => throw http.ClientException('fixture offline'),
          _ => _error(
            400,
            'VALIDATION_ERROR',
            fields: {'cafe.name': 'Choose a different café name.'},
          ),
        };
      });
      await tester.pumpWidget(app);
      await _openRegistration(tester);
      await _tap(tester, find.byKey(const Key('owner-auth-submit')));
      expect(submissions, 0);
      await _registrationFields(tester);
      await _tap(tester, find.byKey(const Key('owner-auth-submit')));
      expect(
        find.textContaining('This email already has an account'),
        findsOneWidget,
      );
      await _enter(tester, 'owner.email', 'second@example.test');
      await _tap(tester, find.byKey(const Key('owner-auth-submit')));
      expect(find.textContaining('Check your connection'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('owner-auth-submit')));
      expect(find.text('Choose a different café name.'), findsOneWidget);
      expect(submissions, 3);
    },
  );

  testWidgets(
    'registration success can be followed by manual login after the automatic login fails',
    (tester) async {
      var registrations = 0;
      var sessions = 0;
      final app = _app((request) async {
        if (request.url.path == '/api/v1/cafes') {
          registrations++;
          return _json({}, 201);
        }
        if (request.url.path.endsWith('/sessions')) {
          if (++sessions == 1) throw http.ClientException('fixture offline');
          return _session();
        }
        return _overview(request);
      });
      await tester.pumpWidget(app);
      await _openRegistration(tester);
      await _registrationFields(tester);
      await _tap(tester, find.byKey(const Key('owner-auth-submit')));
      expect(
        find.text('Café registered. Sign in to open your workspace.'),
        findsOneWidget,
      );
      final password = tester.widget<TextFormField>(
        find.byKey(const Key('owner.password')),
      );
      expect(password.controller!.text, isEmpty);
      await _enter(tester, 'owner.password', 'Fixture1!');
      await _tap(tester, find.text('Sign in'));
      expect(registrations, 1);
      expect(sessions, 2);
      expect(find.text('Loyalty overview'), findsOneWidget);
    },
  );

  testWidgets('registers a café without an owner name', (tester) async {
    final bodies = <Map<String, dynamic>>[];
    final app = _app((request) async {
      if (request.url.path == '/api/v1/cafes') {
        bodies.add(_body(request));
        return _json({
          'owner': {'id': 9},
          'cafe': {'id': 43},
        }, 201);
      }
      if (request.url.path.endsWith('/sessions')) return _session();
      return _overview(request);
    });
    await tester.pumpWidget(app);
    await _openRegistration(tester);
    await _enter(tester, 'owner.email', 'ari@example.test');
    await _enter(tester, 'owner.password', 'Fixture1!');
    await _enter(tester, 'cafe.name', 'Morning Café');
    await _tap(tester, find.byKey(const Key('owner-auth-submit')));
    expect(bodies, [
      {
        'owner': {
          'email': 'ari@example.test',
          'password': 'Fixture1!',
        },
        'cafe': {'name': 'Morning Café'},
      },
    ]);
    expect(find.text('Café registered successfully.'), findsOneWidget);
    expect(find.text('Morning Café'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('overview metric cards align heights and values consistently across layouts', (
    tester,
  ) async {
    final app = _app((request) async {
      if (request.url.path.endsWith('/sessions')) return _session();
      if (request.url.path.endsWith('/dashboard')) {
        return _json({
          'metrics': {
            'totalMembers': 126,
            'recordedPurchases': 48,
            'totalPurchaseCents': 2475,
            'totalPointsIssued': 482,
            'totalPointsRedeemed': 120,
            'confirmedRedemptions': 24,
          },
          'recentActivity': [],
        });
      }
      return _overview(request);
    });
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1150, 900));
    await tester.pumpWidget(app);
    await _signIn(tester);
    for (final width in [1150.0, 960.0, 620.0, 360.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpAndSettle();
      final cards = find.byType(MetricCard);
      expect(cards, findsNWidgets(6));
      final rects = [
        for (var i = 0; i < 6; i++) tester.getRect(cards.at(i)),
      ];
      final valueFinder = [
        find.text('126'),
        find.text('48'),
        find.text(r'$24.75'),
        find.text('482'),
        find.text('120'),
        find.text('24'),
      ];
      final valueBottoms = [
        for (final finder in valueFinder) tester.getBottomLeft(finder).dy,
      ];
      for (var i = 0; i < 6; i++) {
        for (var j = i + 1; j < 6; j++) {
          if ((rects[i].top - rects[j].top).abs() < 1.0) {
            expect(rects[i].height, closeTo(rects[j].height, 0.5));
            expect(valueBottoms[i], closeTo(valueBottoms[j], 0.5));
          }
        }
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'staff management refreshes after creation and confirmed deactivation',
    (tester) async {
      _narrow(tester);
      var lists = 0;
      var creations = 0;
      var deactivations = 0;
      var active = true;
      final app = _app((request) async {
        if (request.url.path.endsWith('/sessions')) return _session();
        if (request.url.path.endsWith('/manage/staff')) {
          if (request.method == 'GET') {
            lists++;
            return _json({
              'staff': creations < 2
                  ? []
                  : [_staff('Sam Staff', active: active)],
            });
          }
          if (++creations == 1) return _error(409, 'DUPLICATE_EMAIL');
          expect(_body(request), {
            'name': 'Sam Staff',
            'email': 'second@example.test',
            'password': 'Fixture1!',
          });
          return _json({'staff': _staff('Sam Staff')}, 201);
        }
        if (request.method == 'DELETE') {
          expect(request.url.path, '/api/v1/cafes/43/manage/staff/7');
          deactivations++;
          active = false;
          return http.Response('', 204);
        }
        return _overview(request);
      });
      await tester.pumpWidget(app);
      await _signIn(tester);
      await _navigate(tester, 'Staff');
      expect(find.text('No staff yet'), findsOneWidget);
      await _tap(tester, find.text('Add staff'));
      await _tap(tester, find.text('Create staff account'));
      expect(creations, 0);
      await _enter(tester, 'staff-name', 'Sam Staff');
      await _enter(tester, 'staff-email', 'sam@example.test');
      await _enter(tester, 'staff-password', 'Fixture1!');
      await _tap(tester, find.text('Create staff account'));
      expect(
        find.textContaining('This email already has an account'),
        findsOneWidget,
      );
      await _enter(tester, 'staff-email', ' SECOND@EXAMPLE.TEST ');
      await _tap(tester, find.text('Create staff account'));
      expect(lists, 2);
      expect(find.text('Staff · Active'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('deactivate-staff-7')));
      expect(
        find.textContaining('will lose staff access to Morning Café'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Cancel'));
      expect(deactivations, 0);
      await _tap(tester, find.byKey(const Key('deactivate-staff-7')));
      await _tap(tester, find.byKey(const Key('confirm-staff-deactivation')));
      expect(deactivations, 1);
      expect(lists, 3);
      expect(find.text('Staff · Inactive'), findsOneWidget);
      expect(find.byKey(const Key('deactivate-staff-7')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'switching cafés discards a pending staff list and fetches the selected café',
    (tester) async {
      final oldList = Completer<http.Response>();
      final app = _app((request) async {
        if (request.url.path.endsWith('/sessions')) return _session();
        if (request.url.path == '/api/v1/cafes/43/manage/staff') {
          return oldList.future;
        }
        if (request.url.path == '/api/v1/cafes/82/manage/staff') {
          return _json({
            'staff': [_staff('Second Café Staff')],
          });
        }
        return _overview(request);
      });
      await tester.pumpWidget(app);
      await _signIn(tester);
      await _navigate(tester, 'Staff', settle: false);
      await tester.tap(find.byTooltip('Switch café'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _tap(tester, find.widgetWithText(MenuItemButton, 'Evening Café'));
      expect(find.text('Second Café Staff'), findsOneWidget);
      oldList.complete(
        _json({
          'staff': [_staff('First Café Staff')],
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('First Café Staff'), findsNothing);
      expect(find.text('Second Café Staff'), findsOneWidget);
    },
  );

  testWidgets(
    'forbidden data is retryable and a protected 401 clears workspace state',
    (tester) async {
      var reads = 0;
      final app = _app((request) async {
        if (request.url.path.endsWith('/sessions')) return _session();
        if (request.url.path.endsWith('/manage/staff')) {
          return ++reads == 1
              ? _error(403, 'FORBIDDEN')
              : _error(401, 'UNAUTHENTICATED');
        }
        return _overview(request);
      });
      await tester.pumpWidget(app);
      await _signIn(tester);
      await _navigate(tester, 'Staff');
      expect(
        find.textContaining('You do not have permission for this café'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Try again'));
      expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
      expect(find.text('Staff management'), findsNothing);
      expect(app.api.token, isNull);
    },
  );

  testWidgets('earning rule validates, persists and reloads by café', (
    tester,
  ) async {
    var puts = 0;
    var rule = {'pointsPerDollar': 1, 'roundingMode': 'FLOOR'};
    final app = _app((request) async {
      if (request.url.path.endsWith('/sessions')) return _session();
      if (request.url.path == '/api/v1/cafes/43/earning-rule') {
        if (request.method == 'PUT') {
          puts++;
          rule = _body(request).cast<String, Object>();
        }
        return _json({'earningRule': rule});
      }
      if (request.url.path == '/api/v1/cafes/82/earning-rule') {
        return _json({
          'earningRule': {'pointsPerDollar': 9, 'roundingMode': 'FLOOR'},
        });
      }
      return _overview(request);
    });
    await tester.pumpWidget(app);
    await _signIn(tester);
    await _navigate(tester, 'Points rules');
    await _enter(tester, 'earning-rate-field', '1.5');
    await _tap(tester, find.text('Save rule'));
    expect(puts, 0);
    expect(
      find.text('Enter a whole number from 1 to 1,000,000.'),
      findsOneWidget,
    );
    await _enter(tester, 'earning-rate-field', '4');
    await _tap(tester, find.byKey(const Key('earning-rounding-field')));
    await _tap(tester, find.text('HALF_UP').last);
    await _tap(tester, find.text('Save rule'));
    expect(puts, 1);
    expect(rule, {'pointsPerDollar': 4, 'roundingMode': 'HALF_UP'});
    await _tap(tester, find.byTooltip('Refresh earning rule'));
    expect(_fieldText(tester, 'earning-rate-field'), '4');
    await _tap(tester, find.byTooltip('Switch café'));
    await _tap(tester, find.widgetWithText(MenuItemButton, 'Evening Café'));
    expect(_fieldText(tester, 'earning-rate-field'), '9');
    expect(find.text('FLOOR'), findsOneWidget);
  });

  testWidgets(
    'narrow workspace reward creation keeps drafts on API errors and supports editing and pause/resume',
    (tester) async {
      _narrow(tester, width: 320);
      Map<String, Object?>? reward;
      var posts = 0;
      var patches = 0;
      final app = _app((request) async {
        if (request.url.path.endsWith('/sessions')) return _session();
        if (request.url.path.startsWith('/api/v1/cafes/43/manage/rewards')) {
          switch (request.method) {
            case 'GET':
              return _json({
                'rewards': [?reward],
              });
            case 'POST':
              if (++posts == 1) {
                return _error(
                  400,
                  'VALIDATION_ERROR',
                  fields: {'name': 'Try a different name.'},
                );
              }
              reward = {
                'id': 88,
                'cafeId': 43,
                'isActive': true,
                ..._body(request),
              };
              return _json({'reward': reward}, 201);
            case 'PATCH':
              expect(request.url.path, '/api/v1/cafes/43/manage/rewards/88');
              patches++;
              reward!.addAll(_body(request));
              return _json({'reward': reward});
          }
        }
        return _overview(request);
      });
      await tester.pumpWidget(app);
      await _signIn(tester);
      await _navigate(tester, 'Rewards');
      expect(find.text('No rewards yet'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('create-reward-button')));
      await _enter(tester, 'reward-name-field', 'Iced latte');
      await _enter(tester, 'reward-description-field', 'Any regular size.');
      await _enter(tester, 'reward-cost-field', '2.5');
      await _tap(tester, find.byKey(const Key('save-reward-button')));
      expect(posts, 0);
      await _enter(tester, 'reward-cost-field', '25');
      await _tap(tester, find.byKey(const Key('save-reward-button')));
      expect(find.text('Try a different name.'), findsOneWidget);
      expect(_fieldText(tester, 'reward-cost-field'), '25');
      await _enter(tester, 'reward-name-field', 'House iced latte');
      await _tap(tester, find.byKey(const Key('save-reward-button')));
      expect(find.text('Any regular size.'), findsOneWidget);
      await _tap(tester, find.byTooltip('Edit House iced latte'));
      await _enter(tester, 'reward-cost-field', '30');
      await _tap(tester, find.byKey(const Key('save-reward-button')));
      expect(find.text('30 points'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('toggle-88')));
      expect(find.text('PAUSED'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('toggle-88')));
      expect(find.text('ACTIVE'), findsOneWidget);
      await _tap(tester, find.byTooltip('Refresh rewards'));
      expect(find.text('30 points'), findsOneWidget);
      expect(patches, 3);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('both charts follow the reporting filter across Owner widths', (
    tester,
  ) async {
    final queries = <Map<String, String>>[];
    final app = _app((request) async {
      if (request.url.path.endsWith('/sessions')) return _session();
      if (!request.url.path.endsWith('/dashboard')) return _overview(request);
      queries.add(request.url.queryParameters);
      final filtered = request.url.queryParameters.isNotEmpty;
      return _reportDashboard(
        series: [
          {
            'startDate': '2026-11-28',
            'endDate': '2026-11-28',
            'purchaseCents': filtered ? 250 : 2475,
            'pointsIssued': filtered ? 3 : 49,
            'pointsRedeemed': filtered ? 0 : 20,
          },
        ],
      );
    });
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app);
    await _signIn(tester);
    final lines = find.byType(LineChart);
    final bars = find.byType(BarChart);
    expect(
      tester.widget<LineChart>(lines).data.lineBarsData.single.spots.single.y,
      24.75,
    );
    expect(
      tester
          .widget<BarChart>(bars)
          .data
          .barGroups
          .single
          .barRods
          .map((rod) => rod.toY),
      [49, 20],
    );

    final trigger = find.byKey(const Key('reporting-period'));
    await _tap(tester, trigger);
    final firstOption = find.widgetWithText(MenuItemButton, 'All time');
    expect(
      tester.getTopLeft(firstOption).dy - tester.getBottomLeft(trigger).dy,
      greaterThanOrEqualTo(8),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(firstOption, findsNothing);
    await _tap(tester, trigger);
    await _tap(tester, find.widgetWithText(MenuItemButton, 'Today'));
    expect(queries.last['startDate'], queries.last['endDate']);
    expect(
      tester.widget<LineChart>(lines).data.lineBarsData.single.spots.single.y,
      2.50,
    );
    expect(
      tester
          .widget<BarChart>(bars)
          .data
          .barGroups
          .single
          .barRods
          .map((rod) => rod.toY),
      [3, 0],
    );
    await _tap(tester, find.widgetWithText(TextButton, 'View values').first);
    expect(find.text('2026-11-28'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(r'$2.50'),
      ),
      findsOneWidget,
    );
    await _tap(tester, find.text('Close'));
    for (final width in [1024.0, 768.0, 320.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpAndSettle();
      expect(lines, findsOneWidget);
      expect(bars, findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'dashboard rejects late results after changing the date and shows load errors',
    (tester) async {
      final initial = Completer<http.Response>();
      final queries = <Map<String, String>>[];
      var fail = true;
      final app = _app((request) async {
        if (request.url.path.endsWith('/sessions')) return _session();
        if (!request.url.path.endsWith('/dashboard')) return _overview(request);
        queries.add(request.url.queryParameters);
        if (queries.length == 1) return initial.future;
        if (fail) return _error(500, 'INTERNAL_ERROR');
        return _reportDashboard(purchases: 7);
      });
      await tester.pumpWidget(app);
      await _enter(tester, 'owner.email', 'ari@example.test');
      await _enter(tester, 'owner.password', 'Fixture1!');
      await _tap(tester, find.text('Sign in'), settle: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const Key('reporting-period')),
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 350));
      await _tap(tester, find.text('Today').last);
      expect(queries[1]['startDate'], isNotNull);
      expect(queries[1]['startDate'], queries[1]['endDate']);
      expect(
        find.text('The server could not complete the request. Try again.'),
        findsOneWidget,
      );
      fail = false;
      await _tap(tester, find.text('Try again'));
      expect(find.text('7'), findsOneWidget);
      expect(find.text('Recorded purchase value'), findsOneWidget);
      expect(find.text('No loyalty activity yet.'), findsOneWidget);
      initial.complete(_reportDashboard(purchases: 99));
      await tester.pumpAndSettle();
      expect(find.text('99'), findsNothing);
      expect(queries[2], queries[1]);

      await _tap(tester, find.byKey(const Key('reporting-period')));
      await _tap(tester, find.text('Custom range').last);
      await _tap(tester, find.byTooltip('Switch to input'));
      final dates = find.descendant(
        of: find.byType(DateRangePickerDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(dates.first, '11/30/2020');
      await tester.enterText(dates.last, '11/29/2020');
      await _tap(tester, find.text('OK'));
      expect(find.text('Invalid range.'), findsOneWidget);
      expect(queries, hasLength(3));
      await tester.enterText(dates.last, '12/01/2020');
      await _tap(tester, find.text('OK'));
      expect(queries.last, {
        'startDate': '2020-11-30',
        'endDate': '2020-12-01',
      });
    },
  );

  testWidgets(
    'narrow records show historical fields, paginate, refresh and reset on café switch',
    (tester) async {
      _narrow(tester, width: 320);
      final requests = <Uri>[];
      var failFirstLoad = true;
      final app = _app((request) async {
        if (request.url.path.endsWith('/sessions')) return _session();
        if (!request.url.path.contains('/manage/') ||
            request.url.path.endsWith('/manage/subscription')) {
          return _overview(request);
        }
        requests.add(request.url);
        if (failFirstLoad) {
          failFirstLoad = false;
          return _error(403, 'FORBIDDEN');
        }
        if (request.url.path.contains('/82/')) return _json({'records': []});
        if (request.url.path.endsWith('/redemptions')) {
          return _json({
            'records': [
              {
                'id': 10,
                'rewardName': 'Original latte',
                'memberId': 'M1028',
                'pointsSpent': 20,
                'staffName': 'Past cashier',
                'staffAccountId': 17,
                'confirmedAt': '2026-11-29T01:00:00.000000Z',
              },
            ],
          });
        }
        final second = request.url.queryParameters['cursor'] == 'next';
        return _json({
          'records': [
            {
              'id': second ? 1 : 2,
              'receiptReference': second ? 'FIRST' : 'LATEST',
              'memberId': 'M1028',
              'amountCents': 2475,
              'awardedPoints': 24,
              'pointsPerDollar': 1,
              'roundingMode': 'FLOOR',
              'staffAccountId': 17,
              'staffName': 'Past cashier',
              'createdAt': '2026-11-29T01:00:00.000000Z',
            },
          ],
          'nextCursor': second ? null : 'next',
        });
      });
      await tester.pumpWidget(app);
      await _signIn(tester);
      await _navigate(tester, 'Transactions');
      expect(find.textContaining('You do not have permission'), findsOneWidget);
      await _tap(tester, find.text('Try again'));
      expect(find.text('Purchase #2 · LATEST'), findsOneWidget);
      expect(find.text('1 pts/USD · FLOOR'), findsOneWidget);
      expect(find.text('Staff Past cashier (#17)'), findsOneWidget);
      expect(find.textContaining('11/29/2026'), findsOneWidget);
      await _tap(tester, find.text('Next'));
      expect(find.text('Purchase #1 · FIRST'), findsOneWidget);
      expect(requests.last.queryParameters['cursor'], 'next');
      await _tap(tester, find.text('Previous'));
      expect(find.text('Purchase #2 · LATEST'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('reporting-period')));
      await _tap(tester, find.text('Last 7 days').last);
      expect(requests.last.queryParameters, contains('startDate'));
      await _tap(tester, find.text('Redemptions'));
      expect(find.text('Redemption #10 · Original latte'), findsOneWidget);
      expect(find.text('20 points deducted'), findsOneWidget);
      expect(requests.last.queryParameters, contains('endDate'));
      await _tap(tester, find.byTooltip('Refresh records'));
      expect(requests.last, requests[requests.length - 2]);
      await _tap(tester, find.byTooltip('Open navigation menu'));
      await _tap(tester, find.byTooltip('Switch café'));
      await _tap(tester, find.widgetWithText(MenuItemButton, 'Evening Café'));
      expect(find.text('No purchases in this period.'), findsOneWidget);
      expect(requests.last.queryParameters, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'subscription shows simulated plan, retries failed activation and clears expired sessions',
    (tester) async {
      _narrow(tester, width: 320);
      var posts = 0;
      var status = 'NOT_ACTIVATED';
      var unauthorized = false;
      final app = _app((request) async {
        if (request.url.path.endsWith('/sessions')) return _session();
        if (!request.url.path.endsWith('/subscription')) {
          return _overview(request);
        }
        if (request.method == 'POST') {
          if (++posts == 1) return _error(503, 'INTERNAL_ERROR');
          status = 'ACTIVE';
        }
        if (unauthorized) return _error(401, 'UNAUTHENTICATED');
        return _json({
          'subscription': {
            'planName': 'Monthly café plan',
            'monthlyPriceCents': 1499,
            'currency': 'USD',
            'status': status,
            if (status != 'NOT_ACTIVATED') ...{
              'startedAt': '2026-10-29T01:00:00.000000Z',
              'renewsAt': '2026-11-29T01:00:00.000000Z',
            },
          },
        });
      });
      await tester.pumpWidget(app);
      await _signIn(tester);
      await _navigate(tester, 'Subscription');
      expect(find.text('Not activated'), findsOneWidget);
      expect(find.text(r'USD $14.99 per month'), findsOneWidget);
      expect(find.textContaining('Simulated billing'), findsOneWidget);
      await _tap(tester, find.text('Start Demo Subscription'));
      expect(
        find.text('The server could not complete the request. Try again.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Start Demo Subscription'));
      expect(find.text('Active'), findsOneWidget);
      expect(find.textContaining('Renewal due'), findsOneWidget);
      expect(find.text('Start Demo Subscription'), findsNothing);
      status = 'EXPIRED';
      await _tap(tester, find.byTooltip('Refresh subscription'));
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Start Demo Subscription'), findsNothing);
      unauthorized = true;
      await _tap(tester, find.byTooltip('Refresh subscription'));
      expect(find.text('Sign in'), findsOneWidget);
      expect(app.api.token, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}

PherkCoffeeApplication _app(
  Future<http.Response> Function(http.Request) respond,
) => PherkCoffeeApplication(
  api: ApiClient(
    Uri.parse('https://fixture.invalid'),
    httpClient: MockClient(respond),
  ),
);

Map<String, dynamic> _body(http.Request request) =>
    jsonDecode(request.body) as Map<String, dynamic>;

http.Response _session() => _json({
  'token': 'fixture-token',
  'user': {
    'roles': [
      {'cafeId': 43, 'cafeName': 'Morning Café', 'role': 'manager'},
      {'cafeId': 82, 'cafeName': 'Evening Café', 'role': 'manager'},
    ],
  },
}, 201);

Map<String, Object> _staff(String name, {bool active = true}) => {
  'accountId': 7,
  'name': name,
  'email': 'second@example.test',
  'isActive': active,
};

http.Response _reportDashboard({
  int purchases = 0,
  List<Map<String, Object>>? series,
}) => _json({
  'metrics': {
    'totalMembers': 0,
    'recordedPurchases': purchases,
    'totalPurchaseCents': 0,
    'totalPointsIssued': 0,
    'totalPointsRedeemed': 0,
    'confirmedRedemptions': 0,
  },
  'recentActivity': [],
  'timeSeries': ?series,
});

http.Response _overview(http.Request request) {
  expect(request.headers['authorization'], 'Bearer fixture-token');
  if (request.url.path.endsWith('/dashboard')) {
    return _reportDashboard();
  }
  if (request.url.path.endsWith('/manage/subscription')) {
    return _json({
      'subscription': {'status': 'ACTIVE'},
    });
  }
  if (request.url.path.endsWith('/earning-rule')) {
    return _json({
      'earningRule': {'pointsPerDollar': 1, 'roundingMode': 'FLOOR'},
    });
  }
  throw StateError(
    'Unexpected API request ${request.method} ${request.url.path}',
  );
}

http.Response _error(int status, String code, {Map<String, String>? fields}) =>
    _json({
      'error': {'code': code, 'message': 'Fixture error', 'fields': ?fields},
    }, status);

http.Response _json(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void _narrow(WidgetTester tester, {double width = 360}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 760);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openRegistration(WidgetTester tester) =>
    _tap(tester, find.text('Register a café'));

Future<void> _registrationFields(WidgetTester tester) async {
  await _enter(tester, 'owner.name', 'Ari Owner');
  await _enter(tester, 'owner.email', 'ARI@EXAMPLE.TEST');
  await _enter(tester, 'owner.password', 'Fixture1!');
  await _enter(tester, 'cafe.name', 'Morning Café');
  await _enter(tester, 'cafe.location', 'Phnom Penh');
  await _enter(tester, 'cafe.description', 'Neighborhood café');
}

Future<void> _signIn(WidgetTester tester) async {
  await _enter(tester, 'owner.email', 'ari@example.test');
  await _enter(tester, 'owner.password', 'Fixture1!');
  await _tap(tester, find.text('Sign in'));
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> _navigate(
  WidgetTester tester,
  String section, {
  bool settle = true,
}) async {
  final drawer = find.byTooltip('Open navigation menu');
  if (drawer.evaluate().isNotEmpty) await _tap(tester, drawer);
  final link = find.widgetWithText(ListTile, section);
  await _tap(tester, link, settle: settle);
  if (!settle) await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tap(
  WidgetTester tester,
  Finder target, {
  bool settle = true,
}) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextFormField>(find.byKey(ValueKey(key))).controller!.text;
