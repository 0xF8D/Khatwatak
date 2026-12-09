-- خطوتك 6.1: نسخة احتياطية للحساب + تغيير الاسم من الأدمن يثبت
-- شغله مرة وحدة في Supabase → SQL Editor (بعد v9.sql). تشغيله مرة ثانية ما يضر.

-- ─── ١. نسخة احتياطية: ثيمك، سعراتك، مويتك، سلسلتك، هدفك ───
-- تنحفظ في السيرفر للي سجلوا دخول بأبل، وترجع لهم لو حذفوا التطبيق أو غيروا جوالهم.
alter table public.darbak_profiles add column if not exists backup jsonb;
alter table public.darbak_profiles add column if not exists backup_at timestamptz;

create or replace function public.darbak_save_backup(p_id uuid, p_secret text, p_data jsonb)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'bad_backup'; end if;
  if octet_length(p_data::text) > 400000 then raise exception 'too_big'; end if;
  update darbak_profiles set backup = p_data, backup_at = now() where id = p_id;
end $$;

create or replace function public.darbak_get_backup(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  b jsonb;
begin
  perform darbak_check(p_id, p_secret);
  select backup into b from darbak_profiles where id = p_id;
  return b;
end $$;

-- ─── ٢. تغيير الاسم من الأدمن ───
-- قبل: التطبيق يرجع يكتب اسمه القديم في أول مزامنة. الحين نسجل وقت التغيير، والتطبيق ياخذ الاسم الجديد.
alter table public.darbak_profiles add column if not exists renamed_at timestamptz;

create or replace function public.darbak_admin_rename(p_id uuid, p_secret text, p_member uuid, p_name text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_profiles
     set name = left(coalesce(nullif(btrim(p_name), ''), 'مستخدم'), 24),
         renamed_at = now()
   where id = p_member;
  update darbak_reports set resolved = true where target = p_member;
end $$;

-- اسمي في السيرفر (لو الأدمن غيره)
create or replace function public.darbak_my_name(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  p darbak_profiles;
begin
  perform darbak_check(p_id, p_secret);
  select * into p from darbak_profiles where id = p_id;
  return jsonb_build_object('name', p.name,
                            'renamedAt', coalesce(extract(epoch from p.renamed_at)::bigint, 0));
end $$;

revoke all on function public.darbak_save_backup(uuid, text, jsonb) from public;
revoke all on function public.darbak_get_backup(uuid, text) from public;
revoke all on function public.darbak_my_name(uuid, text) from public;
grant execute on function public.darbak_save_backup(uuid, text, jsonb) to anon, authenticated;
grant execute on function public.darbak_get_backup(uuid, text) to anon, authenticated;
grant execute on function public.darbak_my_name(uuid, text) to anon, authenticated;
grant execute on function public.darbak_admin_rename(uuid, text, uuid, text) to anon, authenticated;
