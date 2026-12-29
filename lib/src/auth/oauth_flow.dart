import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'oauth_config.dart';
import 'oauth_tokens.dart';
import 'pkce.dart';
import 'sign_in_page.dart';
import 'token_endpoint.dart';

/// Runs the OAuth2 authorization-code + PKCE flow: opens the authorize URL,
/// waits for the custom-scheme redirect back into the app, and exchanges the
/// code at the token endpoint.
///
/// The grant happens outside the app on purpose, in Apple's sign-in window or
/// in the system browser: the app never sees the user's password, only the
/// resulting tokens.
class OAuthFlow {
  OAuthFlow({Dio? dio, SignInPage? page})
    : _dio = dio ?? tokenEndpointDio(),
      _page =
          page ??
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
              ? SignInWindow()
              : BrowserSignInPage());

  final Dio _dio;
  final SignInPage _page;

  /// Whether the sign-in page is open and [cancel] would end the attempt.
  ValueListenable<bool> get isWaiting => _isWaiting;
  final _isWaiting = ValueNotifier(false);

  /// The latest attempt. There is one page, so a new attempt replaces it.
  Object? _attempt;

  /// Ends an attempt that waits for the sign-in page, with
  /// [SignInProblem.cancelled].
  void cancel() => _page.close();

  /// How long the sign-in page may take before the flow gives up.
  ///
  /// This one waits on a person, not on a server, so it is far longer than
  /// any network bound. Anything wrapping [authorize] in an outer timeout has
  /// to sit above this, or it will cut off sign-ins that are going fine.
  static const browserTimeout = Duration(minutes: 5);

  Future<OAuthTokens> authorize(
    OAuthConfig config, {
    Duration timeout = browserTimeout,
  }) async {
    final pkce = PkcePair.generate();
    final state = _randomState();
    final baseAuthorizeUri = Uri.parse(config.authorizeUrl);
    final authorizeUri = baseAuthorizeUri.replace(
      queryParameters: {
        // Anything already carried by the advertised URL stays.
        ...baseAuthorizeUri.queryParameters,
        'response_type': 'code',
        'client_id': config.clientId,
        'redirect_uri': config.redirectUri,
        'scope': config.scopes.join(' '),
        'state': state,
        'code_challenge': pkce.challenge,
        'code_challenge_method': 'S256',
      },
    );

    cancel();
    final attempt = _attempt = Object();
    _isWaiting.value = true;
    final Uri? callback;
    try {
      callback = await _page
          .open(authorizeUri, Uri.parse(config.redirectUri))
          .timeout(
            timeout,
            onTimeout: () {
              if (_attempt == attempt) {
                _page.close();
              }
              throw const OAuthFlowException(
                'Sign-in timed out.',
                problem: SignInProblem.timedOut,
              );
            },
          );
    } finally {
      if (_attempt == attempt) {
        _isWaiting.value = false;
      }
    }
    if (callback == null) {
      throw const OAuthFlowException(
        'The sign-in page was closed.',
        problem: SignInProblem.cancelled,
      );
    }
    final params = callback.queryParameters;
    // First of all: without the state this is not an answer to our request,
    // and any text in it is not from the server.
    if (params['state'] != state) {
      throw const OAuthFlowException('Sign-in was rejected: state mismatch.');
    }
    if (params['error'] case final String code) {
      throw _refused(code, params['error_description']);
    }
    final code = params['code'];
    if (code == null || code.isEmpty) {
      throw const OAuthFlowException('Sign-in returned no code.');
    }

    return _exchangeCode(config, code: code, verifier: pkce.verifier);
  }

  Future<OAuthTokens> _exchangeCode(
    OAuthConfig config, {
    required String code,
    required String verifier,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        config.tokenUrl,
        data: {
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': config.redirectUri,
          'client_id': config.clientId,
          'code_verifier': verifier,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
    } on DioException catch (error) {
      if (error.response?.data case {'error': final String code}) {
        final description = (error.response!.data as Map)['error_description'];
        throw _refused(code, description is String ? description : null);
      }
      rethrow;
    }
    return tokensFromResponseBody(response.data);
  }

  /// An error as OAuth defines it: [code] is for programs, [description] is
  /// for people but optional.
  static OAuthFlowException _refused(String code, String? description) {
    final hasDescription = description != null && description.isNotEmpty;
    return OAuthFlowException(
      hasDescription ? description : code,
      problem: code == 'access_denied'
          ? SignInProblem.declined
          : hasDescription
          ? SignInProblem.saidByServer
          : SignInProblem.incomplete,
    );
  }

  String _randomState() {
    final rng = Random.secure();
    return List.generate(32, (_) => rng.nextInt(16).toRadixString(16)).join();
  }
}
