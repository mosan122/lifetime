// test/features/auth/presentation/bloc/auth_cubit_test.dart
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lifetime/core/failures/failure.dart';
import 'package:lifetime/core/services/google_drive_reauth_bridge.dart';
import 'package:lifetime/core/services/premium_service.dart';
import 'package:lifetime/features/auth/data/datasources/auth_local_persistence.dart';
import 'package:lifetime/features/auth/domain/entities/auth_user.dart';
import 'package:lifetime/features/auth/domain/repositories/auth_repository.dart';
import 'package:lifetime/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:lifetime/features/profile/data/datasources/user_profile_local_datasource.dart';
import 'package:lifetime/features/profile/domain/entities/user_profile_details.dart';
import 'package:lifetime/features/profile/domain/repositories/profile_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show SupabaseClient, GoTrueClient, User;

class MockAuthRepository extends Mock implements AuthRepository {}

class MockProfileRepository extends Mock implements ProfileRepository {}

class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockGoTrueClient extends Mock implements GoTrueClient {}

class MockUser extends Mock implements User {}

class MockAuthLocalPersistence extends Mock implements AuthLocalPersistence {}

class MockUserProfileLocalDataSource extends Mock
    implements UserProfileLocalDataSource {}

class FakeUserProfileDetails extends Fake implements UserProfileDetails {}

