class AppConfig {
  /// 운영자 Supabase 읽기 전용(RLS SELECT Only) 연결 설정
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://ihgthmgbiwrcxzzubsau.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImloZ3RobWdiaXdyY3h6enVic2F1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTg1MjM0NTYsImV4cCI6MjExNDA5OTQ1Nn0.OSaDB7NkFJCyf2QpFbuvbgLlRalAksYpltaahSJgwCI',
  );

  static bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  /// 유심사(USIMSA) eSIM / 유심 공식 제휴 링크
  static const String usimsaAffiliateUrl =
      'https://usimsa.com/affiliate/5268';
}
