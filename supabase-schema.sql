-- ============================================================================
-- Skema Database & Row Level Security (RLS) Supabase untuk Web DEMA UNS 2026
-- Aman dijalankan ulang (idempotent) di SQL Editor Supabase.
-- ============================================================================

-- 1. Tabel Daftar Admin Resmi (mengacu pada auth.users)
create table if not exists public.admin_users (
    user_id uuid primary key references auth.users(id) on delete cascade,
    email text not null unique,
    nama text not null,
    jabatan text default 'Admin DEMA UNS',
    role text not null default 'komisi_2',
    created_at timestamptz not null default now()
);

alter table public.admin_users
    add column if not exists role text not null default 'komisi_2';

-- Migrasi nilai role lama jika ada
update public.admin_users set role = 'komisi_2' where role in ('admin', 'admin_sakti');
update public.admin_users set role = 'biro_adkes' where role = 'admin_konten';

alter table public.admin_users
    drop constraint if exists admin_users_role_check;
alter table public.admin_users
    add constraint admin_users_role_check
    check (role in ('super_admin', 'komisi_1', 'komisi_2', 'komisi_3', 'biro_adkes', 'biro_po'));

alter table public.admin_users enable row level security;

-- Helper functions pengecekan role di level database (RLS)
create or replace function public.is_admin()
returns boolean
language sql
security definer
stable
as $$
    select exists (
        select 1 from public.admin_users where user_id = auth.uid()
    );
$$;

create or replace function public.has_any_role(allowed_roles text[])
returns boolean
language sql
security definer
stable
as $$
    select exists (
        select 1 from public.admin_users
        where user_id = auth.uid()
          and role = any(allowed_roles)
    );
$$;

create or replace function public.is_super_admin()
returns boolean
language sql
security definer
stable
as $$
    select public.has_any_role(array['super_admin']);
$$;

drop policy if exists "Admin dapat membaca data admin" on public.admin_users;
create policy "Admin dapat membaca data admin"
    on public.admin_users for select
    to authenticated
    using (auth.uid() = user_id or public.is_super_admin());

drop policy if exists "Super admin dapat mengubah role admin" on public.admin_users;
create policy "Super admin dapat mengubah role admin"
    on public.admin_users for update
    to authenticated
    using (public.is_super_admin())
    with check (public.is_super_admin());

drop policy if exists "Super admin dapat menghapus admin" on public.admin_users;
create policy "Super admin dapat menghapus admin"
    on public.admin_users for delete
    to authenticated
    using (public.is_super_admin() and user_id <> auth.uid());

-- 2. Tabel Undangan / Whitelist Admin Baru (dikelola Super Admin)
create table if not exists public.admin_invites (
    email text primary key,
    nama text not null,
    jabatan text not null default 'Pengurus DEMA UNS',
    role text not null default 'komisi_2',
    invited_by uuid references auth.users(id) on delete set null,
    created_at timestamptz not null default now()
);

update public.admin_invites set role = 'komisi_2' where role in ('admin', 'admin_sakti');
update public.admin_invites set role = 'biro_adkes' where role = 'admin_konten';

alter table public.admin_invites
    drop constraint if exists admin_invites_role_check;
alter table public.admin_invites
    add constraint admin_invites_role_check
    check (role in ('super_admin', 'komisi_1', 'komisi_2', 'komisi_3', 'biro_adkes', 'biro_po'));

alter table public.admin_invites enable row level security;

drop policy if exists "Super admin dapat mengelola undangan admin" on public.admin_invites;
create policy "Super admin dapat mengelola undangan admin"
    on public.admin_invites for all
    to authenticated
    using (public.is_super_admin())
    with check (public.is_super_admin());

create or replace function public.check_email_invited(check_email text)
returns boolean
language sql
security definer
stable
as $$
    select exists (
        select 1 from public.admin_invites
        where lower(email) = lower(trim(check_email))
    );
$$;

grant execute on function public.check_email_invited(text) to anon, authenticated;

create or replace function public.handle_invited_admin_signup()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    inv record;
begin
    select * into inv
    from public.admin_invites
    where lower(email) = lower(new.email)
    limit 1;

    if found then
        insert into public.admin_users (user_id, email, nama, jabatan, role)
        values (new.id, lower(new.email), inv.nama, inv.jabatan, inv.role)
        on conflict (user_id) do update
            set role = excluded.role,
                nama = excluded.nama,
                jabatan = excluded.jabatan;

        delete from public.admin_invites where lower(email) = lower(new.email);
    end if;

    return new;
