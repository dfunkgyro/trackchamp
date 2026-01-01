import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  final String url;
  final String anonKey;
  final bool enabled;

  const SupabaseConfig({
    required this.url,
    required this.anonKey,
    required this.enabled,
  });

  static Future<SupabaseConfig> loadFromAssets() async {
    final content = await rootBundle.loadString('assets/.env');
    final values = _parseEnv(content);

    return SupabaseConfig(
      url: values['SUPABASE_URL'] ?? '',
      anonKey: values['SUPABASE_ANON_KEY'] ?? '',
      enabled: (values['USE_SUPABASE'] ?? 'true').toLowerCase() == 'true',
    );
  }

  static Map<String, String> _parseEnv(String content) {
    final values = <String, String>{};
    for (final line in LineSplitter.split(content)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        continue;
      }
      final separatorIndex = trimmed.indexOf('=');
      if (separatorIndex == -1) {
        continue;
      }
      final key = trimmed.substring(0, separatorIndex).trim();
      final value = trimmed.substring(separatorIndex + 1).trim();
      if (key.isNotEmpty) {
        values[key] = value;
      }
    }
    return values;
  }
}

class SupabaseService {
  static SupabaseService? _instance;
  final SupabaseClient client;
  final SupabaseConfig config;

  SupabaseService._(this.client, this.config);

  static SupabaseService get instance {
    final instance = _instance;
    if (instance == null) {
      throw StateError('SupabaseService has not been initialized.');
    }
    return instance;
  }

  static Future<void> initialize() async {
    final config = await SupabaseConfig.loadFromAssets();
    if (!config.enabled) {
      _instance = SupabaseService._(SupabaseClient('', ''), config);
      return;
    }
    if (config.url.isEmpty || config.anonKey.isEmpty) {
      throw StateError('SUPABASE_URL or SUPABASE_ANON_KEY is missing.');
    }

    await Supabase.initialize(
      url: config.url,
      anonKey: config.anonKey,
      debug: false,
    );
    _instance = SupabaseService._(Supabase.instance.client, config);
  }

  bool get isEnabled => config.enabled;

  Future<void> checkConnection() async {
    if (!config.enabled) {
      throw StateError('Supabase is disabled in assets/.env.');
    }
    if (config.url.isEmpty || config.anonKey.isEmpty) {
      throw StateError('Missing Supabase credentials.');
    }

    await client
        .from('railway_layouts')
        .select('id')
        .limit(1);
  }

  Future<String> saveLayout({
    required String name,
    required String description,
    required String xmlContent,
    required Map<String, dynamic> stats,
    String source = 'terminal_editor',
  }) async {
    final payload = {
      'name': name,
      'description': description,
      'xml_content': xmlContent,
      'stats': stats,
      'source': source,
    };

    final response = await client
        .from('railway_layouts')
        .insert(payload)
        .select('id')
        .single();

    return response['id'].toString();
  }

  Future<Map<String, dynamic>?> fetchLatestLayout({
    String source = 'terminal_editor',
  }) async {
    final response = await client
        .from('railway_layouts')
        .select('id,name,description,xml_content,created_at')
        .eq('source', source)
        .order('created_at', ascending: false)
        .limit(1);

    if (response is List && response.isNotEmpty) {
      return response.first as Map<String, dynamic>;
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchRecentLayouts({
    int limit = 5,
    String source = 'terminal_editor',
  }) async {
    final response = await client
        .from('railway_layouts')
        .select('id,name,description,created_at')
        .eq('source', source)
        .order('created_at', ascending: false)
        .limit(limit);

    if (response is List) {
      return response.cast<Map<String, dynamic>>();
    }
    return [];
  }
}
