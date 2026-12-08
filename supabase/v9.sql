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

-- ========== لوحة الأدمن الجديدة ==========

-- المشتريات (للوحة «أرباحي»). التطبيق يسجل كل عملية شراء مرة وحدة (رقم العملية من أبل).
create table if not exists public.darbak_purchases (
  tx_id        text primary key,
  member_id    uuid not null,
  product      text not null,
  purchased_at timestamptz not null,
  env          text,
  logged_at    timestamptz not null default now()
);
alter table public.darbak_purchases enable row level security;
revoke all on public.darbak_purchases from anon, authenticated;

create or replace function public.darbak_log_purchase(p_id uuid, p_secret text, p_tx text, p_product text, p_date double precision, p_env text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if p_product not in ('com.f8d.steps.plus', 'com.f8d.steps.plus.offer') then return; end if;
  insert into darbak_purchases (tx_id, member_id, product, purchased_at, env)
  values (left(p_tx, 64), p_id, p_product, coalesce(to_timestamp(p_date), now()), left(coalesce(p_env, ''), 20))
  on conflict (tx_id) do nothing;
end $$;

-- إعدادات الأرباح ووضع الصيانة
alter table public.darbak_config add column if not exists price_regular numeric not null default 29.99;
alter table public.darbak_config add column if not exists price_offer numeric not null default 19.99;
alter table public.darbak_config add column if not exists vat_pct numeric not null default 15;
alter table public.darbak_config add column if not exists fee_pct numeric not null default 15;
alter table public.darbak_config add column if not exists maintenance boolean not null default false;
alter table public.darbak_config add column if not exists maintenance_text text;

-- التحدي الخاص (للكل): عنوان يكتبه الأدمن + هدف خطوات + مدة
create table if not exists public.darbak_special (
  id         int primary key default 1 check (id = 1),
  title      text,
  target     int not null default 100000,
  start_day  date,
  end_day    date,
  active     boolean not null default false
);
insert into public.darbak_special (id) values (1) on conflict do nothing;
alter table public.darbak_special enable row level security;
revoke all on public.darbak_special from anon, authenticated;

-- سجل تغييرات اللوحة
create table if not exists public.darbak_admin_log (
  id        bigserial primary key,
  admin_id  uuid not null,
  action    text not null,
  at        timestamptz not null default now()
);
alter table public.darbak_admin_log enable row level security;
revoke all on public.darbak_admin_log from anon, authenticated;

create or replace function public.darbak_admin_add_log(p_id uuid, p_secret text, p_action text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  insert into darbak_admin_log (admin_id, action) values (p_id, left(coalesce(p_action, ''), 200));
end $$;

-- حظر من التطبيق كامل: يطلع من كل القروبات، ما يقدر يدخل أو ينشئ قروب، ويختفي من الصدارة
alter table public.darbak_profiles add column if not exists banned boolean not null default false;

create or replace function public.darbak_banned_guard()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
begin
  if exists (select 1 from darbak_profiles where id = coalesce(new.member_id, null) and banned) then
    raise exception 'banned';
  end if;
  return new;
end $$;
drop trigger if exists darbak_members_banned on public.darbak_members;
create trigger darbak_members_banned before insert on public.darbak_members
  for each row execute function public.darbak_banned_guard();

create or replace function public.darbak_admin_set_member(p_id uuid, p_secret text, p_member uuid, p_field text, p_value boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if p_field = 'plus' then
    update darbak_profiles set plus_granted = coalesce(p_value, false) where id = p_member;
  elsif p_field = 'hidden' then
    update darbak_profiles set board_hidden = coalesce(p_value, false) where id = p_member;
  elsif p_field = 'banned' then
    if p_member = p_id then raise exception 'not_self'; end if;
    update darbak_profiles set banned = coalesce(p_value, false), board_hidden = coalesce(p_value, false) or board_hidden
     where id = p_member;
    if coalesce(p_value, false) then
      delete from darbak_members m where m.member_id = p_member
        and not exists (select 1 from darbak_groups g where g.code = m.group_code and g.owner_id = p_member);
      delete from darbak_groups where owner_id = p_member;
    end if;
  else
    raise exception 'bad_field';
  end if;
end $$;

create or replace function public.darbak_admin_set_money(p_id uuid, p_secret text, p_regular numeric, p_offer numeric, p_vat numeric, p_fee numeric)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_config set
    price_regular = greatest(coalesce(p_regular, price_regular), 0),
    price_offer   = greatest(coalesce(p_offer, price_offer), 0),
    vat_pct       = least(greatest(coalesce(p_vat, vat_pct), 0), 100),
    fee_pct       = least(greatest(coalesce(p_fee, fee_pct), 0), 100),
    updated_at = now()
  where id = 1;
end $$;

create or replace function public.darbak_admin_set_maintenance(p_id uuid, p_secret text, p_on boolean, p_text text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_config set maintenance = coalesce(p_on, false),
         maintenance_text = left(nullif(btrim(coalesce(p_text, '')), ''), 200), updated_at = now()
   where id = 1;
end $$;

create or replace function public.darbak_admin_set_special(p_id uuid, p_secret text, p_active boolean, p_title text, p_target int, p_start date, p_end date)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if coalesce(p_active, false) and (p_start is null or p_end is null or p_end < p_start) then raise exception 'bad_dates'; end if;
  update darbak_special set active = coalesce(p_active, false),
         title = left(nullif(btrim(coalesce(p_title, '')), ''), 60),
         target = least(greatest(coalesce(p_target, 100000), 1000), 10000000),
         start_day = p_start, end_day = p_end
   where id = 1;
end $$;

-- كل بيانات اللوحة الجديدة في طلب واحد
create or replace function public.darbak_admin_more(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  wk date := (date_trunc('week', now() + interval '1 day') - interval '1 day')::date;
begin
  perform darbak_admin_check(p_id, p_secret);
  return jsonb_build_object(
    'plus',       (select count(*) from darbak_profiles where plus),
    'plusGranted',(select count(*) from darbak_profiles where plus_granted),
    'newToday',   (select count(*) from darbak_profiles where (created_at at time zone 'Asia/Riyadh')::date = (now() at time zone 'Asia/Riyadh')::date),
    'pioneers',   (select count(*) from darbak_profiles where pioneer_no is not null),
    'banned',     (select coalesce(jsonb_agg(id::text), '[]'::jsonb) from darbak_profiles where banned),
    'pioneerOf',  (select coalesce(jsonb_object_agg(id::text, pioneer_no), '{}'::jsonb) from darbak_profiles where pioneer_no is not null),
    'purchases', coalesce((
      select jsonb_agg(jsonb_build_object(
        'day', to_char((purchased_at at time zone 'Asia/Riyadh')::date, 'YYYY-MM-DD'),
        'product', product, 'sandbox', env ilike 'sandbox%'))
      from darbak_purchases), '[]'::jsonb),
    'money', (select jsonb_build_object('regular', price_regular, 'offer', price_offer, 'vat', vat_pct, 'fee', fee_pct,
                                        'maintenance', maintenance, 'maintenanceText', maintenance_text)
              from darbak_config where id = 1),
    'special', (select jsonb_build_object('active', active, 'title', title, 'target', target,
                                          'start', to_char(start_day, 'YYYY-MM-DD'), 'end', to_char(end_day, 'YYYY-MM-DD'))
                from darbak_special where id = 1),
    'topGroups', coalesce((
      select jsonb_agg(t order by t->>'steps' desc) from (
        select jsonb_build_object('code', g.code, 'name', g.name,
          'members', (select count(*) from darbak_members m where m.group_code = g.code),
          'steps', (select coalesce(sum(x), 0) from darbak_members m join darbak_profiles p on p.id = m.member_id,
                      unnest(p.days) x where m.group_code = g.code and p.week_start = wk)) t
        from darbak_groups g
        order by (select coalesce(sum(x), 0) from darbak_members m join darbak_profiles p on p.id = m.member_id,
                    unnest(p.days) x where m.group_code = g.code and p.week_start = wk) desc
        limit 10) s), '[]'::jsonb),
    'log', coalesce((
      select jsonb_agg(jsonb_build_object('action', l.action, 'at', extract(epoch from l.at)::bigint,
                                          'who', coalesce((select name from darbak_profiles where id = l.admin_id), '—'))
                       order by l.at desc)
      from (select * from darbak_admin_log order by at desc limit 100) l), '[]'::jsonb)
  );
end $$;

-- الإعدادات العامة (نفس v5 + وضع الصيانة + التحدي الخاص)
create or replace function public.darbak_config_public()
returns jsonb language sql security definer set search_path = public, extensions as $$
  select jsonb_build_object(
    'minVersion', c.min_version,
    'updateMessage', c.update_message,
    'announcement', case when c.announcement_active and coalesce(c.announcement_title, '') <> '' then
      jsonb_build_object('id', c.announcement_id, 'title', c.announcement_title, 'body', coalesce(c.announcement_body, ''))
    end,
    'plusOffer', c.plus_offer,
    'plusOfferText', c.plus_offer_text,
    'storeUrl', c.store_url,
    'maintenance', c.maintenance,
    'maintenanceText', c.maintenance_text,
    'special', (select case when s.active and s.end_day >= (now() at time zone 'Asia/Riyadh')::date then
                  jsonb_build_object('title', s.title, 'target', s.target,
                                     'start', to_char(s.start_day, 'YYYY-MM-DD'), 'end', to_char(s.end_day, 'YYYY-MM-DD'))
                end from darbak_special s where s.id = 1),
    'challenges', coalesce((select jsonb_object_agg(o.period_key, o.data) from darbak_challenge_overrides o), '{}'::jsonb)
  ) from darbak_config c where c.id = 1;
$$;
