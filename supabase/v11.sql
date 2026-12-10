-- خطوتك 6.3: مسح سجل اللوحة (لصاحب التطبيق بس) + مسح تلقائي بعد ٩٠ يوم
-- شغله مرة وحدة في Supabase → SQL Editor (بعد v10.sql). تشغيله مرة ثانية ما يضر.
--
-- بعدها حط رقمك (من الإعدادات في التطبيق) في السطر الأخير وشغله:
--   insert into public.darbak_owner (id, member_id) values (1, 'رقمك-هنا')
--     on conflict (id) do update set member_id = excluded.member_id;

-- ─── صاحب التطبيق (واحد بس) ───
create table if not exists public.darbak_owner (
  id        int primary key default 1 check (id = 1),
  member_id uuid not null
);
alter table public.darbak_owner enable row level security;
revoke all on public.darbak_owner from anon, authenticated;

-- هل أنا صاحب التطبيق؟ (يرجع false لأي أحد ثاني، بدون أخطاء)
create or replace function public.darbak_admin_is_owner(p_id uuid, p_secret text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  return exists (select 1 from darbak_owner where member_id = p_id);
exception when others then
  return false;
end $$;

-- مسح السجل كامل: لصاحب التطبيق بس، وما يترك أي أثر
create or replace function public.darbak_admin_clear_log(p_id uuid, p_secret text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if not exists (select 1 from darbak_owner where member_id = p_id) then
    raise exception 'forbidden';
  end if;
  delete from darbak_admin_log where true;
end $$;

-- إضافة للسجل + مسح أي شي أقدم من ٩٠ يوم
create or replace function public.darbak_admin_add_log(p_id uuid, p_secret text, p_action text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  delete from darbak_admin_log where at < now() - interval '90 days';
  insert into darbak_admin_log (admin_id, action) values (p_id, left(coalesce(p_action, ''), 200));
end $$;

-- مسح القديم الحين (أول مرة)
delete from public.darbak_admin_log where at < now() - interval '90 days';

grant execute on function public.darbak_admin_is_owner(uuid, text) to anon, authenticated;
grant execute on function public.darbak_admin_clear_log(uuid, text) to anon, authenticated;
