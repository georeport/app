import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'token_endpoint.dart';

/// The server's sign-in page, shown by the system and not by the app, so
/// that the app never sees the user's password.
abstract interface class SignInPage {
  /// Shows [authorizeUri] and returns the link to [redirectUri] that the page
  /// answers with, or null when there is none because the page was closed.
  Future<Uri?> open(Uri authorizeUri, Uri redirectUri);

  /// Gives up on the page. Does nothing when none is open.
  void close();
}

/// Apple's own window for signing in. It lies on top of the app, hands the
/// answer to this app only, and tells when it is closed.
/// The other side is `ios/Runner/SignInWindow.swift`.
class SignInWindow implements SignInPage {
  SignInWindow([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel('georeport/sign_in');

  final MethodChannel _channel;

  @override
  Future<Uri?> open(Uri authorizeUri, Uri redirectUri) async {
    try {
      final link = await _channel.invokeMethod<String>('open', {
        'url': '$authorizeUri',
        'scheme': redirectUri.scheme,
      });
      return link == null ? null : Uri.parse(link);
    } on PlatformException catch (error) {
      debugPrint('Could not open the sign-in window: $error');
      throw signInPageNotOpened;
    }
  }

  @override
  void close() => unawaited(_channel.invokeMethod<void>('close'));
}

/// Opens [uri] outside the app, returning false when nothing could handle it.
typedef UrlOpener = Future<bool> Function(Uri uri);

/// The deep links arriving back into the app.
///
/// A function rather than a stream because it is subscribed to per attempt,
/// matching how the underlying platform stream is consumed.
typedef CallbackLinks = Stream<Uri> Function();

/// The system browser. It does not tell when the page is closed, so somebody
/// has to call [close].
class BrowserSignInPage implements SignInPage {
  BrowserSignInPage({UrlOpener? openUrl, CallbackLinks? callbackLinks})
    : _openUrl = openUrl ?? _openInSystemBrowser,
      _callbackLinks = callbackLinks ?? (() => AppLinks().uriLinkStream);

  final UrlOpener _openUrl;
  final CallbackLinks _callbackLinks;

  Completer<Uri?>? _answer;

  /// The `state` of the attempts before this one. The browser page stays open
  /// after [close], and an answer from it that nobody waits for is delivered
  /// to the next attempt. It must not end that one.
  final _earlier = <String>{};

  @override
  Future<Uri?> open(Uri authorizeUri, Uri redirectUri) async {
    final answer = _answer = Completer<Uri?>();
    // Subscribe before launching so a fast redirect cannot be missed, and
    // always cancel the subscription: a leftover listener would swallow a
    // later attempt's callback.
    final subscription = _callbackLinks().listen((uri) {
      final matches =
          uri.scheme == redirectUri.scheme &&
          uri.host == redirectUri.host &&
          uri.path == redirectUri.path &&
          !_earlier.contains(uri.queryParameters['state']);
      if (matches && !answer.isCompleted) {
        answer.complete(uri);
      }
    });
    try {
      if (!await _openUrl(authorizeUri)) {
        throw signInPageNotOpened;
      }
      return await answer.future;
    } finally {
      if (authorizeUri.queryParameters['state'] case final String state) {
        _earlier.add(state);
      }
      await subscription.cancel();
    }
  }

  @override
  void close() {
    final answer = _answer;
    if (answer != null && !answer.isCompleted) {
      answer.complete(null);
    }
  }

  static Future<bool> _openInSystemBrowser(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException catch (error) {
      debugPrint('Could not open the browser: $error');
      return false;
    }
  }
}

const signInPageNotOpened = OAuthFlowException(
  'Could not open the sign-in page.',
  problem: SignInProblem.notOpened,
);
