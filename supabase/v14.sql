-- خطوتك — تجربة «بلس» المجانية ٣ أيام
-- شغّله في Supabase بعد باقي الملفات. تقدر تعيد تشغيله بدون مشاكل.
--
-- الفكرة: المستخدم يضغط «جرّب ٣ أيام» مرة وحدة بس. السيرفر يسجّل وقت البداية
-- (trial_at) ويظل المستخدم «بلس» لين تخلص ٣ أيام. ما نلمس عمود plus (عشان
-- ما يختلط مع المشتركين الحقيقيين في لوحة الأدمن ولا يطلع نجمة ذهبية للباقين)،
-- بدال كذا نفتح له إنشاء القروبات عن طريق شرط إضافي في darbak_create_group.

alter table public.darbak_profiles add column if not exists trial_at timestamptz;

-- دالة مساعدة: التجربة شغّالة؟
create or replace function public.darbak_trial_active(p darbak_profiles)
returns boolean language sql immutable as $$
  select p.trial_at is not null and p.trial_at > now() - interval '3 days';
$$;

-- يبدأ التجربة مرة وحدة بس. يرجّع وقت البداية (epoch) أو 0 لو خلصت/ما يستاهل
create or replace function public.darbak_start_trial(p_id uuid, p_secret text)
returns bigint language plpgsql security definer set search_path = public, extensions as $$
declare
  me darbak_profiles;
begin
  perform darbak_check(p_id, p_secret);
  select * into me from darbak_profiles where id = p_id;
  -- اللي عنده بلس أصلاً أو جرّب من قبل: ما يبدأ من جديد
  if me.trial_at is not null then
    return extract(epoch from me.trial_at)::bigint;
  end if;
  update darbak_profiles set trial_at = now() where id = p_id and trial_at is null;
  return extract(epoch from now())::bigint;
end $$;

grant execute on function public.darbak_start_trial(uuid, text) to anon, authenticated;

-- إنشاء القروب: يسمح للمشترك (plus) أو صاحب التجربة الشغّالة
drop function if exists public.darbak_create_group(uuid, text, text);
drop function if exists public.darbak_create_group(uuid, text, text, boolean);

create or replace function public.darbak_create_group(p_id uuid, p_secret text, p_name text, p_private boolean default false)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  c text;
  b bytea;
  i int;
  me darbak_profiles;
begin
  perform darbak_check(p_id, p_secret);
  select * into me from darbak_profiles where id = p_id;
  if not (coalesce(me.plus, false) or darbak_trial_active(me)) then
    raise exception 'plus_required';
  end if;
  if (select count(*) from darbak_groups where owner_id = p_id) >= 3 then
    raise exception 'too_many';
  end if;
  p_name := left(btrim(coalesce(p_name, '')), 30);
  if p_name = '' then raise exception 'group_name_required'; end if;
  loop
    b := gen_random_bytes(8);
    c := '';
    for i in 0..7 loop
      c := c || substr(alphabet, 1 + (get_byte(b, i) % 32), 1);
    end loop;
    exit when not exists (select 1 from darbak_groups where code = c);
  end loop;
  insert into darbak_groups (code, name, owner_id, is_private) values (c, p_name, p_id, coalesce(p_private, false));
  insert into darbak_members (group_code, member_id) values (c, p_id);
  return c;
end $$;

-- الحالة: نرجّع وقت بداية التجربة (عشان التطبيق يحسب الباقي) + هل هي شغّالة
create or replace function public.darbak_my_status(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  me darbak_profiles;
  nxt int;
begin
  perform darbak_check(p_id, p_secret);
  select * into me from darbak_profiles where id = p_id;
  if me.pioneer_no is null and coalesce(btrim(me.name), '') <> '' then
    perform pg_advisory_xact_lock(50050);
    select greatest(coalesce(max(pioneer_no), 2), 2) + 1 into nxt from darbak_profiles;
    if nxt <= 50 then
      update darbak_profiles set pioneer_no = nxt, pioneer_at = now() where id = p_id and pioneer_no is null;
      select * into me from darbak_profiles where id = p_id;
    end if;
  end if;
  return jsonb_build_object(
    'plusGranted', me.plus_granted or exists (select 1 from darbak_admins a where a.member_id = p_id),
    'board', me.board,
    'trialAt', extract(epoch from me.trial_at)::bigint,
    'trialOn', darbak_trial_active(me),
    'pioneer', me.pioneer_no,
    'pioneerAt', extract(epoch from coalesce(me.pioneer_at, me.created_at))::bigint,
    'invited', (select count(*) from darbak_profiles q
                where q.ref_by = p_id
                  and exists (select 1 from darbak_daily d where d.member_id = q.id and d.goal)),
    'pendingInvites', (select count(*) from darbak_profiles q where q.ref_by = p_id),
    'lastInvite', (select q.name from darbak_profiles q where q.ref_by = p_id order by q.ref_at desc nulls last limit 1),
    'invitees', coalesce((
      select jsonb_agg(jsonb_build_object(
               'name', q.name,
               'goal', exists (select 1 from darbak_daily d where d.member_id = q.id and d.goal))
             order by q.ref_at)
      from (select * from darbak_profiles where ref_by = p_id order by ref_at limit 10) q), '[]'::jsonb),
    'invitedBy', me.ref_by is not null,
    'canClaim', me.ref_by is null and me.created_at > now() - interval '7 days'
  );
end $$;
