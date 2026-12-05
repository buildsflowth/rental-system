-- ระบบบัญชีลูกค้า: โปรไฟล์ วันหมดอายุ สิทธิ์แอดมิน (รันหลัง supabase-schema.sql)
-- บัญชีแรกที่ถูกสร้างจะเป็นแอดมินโดยอัตโนมัติ

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  display_name text not null default '',
  phone text not null default '',
  note text not null default '',
  is_admin boolean not null default false,
  active boolean not null default true,
  expires_at date,                       -- null = ไม่มีวันหมดอายุ
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
drop policy if exists "own profile read" on public.profiles;
create policy "own profile read" on public.profiles for select to authenticated using (user_id = (select auth.uid()));

create table if not exists public.app_config (
  key text primary key,
  value text not null default ''
);
alter table public.app_config enable row level security;
drop policy if exists "config read" on public.app_config;
create policy "config read" on public.app_config for select to anon, authenticated using (true);
insert into public.app_config (key, value) values ('contact', '') on conflict (key) do nothing;

-- สถานะบัญชีของผู้ใช้ที่ล็อกอินอยู่ (อยู่ใน schema private จึงไม่ถูกเปิดเป็น API)
create schema if not exists private;
grant usage on schema private to authenticated;
create or replace function private.account_ok() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.profiles p
    where p.user_id = (select auth.uid())
      and p.active
      and (p.is_admin or p.expires_at is null or p.expires_at >= (now() at time zone 'Asia/Bangkok')::date)
  );
$$;
revoke all on function private.account_ok() from public, anon;
grant execute on function private.account_ok() to authenticated;

-- สร้างโปรไฟล์อัตโนมัติเมื่อมีผู้ใช้ใหม่: คนแรก = แอดมิน, คนต่อไปเริ่มต้นเป็น "หมดอายุ" จนกว่าแอดมินจะกำหนดวัน
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare first_user boolean;
begin
  select not exists (select 1 from public.profiles where is_admin) into first_user;
  insert into public.profiles (user_id, email, is_admin, expires_at)
  values (new.id, new.email, first_user,
          case when first_user then null else ((now() at time zone 'Asia/Bangkok')::date - 1) end)
  on conflict (user_id) do nothing;
  return new;
end;
$$;
revoke all on function public.handle_new_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ข้อมูลทุกตาราง: ต้องเป็นเจ้าของ และบัญชียังใช้งานได้
do $$
declare t text;
begin
  foreach t in array array['rooms','tenants','bills','expenses','repairs','settings'] loop
    execute format('drop policy if exists "owner select" on public.%I', t);
    execute format('drop policy if exists "owner insert" on public.%I', t);
    execute format('drop policy if exists "owner update" on public.%I', t);
    execute format('drop policy if exists "owner delete" on public.%I', t);
    execute format('create policy "owner select" on public.%I for select to authenticated using (owner_id = (select auth.uid()) and (select private.account_ok()))', t);
    execute format('create policy "owner insert" on public.%I for insert to authenticated with check (owner_id = (select auth.uid()) and (select private.account_ok()))', t);
    execute format('create policy "owner update" on public.%I for update to authenticated using (owner_id = (select auth.uid()) and (select private.account_ok())) with check (owner_id = (select auth.uid()))', t);
    execute format('create policy "owner delete" on public.%I for delete to authenticated using (owner_id = (select auth.uid()) and (select private.account_ok()))', t);
  end loop;
end $$;

drop policy if exists "rental files select" on storage.objects;
drop policy if exists "rental files insert" on storage.objects;
drop policy if exists "rental files update" on storage.objects;
drop policy if exists "rental files delete" on storage.objects;
create policy "rental files select" on storage.objects for select to authenticated
  using (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text and (select private.account_ok()));
create policy "rental files insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text and (select private.account_ok()));
create policy "rental files update" on storage.objects for update to authenticated
  using (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text and (select private.account_ok()));
create policy "rental files delete" on storage.objects for delete to authenticated
  using (bucket_id = 'files' and (storage.foldername(name))[1] = (select auth.uid())::text and (select private.account_ok()));

-- สิทธิ์ใช้ตารางผ่าน API (โปรเจกต์ Supabase ใหม่ไม่ได้ให้สิทธิ์อัตโนมัติแล้ว) ข้อมูลยังถูกกันด้วย RLS ด้านบน
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.rooms, public.tenants, public.bills, public.expenses, public.repairs, public.settings to authenticated;
grant select on public.profiles to authenticated;
grant select on public.app_config to anon, authenticated;

-- แพ็กเกจ A: จำกัดไม่เกิน 30 ห้องต่อบัญชีลูกค้า (แอดมินไม่จำกัด) · แก้ไขห้องเดิมได้ตามปกติ
create or replace function private.enforce_room_limit() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare lim constant int := 30; cnt int;
begin
  if exists (select 1 from public.rooms r where r.id = new.id) then return new; end if;
  if exists (select 1 from public.profiles p where p.user_id = new.owner_id and p.is_admin) then return new; end if;
  perform pg_advisory_xact_lock(hashtext('rooms:' || new.owner_id::text));
  select count(*) into cnt from public.rooms where owner_id = new.owner_id;
  if cnt >= lim then
    raise exception 'แพ็กเกจนี้ใช้ได้สูงสุด % ห้อง', lim using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke all on function private.enforce_room_limit() from public, anon, authenticated;
drop trigger if exists rooms_limit on public.rooms;
create trigger rooms_limit before insert on public.rooms
  for each row execute function private.enforce_room_limit();

-- แพ็กเกจ A: ลบรูปมิเตอร์ที่เก่ากว่า 12 เดือนทุกวัน 03:30 น. (เวลาไทย = 20:30 UTC)
-- ต้อง deploy Edge Function "cleanup-meter-photos" (โฟลเดอร์ supabase/functions) แบบปิด Verify JWT ก่อน
-- แล้วเปลี่ยน <PROJECT-REF> เป็นรหัสโปรเจกต์ของคุณ
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule(jobid) from cron.job where jobname = 'cleanup-meter-photos';
select cron.schedule('cleanup-meter-photos', '30 20 * * *', $$
  select net.http_post(
    url := 'https://<PROJECT-REF>.supabase.co/functions/v1/cleanup-meter-photos',
    headers := '{"Content-Type":"application/json"}'::jsonb,
    body := '{}'::jsonb,
    timeout_milliseconds := 60000
  );
$$);
