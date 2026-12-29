import 'package:flutter/foundation.dart';

/// The signed-in account.
@immutable
class Shopkeeper {
  const Shopkeeper({required this.id, required this.email});

  final String id;
  final String email;
}
