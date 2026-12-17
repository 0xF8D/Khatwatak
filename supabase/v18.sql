-- خطوتك — © 0xF8D
-- v18: «قم امشِ» (خله يمشي) صارت للجميع داخل القروب — مو حصرية للمشتركين.
-- شغّل هذا الملف مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run) بعد v17.sql.
-- تقدر تعيد تشغيله بدون مشاكل.
--
-- الشروط الباقية: لازم تكون عضو في القروب، والهدف عضو في نفس القروب،
-- ومرة وحدة كل ٦ ساعات لنفس الشخص. شلنا بس شرط «بلس».

create or replace function public.darbak_nudge(p_id uuid, p_secret text, p_code text, p_member uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if p_member = p_id
     or not exists (select 1 from darbak_members where group_code = p_code and member_id = p_id)
     or not exists (select 1 from darbak_members where group_code = p_code and member_id = p_member) then
    raise exception 'not_found';
  end if;
  if exists (select 1 from darbak_nudges
              where from_id = p_id and to_id = p_member and created_at > now() - interval '6 hours') then
    raise exception 'nudge_wait';
  end if;
  insert into darbak_nudges (group_code, from_id, to_id) values (p_code, p_id, p_member);
  delete from darbak_nudges where created_at < now() - interval '7 days';
end $$;
