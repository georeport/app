import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/auth/oauth_config.dart';
import 'package:georeport/src/auth/oauth_flow.dart';
import 'package:georeport/src/auth/sign_in_page.dart';
import 'package:georeport/src/auth/token_endpoint.dart';

import '../helpers/scripted_adapter.dart';

const _config = OAuthConfig(
  authorizeUrl: 'https://redmine.example.org/oauth/authorize',
  tokenUrl: 'https://redmine.example.org/oauth/token',
  clientId: 'client-abc',
  redirectUri: 'georeport://oauth/callback',
  scopes: ['view_issues'],
);

final _cancelled = throwsA(
  isA<OAuthFlowException>().having(
    (e) => e.problem,
    'problem',
    SignInProblem.cancelled,
  ),
);

Uri _answerTo(Uri authorizeUri) => Uri.parse(
  'georeport://oauth/callback'
  '?code=the-code&state=${authorizeUri.queryParameters['state']}',
);

OAuthFlow _flow(SignInPage page) => OAuthFlow(
  dio: Dio()
    ..httpClientAdapter = ScriptedAdapter([
      const ScriptedReply(200, {'access_token': 'at-1', 'expires_in': 3600}),
    ]),
  page: page,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the browser', () {
    late StreamController<Uri> links;
    late List<Uri> opened;
    late OAuthFlow flow;

    setUp(() {
      links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      opened = [];
      flow = _flow(
        BrowserSignInPage(
          callbackLinks: () => links.stream,
          openUrl: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );
    });

    test('is waited for until the user cancels', () async {
      expect(flow.isWaiting.value, isFalse);
      final result = expectLater(flow.authorize(_config), _cancelled);
      await pumpEventQueue();
      expect(flow.isWaiting.value, isTrue);

      flow.cancel();
      await result;

      expect(flow.isWaiting.value, isFalse);
    });

    test('may answer late without ending the next sign-in', () async {
      // The page is still open in the browser after cancelling.
      final first = expectLater(flow.authorize(_config), _cancelled);
      await pumpEventQueue();
      flow.cancel();
      await first;

      final second = flow.authorize(_config);
      await pumpEventQueue();
      links
        ..add(_answerTo(opened.first))
        // Any app can open such a link.
        ..add(Uri.parse('georeport://oauth/callback?error=no&state=other'))
        ..add(Uri.parse('georeport://oauth/callback?code=other'))
        ..add(_answerTo(opened.last));

      expect((await second).accessToken, 'at-1');
    });

    test('is used for one sign-in at a time', () async {
      final first = expectLater(flow.authorize(_config), _cancelled);
      await pumpEventQueue();

      final second = flow.authorize(_config);
      await first;
      expect(flow.isWaiting.value, isTrue);
      links.add(_answerTo(opened.last));

      expect((await second).accessToken, 'at-1');
      expect(flow.isWaiting.value, isFalse);
    });
  });

  group("Apple's window", () {
    const channel = MethodChannel('georeport/sign_in');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> calls;

    void answer(Future<Object?> Function(Uri authorizeUri) open) {
      calls = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method != 'open') {
          return null;
        }
        final arguments = call.arguments as Map<Object?, Object?>;
        expect(arguments['scheme'], 'georeport');
        return open(Uri.parse(arguments['url']! as String));
      });
    }

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('hands over the answer', () async {
      answer((uri) async => '${_answerTo(uri)}');
      final tokens = await _flow(SignInWindow()).authorize(_config);
      expect(tokens.accessToken, 'at-1');
    });

    test('is used on iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      answer((_) async => null);
      await expectLater(OAuthFlow().authorize(_config), _cancelled);
      expect(calls, contains('open'));
    });

    test('ends the sign-in when it is closed', () async {
      answer((_) async => null);
      await expectLater(_flow(SignInWindow()).authorize(_config), _cancelled);
    });

    test('says that it could not be opened', () async {
      answer((_) async => throw PlatformException(code: 'failed'));
      await expectLater(
        _flow(SignInWindow()).authorize(_config),
        throwsA(
          isA<OAuthFlowException>().having(
            (e) => e.problem,
            'problem',
            SignInProblem.notOpened,
          ),
        ),
      );
    });

    test('is closed when the sign-in takes too long', () async {
      answer((_) => Completer<Object?>().future);
      await expectLater(
        _flow(SignInWindow())
            .authorize(_config, timeout: const Duration(milliseconds: 50)),
        throwsA(
          isA<OAuthFlowException>().having(
            (e) => e.problem,
            'problem',
            SignInProblem.timedOut,
          ),
        ),
      );
      expect(calls.last, 'close');
    });
  });
}
