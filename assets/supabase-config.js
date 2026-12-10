// Konfigurasi Koneksi Supabase DEMA UNS 2026
// Isi SUPABASE_URL dan SUPABASE_ANON_KEY dari Project Settings -> API di dashboard Supabase Anda.
// Catatan: Anon Key aman digunakan di frontend selama Row Level Security (RLS) diaktifkan.

window.DEMA_SUPABASE_CONFIG = {
    url: 'https://llxjnwhjfarsozhephyz.supabase.co',
    anonKey: 'sb_publishable_HHn6pefkCozlDlCKCGKkSw_nXhHUTnj'
};

window.isSupabaseConfigured = function () {
    const cfg = window.DEMA_SUPABASE_CONFIG || {};
    return Boolean(
        cfg.url &&
        cfg.anonKey &&
        !cfg.url.includes('YOUR_PROJECT_ID') &&
        !cfg.anonKey.includes('YOUR_SUPABASE_ANON_KEY')
    );
};

window.getSupabaseClient = function () {
    if (!window.supabase || typeof window.supabase.createClient !== 'function') {
        throw new Error('Supabase SDK belum dimuat.');
    }
    if (!window.isSupabaseConfigured()) {
        return null;
    }
    if (!window.__demaSupabaseClient) {
        const cfg = window.DEMA_SUPABASE_CONFIG;
        window.__demaSupabaseClient = window.supabase.createClient(cfg.url, cfg.anonKey);
    }
    return window.__demaSupabaseClient;
};