end;
$$;

drop trigger if exists on_auth_user_created_admin on auth.users;
create trigger on_auth_user_created_admin
    after insert on auth.users
    for each row execute function public.handle_invited_admin_signup();

-- 3. Tabel Laporan SAKTi (Komisi 2 & Super Admin)
create table if not exists public.sakti_reports (
    id bigint generated by default as identity primary key,
    token text not null unique,
    tanggal timestamptz not null default now(),
    nama text,
    nim text,
    fakultas text,
    kontak text,
    jenis text not null check (jenis in ('Akademik', 'Fasilitas', 'Laporan Umum')),
    judul text not null,
    detail text not null,
    link_bukti text,
    ktm_data text,
    status text not null default 'Verifikasi Admin' check (status in ('Verifikasi Admin', 'Proses', 'Selesai')),
    penjelasan text default '',
    penjelasan_foto text,
    is_deleted boolean not null default false,
    deleted_at timestamptz,
    deleted_by_id uuid references auth.users(id) on delete set null,
    deleted_by_name text,
    deleted_by_email text,
    deleted_reason text,
    updated_at timestamptz not null default now()
);

alter table public.sakti_reports
    add column if not exists ktm_data text,
    add column if not exists penjelasan_foto text,
    add column if not exists is_deleted boolean not null default false,
    add column if not exists deleted_at timestamptz,
    add column if not exists deleted_by_id uuid references auth.users(id) on delete set null,
    add column if not exists deleted_by_name text,
    add column if not exists deleted_by_email text,
    add column if not exists deleted_reason text;

alter table public.sakti_reports enable row level security;

create or replace view public.sakti_public_reports as
select id, token, tanggal, jenis, judul, detail, status, penjelasan, penjelasan_foto
from public.sakti_reports
where coalesce(is_deleted, false) = false
order by tanggal desc;

grant select on public.sakti_public_reports to anon, authenticated;

create or replace view public.sakti_deleted_tokens as
select token from public.sakti_reports where coalesce(is_deleted, false) = true;

grant select on public.sakti_deleted_tokens to anon, authenticated;

-- Tabel Riwayat / Audit Log SAKTi (mencatat siapa yang menghapus / memulihkan laporan)
create table if not exists public.sakti_audit_logs (
    id bigint generated by default as identity primary key,
    action text not null check (action in ('DELETE', 'RESTORE')),
    report_id bigint references public.sakti_reports(id) on delete set null,
    report_token text not null,
    report_title text not null,
    actor_id uuid references auth.users(id) on delete set null,
    actor_name text not null,
    actor_email text not null,
    actor_role text not null,
    reason text default '',
    created_at timestamptz not null default now()
);

alter table public.sakti_audit_logs enable row level security;

drop policy if exists "Admin SAKTi dapat membaca log history" on public.sakti_audit_logs;
create policy "Admin SAKTi dapat membaca log history"
    on public.sakti_audit_logs for select
    to authenticated
    using (public.has_any_role(array['super_admin', 'komisi_2']));

drop policy if exists "Admin SAKTi dapat mencatat log history" on public.sakti_audit_logs;
create policy "Admin SAKTi dapat mencatat log history"
    on public.sakti_audit_logs for insert
    to authenticated
    with check (
        public.has_any_role(array['super_admin', 'komisi_2'])
        and actor_id = auth.uid()
    );

-- Hapus permanen laporan SAKTi yang sudah berada di History lebih dari 2 hari (48 jam)
create or replace function public.purge_expired_sakti_reports()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    deleted_count integer := 0;
begin
    if not public.has_any_role(array['super_admin', 'komisi_2']) then
        return 0;
    end if;

    delete from public.sakti_reports
    where coalesce(is_deleted, false) = true
      and deleted_at is not null
      and deleted_at < now() - interval '2 days';

    get diagnostics deleted_count = row_count;
    return deleted_count;
end;
$$;

grant execute on function public.purge_expired_sakti_reports() to authenticated;

