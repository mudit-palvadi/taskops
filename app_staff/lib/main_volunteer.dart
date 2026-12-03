import 'package:flutter/material.dart';

import 'core/supabase_bootstrap.dart';
import 'staff_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await bootstrapSupabase();
  runApp(const StaffApp());
}
