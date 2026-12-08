-- خطوتك 6.0: كل تعديلات السيرفر للتحديث الجديد.
-- شغّله مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run)، بعد v8.sql.
-- تقدر تعيد تشغيله بدون مشاكل.

-- ========== إخفاء ظهوري ==========
alter table public.darbak_profiles add column if not exists hide_seen boolean not null default false;

create or replace function public.darbak_set_hidden(p_id uuid, p_secret text, p_on boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  update darbak_profiles set hide_seen = coalesce(p_on, false) where id = p_id;
end $$;

-- قروباتي (نفس v7 + لو مخفي ما يطلع «آخر تحديث»)
create or replace function public.darbak_my_groups(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'code', g.code,
      'name', g.name,
      'owner', g.owner_id,
      'private', g.is_private,
      'members', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', p.id,
          'name', p.name,
          'emoji', p.emoji,
          'level', p.level,
          'plus', (p.plus or p.plus_granted),
          'streak', p.streak,
          'role', case when p.id = g.owner_id then 'owner' else m.role end,
          'week', to_char(p.week_start, 'YYYY-MM-DD'),
          'days', to_jsonb(p.days),
          'pioneer', p.pioneer_no,
          'hidden', (p.hide_seen and p.id <> p_id),
          'updated', case when p.hide_seen and p.id <> p_id then 0 else extract(epoch from p.updated_at)::bigint end
        ) order by m.joined_at), '[]'::jsonb)
        from darbak_members m join darbak_profiles p on p.id = m.member_id
        where m.group_code = g.code
      ),
      'requests', case when g.owner_id = p_id or me.role = 'admin' then (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', p.id, 'name', p.name, 'level', p.level, 'plus', p.plus
        ) order by r.requested_at), '[]'::jsonb)
        from darbak_requests r join darbak_profiles p on p.id = r.member_id
        where r.group_code = g.code
      ) else '[]'::jsonb end,
      'challenge', (
        select jsonb_build_object(
          'id', c.id,
          'metric', c.metric,
          'kind', c.kind,
          'target', c.target,
          'start', to_char(c.start_day, 'YYYY-MM-DD'),
          'end', to_char(c.end_day, 'YYYY-MM-DD'),
          'standings', (
            select coalesce(jsonb_agg(jsonb_build_object(
              'id', m2.member_id,
              'total', darbak_challenge_total(c.id, m2.member_id),
              'reached', (select extract(epoch from r.reached_at)::bigint
                            from darbak_challenge_reached r
                           where r.challenge_id = c.id and r.member_id = m2.member_id)
            )), '[]'::jsonb)
            from darbak_members m2 where m2.group_code = g.code
          )
        )
        from darbak_challenges c
        where c.group_code = g.code and not c.cancelled
          and c.end_day >= current_date - 3
        order by c.id desc limit 1
      )
    ) order by me.joined_at)
    from darbak_groups g
    join darbak_members me on me.group_code = g.code and me.member_id = p_id
  ), '[]'::jsonb);
end $$;


-- ========== شارة أول ٥٠ (الرواد) ==========
alter table public.darbak_profiles add column if not exists pioneer_no int;
alter table public.darbak_profiles add column if not exists pioneer_at timestamptz;
create unique index if not exists darbak_profiles_pioneer_no on public.darbak_profiles(pioneer_no) where pioneer_no is not null;

-- حالتي (نفس v8 + رقم الرواد)
create or replace function public.darbak_my_status(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  me darbak_profiles;
  nxt int;
begin
  perform darbak_check(p_id, p_secret);
  select * into me from darbak_profiles where id = p_id;
  -- شارة أول ٥٠: أول ما يفتح التطبيق ياخذ الرقم الجاي (١ و٢ محجوزة)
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

-- الأدمن يعطي رقم معيّن (مثلاً #01 و#02) أو يشيله (p_no = null)
create or replace function public.darbak_admin_set_pioneer(p_id uuid, p_secret text, p_member uuid, p_no int)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if p_no is not null and (p_no < 1 or p_no > 50) then raise exception 'bad number'; end if;
  update darbak_profiles set pioneer_no = null where pioneer_no = p_no and id <> p_member;
  update darbak_profiles set pioneer_no = p_no, pioneer_at = coalesce(pioneer_at, now()) where id = p_member;
end $$;