drop policy if exists "Publik dapat mengirim laporan SAKTi" on public.sakti_reports;
create policy "Publik dapat mengirim laporan SAKTi"
    on public.sakti_reports for insert
    to anon, authenticated
    with check (
        status = 'Verifikasi Admin'
        and coalesce(penjelasan, '') = ''
        and penjelasan_foto is null
        and coalesce(is_deleted, false) = false
        and deleted_at is null
        and deleted_by_id is null
        and deleted_by_name is null
        and deleted_by_email is null
        and deleted_reason is null
        and char_length(trim(judul)) >= 5
        and char_length(trim(detail)) >= 15
        and token ~ '^SKT-[0-9]{8}-[0-9]{6}$'
        and (link_bukti is null or link_bukti ~* '^https://')
    );

-- Anti-spam & batas ukuran KTM di level database (server-side)
create or replace function public.guard_sakti_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    -- Pastikan panjang maksimal teks & KTM aman di server
    if new.ktm_data is not null and length(new.ktm_data) > 3200000 then
        raise exception 'Ukuran berkas KTM melebihi batas server.';
    end if;

    -- Rate limit per NIM (3 menit) untuk pengiriman publik
    if new.nim is not null and trim(new.nim) <> '' then
        if exists (
            select 1 from public.sakti_reports
            where lower(trim(nim)) = lower(trim(new.nim))
              and tanggal > now() - interval '3 minutes'
        ) then
            raise exception 'Mohon tunggu 3 menit sebelum mengirim laporan baru dengan NIM yang sama.';
        end if;
    end if;

    return new;
end;
$$;

drop trigger if exists trg_guard_sakti_insert on public.sakti_reports;
create trigger trg_guard_sakti_insert
    before insert on public.sakti_reports
    for each row execute function public.guard_sakti_insert();

drop policy if exists "Admin dapat membaca semua laporan SAKTi" on public.sakti_reports;
create policy "Admin dapat membaca semua laporan SAKTi"
    on public.sakti_reports for select
    to authenticated
    using (public.has_any_role(array['super_admin', 'komisi_2']));

drop policy if exists "Admin dapat memperbarui laporan SAKTi" on public.sakti_reports;
create policy "Admin dapat memperbarui laporan SAKTi"
    on public.sakti_reports for update
    to authenticated
    using (public.has_any_role(array['super_admin', 'komisi_2']))
    with check (public.has_any_role(array['super_admin', 'komisi_2']));

drop policy if exists "Admin dapat menghapus laporan SAKTi" on public.sakti_reports;
create policy "Admin dapat menghapus laporan SAKTi"
    on public.sakti_reports for delete
    to authenticated
    using (public.has_any_role(array['super_admin', 'komisi_2']));

-- 4. Tabel Produk Hukum / JDIH (Komisi 1 & Super Admin)
create table if not exists public.legal_products (
    id bigint generated by default as identity primary key,
    cat text not null check (cat in ('adart', 'uu', 'perma')),
    cat_label text not null,
    title text not null,
    subtitle text not null,
    description text not null,
    tanggal_card text not null,
    jenis text not null,
    tanggal text not null,
    ttd text not null,
    cabut text not null default '-',
    status text not null default 'Berlaku' check (status in ('Berlaku', 'Dicabut')),
    file_url text not null,
    keywords text not null default '',
    created_at timestamptz not null default now()
);

alter table public.legal_products enable row level security;

drop policy if exists "Publik dapat melihat produk hukum" on public.legal_products;
create policy "Publik dapat melihat produk hukum"
    on public.legal_products for select
    to anon, authenticated
    using (true);

drop policy if exists "Komisi 1 dan Super Admin dapat mengelola produk hukum" on public.legal_products;
create policy "Komisi 1 dan Super Admin dapat mengelola produk hukum"
    on public.legal_products for all
    to authenticated
    using (public.has_any_role(array['super_admin', 'komisi_1']))
    with check (public.has_any_role(array['super_admin', 'komisi_1']));

-- 5. Tabel Dokumentasi Aktivitas (Biro Adkes, Biro PO, & Super Admin)
create table if not exists public.activities (
    id bigint generated by default as identity primary key,
    category text not null check (category in ('legislasi', 'aspirasi', 'pengawasan', 'po', 'umum')),
    badge_label text not null,
    date_label text not null,
    title text not null,
    summary text not null,
    image_url text not null,
    instagram_url text not null,
    created_at timestamptz not null default now()
);

alter table public.activities enable row level security;

drop policy if exists "Publik dapat melihat aktivitas" on public.activities;
create policy "Publik dapat melihat aktivitas"
    on public.activities for select
    to anon, authenticated
    using (true);

