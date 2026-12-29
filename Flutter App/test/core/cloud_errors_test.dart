import 'dart:io';

import 'package:billora/core/data/supabase_table.dart';
import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/auth/data/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('sign-in errors become messages a shopkeeper can act on', () {
    String message(String text, String status) =>
        mapAuthError(AuthException(text, statusCode: status)).message;

    expect(message('Invalid login credentials', '400'),
        'Wrong email or password.');
    expect(message('Email not confirmed', '400'), contains('Confirm'));
    expect(message('User already registered', '422'), contains('Sign in'));
    expect(message('Request rate limit reached', '429'), contains('Wait'));
  });

  test('no answer from the server is a retryable network error', () {
    expect(mapAuthError(const AuthException('ClientException')),
        isA<NetworkException>());
    expect(mapCloudError(http.ClientException('closed')),
        isA<NetworkException>());
    expect(mapCloudError(const SocketException('offline')),
        isA<NetworkException>());
  });

  test('missing tables point to the setup script', () {
    const error = PostgrestException(message: 'not found', code: 'PGRST205');
    expect(mapCloudError(error).message, contains('schema.sql'));
  });

  test('our own errors pass through unchanged', () {
    const error = DataFormatException('That record no longer exists.');
    expect(mapCloudError(error), same(error));
  });
}
