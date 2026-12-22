import 'package:flutter_test/flutter_test.dart';
import 'package:lifetime/core/config/app_flags.dart';
import 'package:lifetime/core/utils/milestone_ownership.dart';
import 'package:lifetime/features/auth/presentation/bloc/auth_cubit.dart';

void main() {
  test('en modo local siempre permite borrar', () {
    expect(AppFlags.kIsCloudEnabled, isFalse);
    expect(
      canDeleteMilestone(
        milestoneUserId: '',
        authState: const AuthUnauthenticated(),
      ),
      isTrue,
    );
    expect(
      canDeleteMilestone(
        milestoneUserId: 'someone-else',
        authState: const AuthUnauthenticated(),
      ),
      isTrue,
    );
  });
}