drop policy if exists "Admin dapat mengelola aktivitas" on public.activities;
create policy "Admin dapat mengelola aktivitas"
    on public.activities for all
    to authenticated
    using (public.has_any_role(array['super_admin', 'biro_adkes', 'biro_po']))
    with check (public.has_any_role(array['super_admin', 'biro_adkes', 'biro_po']));

-- 6. Tabel Agenda Kalender Kegiatan (Biro PO, Biro Adkes, Komisi 3, & Super Admin)
create table if not exists public.agendas (
    id bigint generated by default as identity primary key,
    event_date date not null,
    time_label text not null,
    location text not null default '',
    title text not null,
    description text not null default '',
    created_at timestamptz not null default now()
);

alter table public.agendas enable row level security;

drop policy if exists "Publik dapat melihat agenda" on public.agendas;
create policy "Publik dapat melihat agenda"
    on public.agendas for select
    to anon, authenticated
    using (true);

drop policy if exists "Admin dapat mengelola agenda" on public.agendas;
create policy "Admin dapat mengelola agenda"
    on public.agendas for all
    to authenticated
    using (public.has_any_role(array['super_admin', 'biro_po', 'biro_adkes', 'komisi_3']))
    with check (public.has_any_role(array['super_admin', 'biro_po', 'biro_adkes', 'komisi_3']));

-- 7. Seed Data Awal (hanya diisi jika tabel masih kosong)
insert into public.legal_products (cat, cat_label, title, subtitle, description, tanggal_card, jenis, tanggal, ttd, cabut, status, file_url, keywords)
select * from (values
    ('adart', 'AD/ART KBM UNS', 'AD/ART KBM UNS', 'Anggaran Dasar & Anggaran Rumah Tangga Keluarga Besar Mahasiswa UNS', 'Peraturan dasar tertulis yang mengatur asas, landasan Tri Dharma, kedaulatan, struktur keorganisasian tingkat universitas hingga program studi, hak dan kewajiban mahasiswa, serta tata kelola KBM UNS.', 'Ditetapkan 3 Februari 2000', 'AD/ART KBM UNS', 'Surakarta, 3 Februari 2000', 'Kongres Mahasiswa / Musyawarah KBM UNS', '-', 'Berlaku', 'assets/AD-ART_KBM_UNS.pdf', 'ad art anggaran dasar rumah tangga kbm uns 2000'),
    ('uu', 'Undang-Undang (UU)', 'UU KBM UNS Nomor 02 Tahun 2025', 'Tentang Pemilihan Umum Mahasiswa', 'Mengatur penyelenggaraan Pemilihan Umum Mahasiswa (Pemilu UNS) secara daring untuk memilih Anggota Legislatif DEMA UNS serta Presiden dan Wakil Presiden BEM UNS, pembentukan KPU UNS, Tim ITPD, Panwaslu, Tim Yudisial, hingga penyelesaian sengketa Pemilu.', 'Disahkan 18 September 2025', 'Undang-Undang (UU)', '18 September 2025 (21:56 WIB)', 'Bagus Tri Oxtavianto Wibowo (Ketua Umum DEMA UNS 2025)', 'Undang-Undang KBM UNS Nomor 1 Tahun 2020 tentang Pemilihan Umum Mahasiswa UNS', 'Berlaku', 'assets/UU_KBM_UNS_NO_2_TAHUN_2025.pdf', 'uu nomor 02 2 tahun 2025 pemilihan umum mahasiswa pemilu pemira kpu panwaslu itpd yudisial'),
    ('uu', 'Undang-Undang (UU)', 'UU KBM UNS Nomor 01 Tahun 2025', 'Tentang Pengawasan Badan Eksekutif Mahasiswa UNS', 'Mengatur mekanisme pengawasan kinerja BEM UNS oleh DEMA UNS, perizinan aksi/penyikapan publik, alur pengesahan program kerja, pelaksanaan Progress Report, serta penjatuhan sanksi eksekutif.', 'Disahkan 21 Juni 2025', 'Undang-Undang (UU)', '21 Juni 2025 (12:25 WIB)', 'Bagus Tri Oxtavianto Wibowo (Ketua Umum DEMA UNS 2025)', 'Ketetapan / Peraturan Pengawasan BEM UNS Terdahulu', 'Berlaku', 'assets/UU_KBM_UNS_NO_1_TAHUN_2025.pdf', 'uu nomor 01 1 tahun 2025 pengawasan bem uns eksekutif progress report'),
    ('perma', 'Peraturan DEMA', 'Peraturan DEMA UNS Nomor 01 Tahun 2025', 'Tentang Tata Tertib Dewan Mahasiswa UNS', 'Mengatur susunan kelengkapan dewan, fungsi legislasi, aspirasi, pengawasan, anggaran, tata cara persidangan dan rapat, hak interpelasi, angket, serta pengawasan internal DEMA UNS.', 'Disahkan 21 Juni 2025', 'Peraturan DEMA', '21 Juni 2025 (13:58 WIB)', 'Bagus Tri Oxtavianto Wibowo (Ketua Umum DEMA UNS 2025)', 'Peraturan Tata Tertib DEMA UNS Periode Sebelumnya', 'Berlaku', 'assets/PERATURAN_DEMA_NO_1_TAHUN_2025.pdf', 'peraturan dema nomor 01 1 tahun 2025 tata tertib persidangan rapat'),
    ('uu', 'Undang-Undang (UU)', 'UU KBM UNS Nomor 02 Tahun 2018', 'Tentang Pembentukan Peraturan Perundang-undangan KBM UNS', 'Landasan yuridis tata cara pembentukan hukum di KBM UNS, meliputi hierarki perundang-undangan, Proleg KBM UNS, teknik penyusunan naskah hukum, serta tahapan pengesahan dan pengundangan.', 'Disahkan 16 September 2018', 'Undang-Undang (UU)', '16 September 2018', 'Muhammad Gilar Hellas Duta (Ketua DEMA UNS 2018)', 'Peraturan Perundang-undangan KBM UNS Terdahulu', 'Berlaku', 'assets/UU_KBM_UNS_NO_2_TAHUN_2018.pdf', 'uu nomor 02 2 tahun 2018 pembentukan peraturan perundang-undangan kbm uns proleg'),
    ('uu', 'Undang-Undang (UU)', 'UU KBM UNS Nomor 04 Tahun 2018', 'Tentang Partai Politik Mahasiswa', 'Mengatur syarat pembentukan, verifikasi legalitas, pendanaan, hak dan kewajiban, penyelesaian sengketa internal partai, serta pengawasan partai politik peserta Pemilu Mahasiswa UNS.', 'Disahkan Tahun 2018', 'Undang-Undang (UU)', 'Tahun 2018', 'Ketua DEMA UNS 2018', 'Undang-Undang Nomor 02 Tahun 2013 tentang Partai Politik Mahasiswa UNS', 'Berlaku', 'assets/UU_KBM_UNS_NO_4_TAHUN_2018.pdf', 'uu nomor 04 4 tahun 2018 partai politik mahasiswa parpol pemilu kbm uns')
) as v(cat, cat_label, title, subtitle, description, tanggal_card, jenis, tanggal, ttd, cabut, status, file_url, keywords)
where not exists (select 1 from public.legal_products);

