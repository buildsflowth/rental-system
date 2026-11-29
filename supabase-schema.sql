-- ระบบจัดการห้องพัก : โครงสร้างฐานข้อมูล Supabase
-- รันใน SQL Editor ของโปรเจกต์ Supabase ใหม่ได้ครั้งเดียวจบ (ใช้ซ้ำได้ ไม่ลบข้อมูลเดิม)
-- ทุกตารางมี owner_id และ Row Level Security: แต่ละบัญชีเห็นเฉพาะข้อมูลของตัวเอง

create table if not exists public.rooms (
  id text primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  number text, floor text, type text, price numeric, status text, note text,
  water_mode text, water_flat numeric,
  created_at timestamptz not null default now()
);

create table if not exists public.tenants (
  id text primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text, phone text, id_card text, room_id text,
  start_date date, end_date date, deposit numeric,
  address text, emergency text, status text, note text,
  created_at timestamptz not null default now()
);

create table if not exists public.bills (
  id text primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  bill_no text, month text, room_id text, room_number text, tenant_id text, tenant_name text,
  rent numeric,
  water_prev numeric, water_curr numeric, water_rate numeric, water_amt numeric,
  elec_prev numeric, elec_curr numeric, elec_rate numeric, elec_amt numeric,
  extras jsonb not null default '[]'::jsonb,
  discount numeric, total numeric, status text,
  due_date date, paid_date date, paid_method text, note text,
  water_mode text, water_flat numeric,
  bill_type text, move_in_date date, adv_months numeric, deposit numeric,
  water_photo text, elec_photo text,
  created_at timestamptz not null default now()
);

create table if not exists public.expenses (
  id text primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  date date, category text, detail text, amount numeric, room_id text, note text,
  created_at timestamptz not null default now()
);

create table if not exists public.repairs (
  id text primary key,
  owner_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  date date, room_id text, title text, detail text, status text, cost numeric, done_date date,
  created_at timestamptz not null default now()
);

create table if not exists public.settings (
  owner_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create index if not exists rooms_owner_idx    on public.rooms (owner_id);
create index if not exists tenants_owner_idx  on public.tenants (owner_id);
create index if not exists bills_owner_idx    on public.bills (owner_id);
create index if not exists bills_room_month_idx on public.bills (owner_id, room_id, month);
create index if not exists expenses_owner_idx on public.expenses (owner_id);
create index if not exists repairs_owner_idx  on public.repairs (owner_id);

-- Row Level Security
do $$
declare t text;
begin
  foreach t in array array['rooms','tenants','bills','expenses','repairs','settings'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "owner select" on public.%I', t);
    execute format('drop policy if exists "owner insert" on public.%I', t);
    execute format('drop policy if exists "owner update" on public.%I', t);
    execute format('drop policy if exists "owner delete" on public.%I', t);
    execute format('create policy "owner select" on public.%I for select to authenticated using (owner_id = (select auth.uid()))', t);
    execute format('create policy "owner insert" on public.%I for insert to authenticated with check (owner_id = (select auth.uid()))', t);
    execute format('create policy "owner update" on public.%I for update to authenticated using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()))', t);
    execute format('create policy "owner delete" on public.%I for delete to authenticated using (owner_id = (select auth.uid()))', t);
  end loop;
end $$;

-- ที่เก็บรูป (QR / ลายเซ็น / รูปมิเตอร์) แบบส่วนตัว: เก็บในโฟลเดอร์ชื่อ user id ของเจ้าของ
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('files', 'files', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "rental files select" on storage.objects;
drop policy if exists "rental files insert" on storage.objects;
drop policy if exists "rental files update" on storage.objects;
drop policy if exists "rental files delete" on storage.objects;
create policy "rental files select" on storage.objects for select to authenticated
  using (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "rental files insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "rental files update" on storage.objects for update to authenticated
  using (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "rental files delete" on storage.objects for delete to authenticated
  using (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text);
