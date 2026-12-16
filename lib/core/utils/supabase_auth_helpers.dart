import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_flags.dart';

String currentSupabaseAuthUserId() {
  if (!AppFlags.kIsCloudEnabled) return '';
  try {
    return (Supabase.instance.client.auth.currentUser?.id ?? '').trim();
  } catch (_) {
    return '';
  }
}