insert into public.agendas (event_date, time_label, location, title, description)
select * from (values
    (date '2026-05-23', '09.00 WIB', 'Gedung Graha Ormawa', 'Sidang Paripurna I DEMA UNS', 'Pembahasan dan penetapan agenda strategis awal periode kepengurusan 2026.'),
    (date '2026-06-03', '10.00 WIB', 'Jakarta / Kampus UNTAR', 'Studi Banding DEMA UNS x DPM UNTAR', 'Pertukaran wawasan kelegislatifan dan manajemen kelembagaan parlemen mahasiswa.'),
    (date '2026-06-12', '13.00 WIB', 'Gedung E FKIP UNS', 'Sambang Fakultas: DEMA FKIP UNS', 'Koordinasi kelembagaan dan penjaringan aspirasi bersama DEMA FKIP UNS.'),
    (date '2026-09-08', '15.30 WIB', 'RK 2 Lt. 1 FK UNS', 'Serap Aspirasi Fakultas Kedokteran', 'Forum diskusi dan penjaringan aspirasi mahasiswa bersama DEMA FK UNS.'),
    (date '2026-09-12', '08.30 WIB', 'Ruang Sidang DEMA UNS', 'Pleno Tengah Periode', 'Evaluasi capaian program kerja paruh periode kepengurusan DEMA UNS 2026.'),
    (date '2026-09-18', '19.00 WIB', 'Kampus UNS Kentingan', 'Sarasehan DEMA UNS x BEM UNS', 'Silaturahmi dan penyelarasan sinergi kelembagaan eksekutif-legislatif.'),
    (date '2026-09-26', '09.00 WIB', 'Ruang Sidang Utama', 'Sidang Paripurna II DEMA UNS', 'Sidang penetapan ketetapan dan evaluasi agenda strategis DEMA UNS.')
) as v(event_date, time_label, location, title, description)
where not exists (select 1 from public.agendas);

