class AppConfig {
  AppConfig._();

  static const useMockBackend = bool.fromEnvironment(
    'BCALL_USE_MOCK',
    defaultValue: false,
  );
  static const _configuredBaseUrl = String.fromEnvironment('BCALL_BASE_URL');
  static const _defaultBaseUrl = 'https://api.akagerainc.store';

  static String get baseUrl {
    final configured = _configuredBaseUrl.trim();
    if (configured.isNotEmpty) return configured;
    return _defaultBaseUrl;
  }

  static const defaultRegion = 'RW';
  static const mockOtp = String.fromEnvironment(
    'BCALL_MOCK_OTP',
    defaultValue: '123456',
  );
  static const pollingInterval = Duration(seconds: 5);
  static const identificationWindow = Duration(seconds: 180);
  static const outboxMaxAge = Duration(hours: 24);
  static const maxOutboxItems = 500;
  static const appGroupId = String.fromEnvironment(
    'BCALL_APP_GROUP',
    defaultValue: 'group.com.example.bcall',
  );
}
