import 'package:supabase_flutter/supabase_flutter.dart';

/// Stub for Web builds where `dart:io` loopback HTTP servers are unavailable.
Future<AuthResponse?> signInWithGoogleDesktopOAuth(SupabaseClient client) async {
  await client.auth.signInWithOAuth(OAuthProvider.google);
  return null;
}
