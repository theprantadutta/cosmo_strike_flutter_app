import 'package:cosmo_strike_flutter_app/services/unified_user_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool resume({
    bool jwtValid = true,
    String? owner = 'fb-1',
    String? cached = 'backend-1',
    String? jwtUser = 'backend-1',
    bool settled = true,
  }) => canFastResume(
    jwtValid: jwtValid,
    firebaseUid: 'fb-1',
    cachedOwnerUid: owner,
    cachedUserId: cached,
    jwtUserId: jwtUser,
    firstPullSettled: settled,
  );

  group('canFastResume', () {
    test('returning player with a matching cache opens Home at once', () {
      expect(resume(), isTrue);
    });

    test('blocks when the token expired', () {
      expect(resume(jwtValid: false), isFalse);
    });

    test('blocks when the cache is another account, or has no owner', () {
      expect(resume(owner: 'fb-2'), isFalse);
      expect(resume(owner: null), isFalse);
    });

    test('blocks when profile and token are different accounts', () {
      expect(resume(cached: 'backend-2'), isFalse);
      expect(resume(cached: null, jwtUser: null), isFalse);
    });

    test('blocks until the one-time cloud restore has run', () {
      expect(resume(settled: false), isFalse);
    });
  });
}