insert into public.activities (category, badge_label, date_label, title, summary, image_url, instagram_url)
select * from (values
    ('umum', 'Agenda Umum', '12 September 2026', 'Pleno Tengah DEMA UNS 2026', 'Pelaksanaan Pleno Tengah Dewan Mahasiswa Universitas Sebelas Maret sebagai forum evaluasi capaian dan pembahasan perkembangan pelaksanaan program kerja selama paruh periode kepengurusan.', 'assets/pleno-tengah.webp', 'https://www.instagram.com/p/DdiziItmKV2/'),
    ('aspirasi', 'Komisi 2 Aspirasi', '8 September 2026', 'Serap Aspirasi Fakultas Kedokteran UNS', 'Penyelenggaraan agenda Serap Aspirasi bertempat di RK 2 Lantai 1 Fakultas Kedokteran UNS, berkolaborasi dan berkoordinasi langsung bersama DEMA FK UNS.', 'assets/serap-aspirasi-fk.webp', 'https://www.instagram.com/p/DdE6MZHk-wx/'),
    ('pengawasan', 'Komisi 3 Pengawasan', '18 September 2026', 'Sarasehan DEMA UNS × BEM UNS 2026', 'Ruang dialog dan silaturahmi kelembagaan antara DEMA UNS dan BEM UNS untuk mempererat sinergi dalam menjalankan fungsi pengawasan serta kemitraan kritis.', 'assets/sarasehan.webp', 'https://www.instagram.com/p/Dab7kFeGH04/'),
    ('aspirasi', 'Komisi 2 Aspirasi', '12 Juni 2026', 'Sambang Fakultas: DEMA UNS × DEMA FKIP UNS', 'Kegiatan Sambang Fakultas di Gedung E FKIP UNS Lantai 2, Ruang IE01 sebagai wadah koordinasi dan penguatan representasi mahasiswa tingkat universitas dan fakultas.', 'assets/sambangfkip.webp', 'https://www.instagram.com/p/DahQ8-vmOCR/'),
    ('po', 'Biro PO', '3 Juni 2026', 'Studi Banding DEMA UNS × DPM UNTAR', 'Kunjungan dan pertukaran wawasan kelembagaan antara Dewan Mahasiswa Universitas Sebelas Maret dan Dewan Perwakilan Mahasiswa Universitas Tarumanagara.', 'assets/untar.webp', 'https://www.instagram.com/p/DZjl1lGmPjF/'),
    ('legislasi', 'Komisi 1 Legislasi', '23 Mei 2026', 'Sidang Paripurna I DEMA UNS 2026', 'Forum resmi awal periode DEMA UNS 2026 untuk membahas, menetapkan, serta mengevaluasi agenda strategis demi tata kelola kelembagaan yang transparan dan aspiratif.', 'assets/paripurna1.webp', 'https://www.instagram.com/p/DZIKLTIGIBH/')
) as v(category, badge_label, date_label, title, summary, image_url, instagram_url)
where not exists (select 1 from public.activities);

-- 8. Storage Bucket untuk Upload File PDF Produk Hukum (Komisi 1 & Super Admin)
insert into storage.buckets (id, name, public)
values ('legal-pdfs', 'legal-pdfs', true)
on conflict (id) do update set public = true;

drop policy if exists "Publik dapat mengunduh PDF produk hukum" on storage.objects;
create policy "Publik dapat mengunduh PDF produk hukum"
    on storage.objects for select
    to anon, authenticated
    using (bucket_id = 'legal-pdfs');

drop policy if exists "Komisi 1 dan Super Admin dapat upload PDF produk hukum" on storage.objects;
create policy "Komisi 1 dan Super Admin dapat upload PDF produk hukum"
    on storage.objects for insert
    to authenticated
    with check (bucket_id = 'legal-pdfs' and public.has_any_role(array['super_admin', 'komisi_1']));

drop policy if exists "Komisi 1 dan Super Admin dapat hapus PDF produk hukum" on storage.objects;
create policy "Komisi 1 dan Super Admin dapat hapus PDF produk hukum"
    on storage.objects for delete
    to authenticated
    using (bucket_id = 'legal-pdfs' and public.has_any_role(array['super_admin', 'komisi_1']));
