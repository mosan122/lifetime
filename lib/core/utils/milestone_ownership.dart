import '../../features/auth/presentation/bloc/auth_cubit.dart';
import '../config/app_flags.dart';

/// En modo local el dueño del dispositivo puede borrar cualquier hito.
/// En modo nube: hito local (`userId` vacío) o coincidente con la sesión.
bool canDeleteMilestone({
  required String milestoneUserId,
  required AuthState authState,
}) {
  if (!AppFlags.kIsCloudEnabled) return true;
  final ownerId = milestoneUserId.trim();
  if (ownerId.isEmpty) return true;
  if (authState is AuthAuthenticated) {
    return authState.user.id.trim() == ownerId;
  }
  return false;
}