void main() {
  late MockAuthRepository mockRepo;
  late MockProfileRepository mockProfileRepo;
  late PremiumService premiumService;
  late MockSupabaseClient mockSupabase;
  late MockGoTrueClient mockGoTrue;
  late MockUser mockSupaUser;
  late MockAuthLocalPersistence mockPersistence;
  late MockUserProfileLocalDataSource mockUserProfileLocal;
  late GoogleDriveReauthBridge driveReauthBridge;

  const tUser = AuthUser(
    id: 'goog-1',
    email: 'test@gmail.com',
    displayName: 'Test User',
    photoUrl: null,
    accessToken: 'token-abc',
  );

  UserProfileDetails makeProfile({required bool isPremium}) =>
      UserProfileDetails(
        userId: 'supa-uid-1',
        email: tUser.email,
        displayName: 'Test User',
        isPremium: isPremium,
      );

  setUpAll(() {
    registerFallbackValue(FakeUserProfileDetails());
  });

  setUp(() {
    mockRepo = MockAuthRepository();
    mockProfileRepo = MockProfileRepository();
    SharedPreferences.setMockInitialValues({});
    premiumService = PremiumService();

    mockSupabase = MockSupabaseClient();
    mockGoTrue = MockGoTrueClient();
    mockSupaUser = MockUser();
    mockPersistence = MockAuthLocalPersistence();
    mockUserProfileLocal = MockUserProfileLocalDataSource();
    driveReauthBridge = GoogleDriveReauthBridge();

    when(() => mockSupabase.auth).thenReturn(mockGoTrue);
    when(() => mockGoTrue.currentUser).thenReturn(mockSupaUser);
    when(() => mockSupaUser.id).thenReturn('supa-uid-1');
    when(() => mockSupaUser.emailConfirmedAt)
        .thenReturn('2026-01-01T00:00:00Z');

    when(() => mockPersistence.read()).thenAnswer((_) async => null);
    when(
      () => mockPersistence.save(
        userId: any(named: 'userId'),
        email: any(named: 'email'),
        isPremiumCached: any(named: 'isPremiumCached'),
        emailVerified: any(named: 'emailVerified'),
      ),
    ).thenAnswer((_) async {});
    when(() => mockPersistence.clear()).thenAnswer((_) async {});

    when(() => mockUserProfileLocal.getByUserId(any()))
        .thenAnswer((_) async => null);
    when(
      () => mockUserProfileLocal.patchGoogleDriveLink(
        userId: any(named: 'userId'),
        linked: any(named: 'linked'),
        accountEmail: any(named: 'accountEmail'),
      ),
    ).thenAnswer((_) async {});
    when(() => mockUserProfileLocal.put(any())).thenAnswer((_) async {});

    when(
      () => mockProfileRepo.upsertProfileAfterLogin(
        userId: any(named: 'userId'),
        email: any(named: 'email'),
      ),
    ).thenAnswer((_) async => const Right(false));
  });

  AuthCubit makeCubit() => AuthCubit(
        mockRepo,
        premiumService,
        mockProfileRepo,
        mockSupabase,
        mockPersistence,
        mockUserProfileLocal,
        driveReauthBridge,
      );

  void stubAuthenticatedSession({required bool isPremium}) {
    when(() => mockRepo.loadVerifiedUserFromSession())
        .thenAnswer((_) async => tUser);
    when(
      () => mockProfileRepo.fetchUserProfile(
        userId: 'supa-uid-1',
        emailFallback: tUser.email,
      ),
    ).thenAnswer((_) async => Right(makeProfile(isPremium: isPremium)));
  }

  test('initial state is AuthUnauthenticated', () {
    final cubit = makeCubit();
    expect(cubit.state, const AuthUnauthenticated());
    return cubit.close();
  });

  group('checkCurrentUser', () {
    test(
        'emits Authenticated(isPremium: false) when session exists and no premium stored',
        () async {
      stubAuthenticatedSession(isPremium: false);
      final cubit = makeCubit();
      final done = expectLater(
        cubit.stream,
        emitsInOrder([
          const AuthAuthenticated(
            tUser,
            isPremium: false,
            needsOnboarding: false,
            googleDriveLinked: true,
          ),
        ]),
      );
      await cubit.checkCurrentUser();
      await done;
      await cubit.close();
    });

    test(
        'emits Authenticated(isPremium: true) when session exists and premium stored',
        () async {
      stubAuthenticatedSession(isPremium: true);
      final cubit = makeCubit();
      final done = expectLater(
        cubit.stream,
        emitsInOrder([
          const AuthAuthenticated(
            tUser,
            isPremium: true,
            needsOnboarding: false,
            googleDriveLinked: true,
          ),
        ]),
      );
      await cubit.checkCurrentUser();
      await done;
      await cubit.close();
    });

    test('emits Unauthenticated when no session', () async {
      when(() => mockGoTrue.currentUser).thenReturn(null);
      final cubit = makeCubit();
      final done = expectLater(
        cubit.stream,
        emitsInOrder([const AuthUnauthenticated()]),
      );
      await cubit.checkCurrentUser();
      await done;
      await cubit.close();
    });
  });

  group('signInWithGoogle', () {
    test('emits [Authenticating, Authenticated(isPremium: false)] on success',
        () async {
      when(() => mockRepo.beginGoogleOAuth())
          .thenAnswer((_) async => const Right(unit));
      when(() => mockRepo.waitForOAuthSessionVerified())
          .thenAnswer((_) async => const Right(unit));
      stubAuthenticatedSession(isPremium: false);

      final cubit = makeCubit();
      final done = expectLater(
        cubit.stream,
        emitsInOrder([
          const AuthAuthenticating(),
          const AuthAuthenticated(
            tUser,
            isPremium: false,
            needsOnboarding: false,
            googleDriveLinked: true,
          ),
        ]),
      );
      await cubit.signInWithGoogle();
      await done;
      await cubit.close();
    });

    test('emits [Authenticating, Unauthenticated] when cancelled', () async {
      when(() => mockRepo.beginGoogleOAuth()).thenAnswer(
        (_) async => const Left(AuthFailure('Sign-in cancelled')),
      );

      final cubit = makeCubit();
      final done = expectLater(
        cubit.stream,
        emitsInOrder([
          const AuthAuthenticating(),
          const AuthUnauthenticated(error: 'Sign-in cancelled'),
        ]),
      );
      await cubit.signInWithGoogle();
      await done;
      await cubit.close();
    });
  });

  group('signOut', () {
    test('emits Unauthenticated after sign out', () async {
      stubAuthenticatedSession(isPremium: false);
      when(() => mockRepo.signOut())
          .thenAnswer((_) async => const Right(unit));

      final cubit = makeCubit();
      await cubit.checkCurrentUser();

      final done = expectLater(
        cubit.stream,
        emitsInOrder([const AuthUnauthenticated()]),
      );
      await cubit.signOut();
      await done;
      await cubit.close();
    });
  });

  group('setPremium', () {
    test('emits AuthAuthenticated(isPremium: true) when called with true',
        () async {
      stubAuthenticatedSession(isPremium: false);
      final cubit = makeCubit();
      await cubit.checkCurrentUser();

      final done = expectLater(
        cubit.stream,
        emitsInOrder([
          const AuthAuthenticated(
            tUser,
            isPremium: true,
            needsOnboarding: false,
            googleDriveLinked: true,
          ),
        ]),
      );
      await cubit.setPremium(true);
      await done;
      await cubit.close();
    });

    test('does not emit when state is Unauthenticated', () async {
      final cubit = makeCubit();
      final emissions = <AuthState>[];
      final sub = cubit.stream.listen(emissions.add);
      await cubit.setPremium(true);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(emissions, isEmpty);
      await cubit.close();
    });
  });
}
