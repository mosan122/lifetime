import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/failures/failure.dart';
import '../../domain/entities/user_profile_details.dart';
import '../../domain/repositories/profile_repository.dart';

/// Perfil remoto desactivado (MVP local). Evita dependencia de Supabase en arranque.
class NoCloudProfileRepository implements ProfileRepository {
  static const _failure = NetworkFailure(
    'El perfil en la nube no está disponible en el modo local.',
  );

  @override
  Future<Either<Failure, UserProfileDetails>> fetchUserProfile({
    required String userId,
    required String emailFallback,
  }) async =>
      const Left(_failure);

  @override
  Future<Either<Failure, bool>> upsertProfileAfterLogin({
    required String userId,
    required String email,
  }) async =>
      const Left(_failure);

  @override
  Future<Either<Failure, UserProfileDetails>> saveUserProfile({
    required UserProfileDetails details,
    Uint8List? newAvatarBytes,
  }) async =>
      const Left(_failure);

  @override
  Future<Either<Failure, Unit>> setUserPremium({
    required String userId,
    required bool isPremium,
  }) async =>
      const Left(_failure);
}
