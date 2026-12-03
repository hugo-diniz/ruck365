/// Pont vers le code Android (Java) : mêmes fonctions que la v2 (COROS, notifications,
/// widget, sauvegarde, icône, bips…), appelées par leur nom.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'store.dart';

class Native {
  static final Native I = Native._();
  Native._() {
    native.setMethodCallHandler(_onCall);
  }

  /// Appelé par Android : événements COROS, retour au premier plan, ouverture d'une page.
  final _events = StreamController<(String, dynamic)>.broadcast();
  Stream<(String, dynamic)> get events => _events.stream;

  bool available = !kIsWeb;

  Future<dynamic> _onCall(MethodCall c) async {
    _events.add((c.method, c.arguments));
    return null;
  }

  Future<T?> call<T>(String name, [List<Object?> args = const []]) async {
    if (!available) return null;
    try {
      return await native.invokeMethod<T>('bridge', {'m': name, 'a': args});
    } on MissingPluginException {
      available = false;
      return null;
    } catch (e) {
      debugPrint('native $name: $e');
      return null;
    }
  }

  Future<String> str(String name, [List<Object?> args = const []]) async => (await call<String>(name, args)) ?? '';
  Future<bool> flag(String name, [List<Object?> args = const []]) async => (await call<bool>(name, args)) ?? false;

  Future<Map<String, dynamic>> corosState() async {
    try {
      return jsonDecode(await str('corosState')) as Map<String, dynamic>;
    } catch (_) {
      return {'connected': false};
    }
  }
}
