import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/services/biometric_service.dart';
import 'package:halo_apu_mobile/core/services/session_manager.dart';
import 'package:halo_apu_mobile/core/storage/secure_storage_helper.dart';
import 'package:halo_apu_mobile/data/api/api_client.dart';
import 'package:halo_apu_mobile/presentation/auth/login_screen.dart';
import 'package:halo_apu_mobile/presentation/profile/change_password_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> store = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      store[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    store.remove(key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    store.clear();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SafeSecureStorage.setStorageForTesting(_InMemorySecureStorage());
    SessionManager.instance.resetForTest();
  });

  tearDown(() {
    SessionManager.instance.resetForTest();
    SafeSecureStorage.clearMemoryCacheForTesting();
  });

  testWidgets('perubahan kata sandi hanya menutup sesi setelah API berhasil', (tester) async {
    final client = ApiClient();
    var accepted = false;
    final navigator = GlobalKey<NavigatorState>();
    client.dio.interceptors.insert(0, InterceptorsWrapper(onRequest: (request, handler) {
      expect(request.path, '/user/change-password');
      expect(request.data, {
        'current_password': 'old-password',
        'password': 'new-password',
        'password_confirmation': 'new-password',
      });
      if (accepted) {
        handler.resolve(Response(
          requestOptions: request,
          statusCode: 200,
          data: {'message': 'Kata sandi diubah'},
        ));
      } else {
        handler.reject(DioException(
          requestOptions: request,
          error: 'Password lama tidak sesuai',
        ));
      }
    }));
    SessionManager.instance.onNavigateToLogin = () {
      navigator.currentState!.pushReplacement(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Masuk kembali')),
      ));
    };
    await SafeSecureStorage.write('auth_token', 'fixture-token');
    final biometrics = BiometricService();
    await biometrics.setEnabled(true);
    await biometrics.saveBiometricCredentials(
      email: 'fixture@example.test',
      password: 'old-password',
      name: 'Fixture',
      role: 'user',
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(client)],
      child: MaterialApp(navigatorKey: navigator, home: const ChangePasswordScreen()),
    ));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'old-password');
    await tester.enterText(fields.at(1), 'new-password');
    await tester.enterText(fields.at(2), 'new-password');
    final save = find.text('Simpan Kata Sandi');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Password lama tidak sesuai'), findsOneWidget);
    expect(await SafeSecureStorage.read('auth_token'), 'fixture-token');
    expect(find.text('Masuk kembali'), findsNothing);

    accepted = true;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(await SafeSecureStorage.read('auth_token'), isNull);
    expect(await biometrics.getBiometricCredentials(), isNull);
    expect(SessionManager.instance.pendingSessionMessage, contains('berhasil diubah'));
    expect(find.text('Masuk kembali'), findsOneWidget);
  });

  testWidgets('LoginScreen displays and dismisses pending session message banner', (tester) async {
    await SessionManager.instance.handleSessionExpired(
      reason: 'Sesi Anda telah berakhir. Silakan login kembali.',
      navigate: false,
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: LoginScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('Sesi Anda telah berakhir. Silakan login kembali.'),
      findsOneWidget,
    );
    expect(SessionManager.instance.pendingSessionMessage, isNull);

    await tester.tap(find.byTooltip('Tutup'));
    await tester.pump();

    expect(
      find.text('Sesi Anda telah berakhir. Silakan login kembali.'),
      findsNothing,
    );
  });

  testWidgets('LoginScreen shows inline validation error for empty fields', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: LoginScreen(),
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Login sebagai User'));
    await tester.tap(find.text('Login sebagai User'));
    await tester.pump();

    expect(
      find.text('Email/Username dan Password tidak boleh kosong'),
      findsOneWidget,
    );
  });
}
