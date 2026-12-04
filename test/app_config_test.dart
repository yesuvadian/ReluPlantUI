import 'package:flutter_test/flutter_test.dart';
import 'package:relu_plant/app/config/app_config.dart';

void main() {
  test('runtime file values apply, build-time values win, URLs are normalized', () {
    final c = AppConfig.fromMap(
      {'environment': 'staging', 'api_base_url': 'https://api.example.com/', 'receive_timeout_seconds': 60},
      overrides: {'environment': 'production', 'api_base_url': ''},
    );
    expect(c.environment, 'production');
    expect(c.apiBaseUrl, 'https://api.example.com');
    expect(c.apiUrl, 'https://api.example.com/api/v1');
    expect(c.wsBaseUrl, 'wss://api.example.com');
    expect(c.socketUrl('/inbox/ws'), 'wss://api.example.com/api/v1/inbox/ws');
    expect(c.receiveTimeoutSeconds, 60);
    expect(c.connectTimeoutSeconds, 10);
  });

  test('defaults point at the local API', () {
    final c = AppConfig.fromMap(const {});
    expect(c.apiUrl, 'http://localhost:8000/api/v1');
    expect(c.isProduction, isFalse);
  });
}
