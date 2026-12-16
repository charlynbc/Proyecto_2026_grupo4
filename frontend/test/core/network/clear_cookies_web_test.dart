// El adaptador web solo compila en el navegador. Se corre con
// `flutter test --platform chrome test/core/network/clear_cookies_web_test.dart`.
@TestOn('browser')
library;

import 'package:agenda_medica/core/network/http_client_adapter_web.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('en la web borrar las cookies no hace nada y no falla', () async {
    final dio = Dio();
    await configureCredentials(dio);

    await expectLater(clearCookies(dio), completes);
  });
}
