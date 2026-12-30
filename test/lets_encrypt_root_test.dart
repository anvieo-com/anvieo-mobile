import 'dart:io';

import 'package:anvieo_mobile/core/api/lets_encrypt_root.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Sertifikat terbaca, juga bila sistem sudah memilikinya', () {
    final context = SecurityContext(withTrustedRoots: true);
    addLetsEncryptRoot(context);
    addLetsEncryptRoot(context);
  });
}
