-- خطوتك — v21
-- ١) الرواد: من أول ٥٠ → أول ١٠٠ (وصلنا ٦٠ مستخدم الحمدلله)
-- ٢) منح بلس بمدة محددة: أيام / شهور / للأبد (ينتهي تلقائياً)
-- ٣) إشعار موجّه لشخص واحد من الأدمن

-- ========== انتهاء مدة البلس المجاني ==========
-- عمود تاريخ الانتهاء. فاضي = للأبد. كل منح بمدة يحط تاريخ، وأول ما يعدّيه نشيل البلس.
alter table public.darbak_profiles
  add column if not exists plus_granted_until timestamptz;

-- نشيل البلس المجاني عن اللي انتهت مدته (نناديها قبل أي قراءة مهمة)
create or replace function public.darbak_expire_grants()
returns void language sql security definer set search_path = public, extensions as $$
  update darbak_profiles
     set plus_granted = false, plus_granted_until = null
   where plus_granted
     and plus_granted_until is not null
     and plus_granted_until <= now();
$$;
revoke execute on function public.darbak_expire_grants() from public, anon, authenticated;

-- ========== منح بلس مجاني بمدة ==========
-- p_days فاضي = للأبد. غير كذا = الحين + هالعدد من الأيام.
create or replace function public.darbak_admin_grant_plus(p_id uuid, p_secret text, p_member uuid, p_days int default null)
returns timestamptz language plpgsql security definer set search_path = public, extensions as $$
declare
  until timestamptz;
begin
  perform darbak_admin_check(p_id, p_secret);
  if p_days is null then
    until := null;                                   -- للأبد
  else
    if p_days <= 0 then raise exception 'bad_days'; end if;
    until := now() + make_interval(days => p_days);
  end if;
  update darbak_profiles
     set plus_granted = true, plus_granted_until = until
   where id = p_member;
  -- نبشّره بإشعار (نفس الكلام عربي/انقليزي)
  perform darbak_push_to(p_member,
    'مبروك! 🎉', 'صار عندك بلس خطوتك هدية — استمتع بكل المزايا',
    'Congrats! 🎉', 'You got Khatwatak Plus as a gift — enjoy all features',
    'grant-' || extract(epoch from now())::bigint);
  return until;
end $$;
revoke execute on function public.darbak_admin_grant_plus(uuid, text, uuid, int) from public, anon;

-- ========== إشعار موجّه لشخص واحد ==========
create or replace function public.darbak_admin_push_one(p_id uuid, p_secret text, p_member uuid, p_title text, p_body text)
returns int language plpgsql security definer set search_path = public, extensions as $$
declare
  n int;
begin
  perform darbak_admin_check(p_id, p_secret);
  if coalesce(btrim(p_title), '') = '' then raise exception 'empty'; end if;
  if not exists (select 1 from darbak_push_tokens where member_id = p_member and news) then
    return 0;                                        -- ما عنده إشعارات مفعّلة
  end if;
  perform darbak_push_to(p_member,
    left(p_title, 80), left(coalesce(p_body, ''), 240),
    left(p_title, 80), left(coalesce(p_body, ''), 240),
    'admin1-' || extract(epoch from now())::bigint);
  get diagnostics n = row_count;
  return 1;
end $$;
revoke execute on function public.darbak_admin_push_one(uuid, text, uuid, text, text) from public, anon;

-- ========== الرواد: أول ١٠٠ ==========
-- نفس دالة v14 بالضبط، بس نخلي السقف ١٠٠ بدل ٥٠، ونشيل المنتهية مدتهم قبلها.
create or replace function public.darbak_my_status(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  me darbak_profiles;
  nxt int;
begin
  perform darbak_check(p_id, p_secret);
  perform darbak_expire_grants();
  select * into me from darbak_profiles where id = p_id;
  if me.pioneer_no is null and coalesce(btrim(me.name), '') <> '' then
    perform pg_advisory_xact_lock(50050);
    select greatest(coalesce(max(pioneer_no), 2), 2) + 1 into nxt from darbak_profiles;
    if nxt <= 100 then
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
