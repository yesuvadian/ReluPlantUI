// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../infrastructure/api/api_client.dart';

/// A notification contact (SMS, WhatsApp or email). The API returns the address masked.
class Contact {
  const Contact({required this.id, required this.channel, required this.address, required this.verified, required this.optedOut, this.consentAt});

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
        id: j['id'] as String,
        channel: j['channel'] as String,
        address: j['address'] as String? ?? '',
        verified: j['verified'] as bool? ?? false,
        optedOut: j['opted_out'] as bool? ?? false,
        consentAt: j['consent_at'] == null ? null : DateTime.tryParse(j['consent_at'] as String),
      );

  final String id;
  final String channel;
  final String address;
  final bool verified;
  final bool optedOut;
  final DateTime? consentAt;

  /// Notifications reach this contact only when verified and not opted out.
  bool get active => verified && !optedOut;
}

/// My settings: name, contacts and push tokens.
class ProfileRepository {
  ProfileRepository(this._dio);

  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  Future<List<Contact>> contacts() => _call(() async {
        final r = await _dio.get<List<dynamic>>('/me/contacts');
        return [for (final c in (r.data ?? const [])) Contact.fromJson(c as Map<String, dynamic>)];
      });

  /// Adds or replaces the contact for a channel; the API sends a 6-digit code to it. [consent] must be true.
  Future<Contact> addContact({required String channel, required String address, required bool consent}) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/me/contacts', data: {'channel': channel, 'address': address, 'consent': consent});
        return Contact.fromJson(r.data!);
      });

  Future<Contact> verifyContact(String id, String code) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/me/contacts/$id/verify', data: {'code': code});
        return Contact.fromJson(r.data!);
      });

  Future<Contact> setOptOut(String id, {required bool optedOut}) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/me/contacts/$id/opt-out', data: {'opted_out': optedOut});
        return Contact.fromJson(r.data!);
      });

  Future<void> removeContact(String id) => _call(() => _dio.delete<void>('/me/contacts/$id'));

  /// `PATCH /me`: the user changes their own display name (1 to 200 characters). Email is managed by administrators.
  Future<void> updateName(String name) => _call(() => _dio.patch<void>('/me', data: {'name': name}));

  Future<String> registerPushToken({required String token, required String platform}) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/me/push-tokens', data: {'token': token, 'platform': platform});
        return r.data!['id'] as String;
      });

  Future<void> revokePushToken(String id) => _call(() => _dio.delete<void>('/me/push-tokens/$id'));
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) => ProfileRepository(ref.watch(dioProvider)));
