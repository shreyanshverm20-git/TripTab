/// Compile-time Supabase configuration passed via `--dart-define`.
///
/// Example:
/// ```
/// flutter run \
///   --dart-define=SUPABASE_URL=https://your-project.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=your-publishable-or-anon-key
/// ```
///
/// Never hardcode real URLs or keys in source control. When either value is
/// missing, the app falls back cleanly to the local in-memory mock service.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
