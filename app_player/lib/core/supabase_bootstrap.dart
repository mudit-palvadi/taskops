import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

bool get isSupabaseConfigured =>
    supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

bool _initialized = false;

/// Initialises the backend client when build-time configuration is present.
/// Tests inject a fake repository and never call this.
Future<void> bootstrapSupabase() async {
  if (!isSupabaseConfigured || _initialized) return;
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabaseAnonKey,
  );
  _initialized = true;
}

SupabaseClient get supabaseClient => Supabase.instance.client;
