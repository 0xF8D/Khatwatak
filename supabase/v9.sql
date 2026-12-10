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
                                        'plusStrict', plus_strict,
                                        'maintenance', maintenance, 'maintenanceText', maintenance_text)
              from darbak_config where id = 1),
    'special', (select jsonb_build_object('active', active, 'title', title, 'target', target,
                                          'start', to_char(start_day, 'YYYY-MM-DD'), 'end', to_char(end_day, 'YYYY-MM-DD'))
                from darbak_special where id = 1),
    'topGroups', coalesce((
      select jsonb_agg(t order by (t->>'steps')::bigint desc) from (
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

-- ========== الإشعارات الفورية (APNs) ==========
-- السيرفر يحط الإشعار في «صندوق الإرسال»، والدالة push (Edge Function) ترسله لأبل.

create extension if not exists pg_net;

create table if not exists public.darbak_push_tokens (
  member_id  uuid primary key references public.darbak_profiles(id) on delete cascade,
  token      text not null,
  lang       text not null default 'ar',
  news       boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.darbak_push_tokens enable row level security;
revoke all on public.darbak_push_tokens from anon, authenticated;

create table if not exists public.darbak_push_outbox (
  id         bigserial primary key,
  member_id  uuid not null,
  title      text not null,
  body       text not null,
  collapse   text,
  created_at timestamptz not null default now(),
  sent_at    timestamptz,
  tries      int not null default 0
);
create index if not exists darbak_push_outbox_unsent on public.darbak_push_outbox (id) where sent_at is null;
alter table public.darbak_push_outbox enable row level security;
revoke all on public.darbak_push_outbox from anon, authenticated;

-- رابط دالة push وكلمة السر بينها وبين السيرفر (تنعبى مرة وحدة، شوف الشرح تحت)
create table if not exists public.darbak_push_cfg (
  id     int primary key default 1 check (id = 1),
  url    text,
  secret text
);
insert into public.darbak_push_cfg (id) values (1) on conflict do nothing;
alter table public.darbak_push_cfg enable row level security;
revoke all on public.darbak_push_cfg from anon, authenticated;

-- التطبيق يرسل رمز الجهاز. يرجع true لو الإشعارات الفورية شغالة في السيرفر
create or replace function public.darbak_set_push(p_id uuid, p_secret text, p_token text, p_lang text, p_news boolean)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  if coalesce(p_token, '') = '' then
    delete from darbak_push_tokens where member_id = p_id;
  else
    delete from darbak_push_tokens where token = p_token and member_id <> p_id;
    insert into darbak_push_tokens (member_id, token, lang, news, updated_at)
    values (p_id, left(p_token, 200), case when p_lang = 'en' then 'en' else 'ar' end, coalesce(p_news, true), now())
    on conflict (member_id) do update set token = excluded.token, lang = excluded.lang, news = excluded.news, updated_at = now();
  end if;
  return exists (select 1 from darbak_push_cfg where id = 1 and coalesce(url, '') <> '' and coalesce(secret, '') <> '');
end $$;

-- يحط إشعار في الصندوق (بلغة الشخص)
create or replace function public.darbak_push_to(p_member uuid, p_ar_title text, p_ar_body text, p_en_title text, p_en_body text, p_collapse text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  t darbak_push_tokens;
begin
  select * into t from darbak_push_tokens where member_id = p_member;
  if not found then return; end if;
  insert into darbak_push_outbox (member_id, title, body, collapse)
  values (p_member,
          case when t.lang = 'en' then p_en_title else p_ar_title end,
          case when t.lang = 'en' then p_en_body else p_ar_body end,
          p_collapse);
end $$;
revoke execute on function public.darbak_push_to(uuid, text, text, text, text, text) from public, anon, authenticated;

-- أول ما ينحط إشعار: نصحّي دالة push (ما يأخر الطلب الأصلي، وما يخربه لو فشل)
create or replace function public.darbak_push_kick()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare
  c darbak_push_cfg;
begin
  select * into c from darbak_push_cfg where id = 1;
  if coalesce(c.url, '') <> '' and coalesce(c.secret, '') <> '' then
    begin
      perform net.http_post(url := c.url, body := '{"mode":"flush"}'::jsonb,
                            headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret));
    exception when others then null;
    end;
  end if;
  return null;
end $$;
drop trigger if exists darbak_push_outbox_kick on public.darbak_push_outbox;
create trigger darbak_push_outbox_kick after insert on public.darbak_push_outbox
  for each statement execute function public.darbak_push_kick();

-- «قم امشِ»
create or replace function public.darbak_push_on_nudge()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare
  who text; grp text;
begin
  select name into who from darbak_profiles where id = new.from_id;
  select name into grp from darbak_groups where code = new.group_code;
  perform darbak_push_to(new.to_id,
    '👊 ' || coalesce(who, '') || ' يقول: قم امشِ!', 'من «' || coalesce(grp, '') || '». يلا حرّك رجولك 🚶',
    '👊 ' || coalesce(who, '') || ' says: get walking!', 'From “' || coalesce(grp, '') || '”. Let''s move 🚶',
    'nudge-' || new.id);
  return new;
end $$;
drop trigger if exists darbak_nudges_push on public.darbak_nudges;
create trigger darbak_nudges_push after insert on public.darbak_nudges
  for each row execute function public.darbak_push_on_nudge();

-- طلب دخول قروب خاص ← المالك والمشرفين
create or replace function public.darbak_push_on_request()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare
  who text; g darbak_groups; r record;
begin
  select name into who from darbak_profiles where id = new.member_id;
  select * into g from darbak_groups where code = new.group_code;
  for r in select g.owner_id as id union select member_id from darbak_members where group_code = new.group_code and role = 'admin' loop
    perform darbak_push_to(r.id,
      '🙋 ' || coalesce(who, '') || ' يبي يدخل «' || coalesce(g.name, '') || '»', 'افتح القروب واقبله أو ارفضه',
      '🙋 ' || coalesce(who, '') || ' wants to join “' || coalesce(g.name, '') || '”', 'Open the group to accept or decline',
      'request-' || new.group_code || '-' || new.member_id);
  end loop;
  return new;
end $$;
drop trigger if exists darbak_requests_push on public.darbak_requests;
create trigger darbak_requests_push after insert on public.darbak_requests
  for each row execute function public.darbak_push_on_request();

-- أحد استعمل كود دعوتك + «تعداك» في القروب
create table if not exists public.darbak_push_overtake (
  group_code text not null,
  member_id  uuid not null,
  day        date not null,
  primary key (group_code, member_id, day)
);
alter table public.darbak_push_overtake enable row level security;
revoke all on public.darbak_push_overtake from anon, authenticated;

create or replace function public.darbak_push_on_profile()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  wk date := (date_trunc('week', (now() at time zone 'Asia/Riyadh') + interval '1 day') - interval '1 day')::date;
  i int := (today - wk) + 1;
  mine_old int; mine_new int; r record;
begin
  -- كود الدعوة
  if new.ref_by is not null and old.ref_by is null then
    perform darbak_push_to(new.ref_by,
      '🎁 ' || coalesce(new.name, 'أحد') || ' استعمل كودك!', 'لما يوصل ٣ من أخوياك هدفهم، تاخذ ثيم من اختيارك هدية',
      '🎁 ' || coalesce(new.name, 'Someone') || ' used your code!', 'When 3 friends hit their goal, you get a theme of your choice',
      'invite-' || new.id);
  end if;
  -- تعداك: خطواته اليوم عدّت واحد في قروبه كان قدامه
  if new.week_start = wk and new.days is distinct from old.days and i between 1 and 7 then
    mine_new := coalesce(new.days[i], 0);
    mine_old := case when old.week_start = wk then coalesce(old.days[i], 0) else 0 end;
    if mine_new > mine_old then
      for r in
        select p.id, m.group_code, g.name as gname
          from darbak_members me
          join darbak_members m on m.group_code = me.group_code and m.member_id <> new.id
          join darbak_profiles p on p.id = m.member_id
          join darbak_groups g on g.code = m.group_code
         where me.member_id = new.id
           and p.week_start = wk
           and coalesce(p.days[i], 0) >= mine_old and coalesce(p.days[i], 0) < mine_new
           and coalesce(p.days[i], 0) > 0
      loop
        insert into darbak_push_overtake (group_code, member_id, day) values (r.group_code, r.id, today)
        on conflict do nothing;
        if found then
          perform darbak_push_to(r.id,
            '🏃 ' || coalesce(new.name, '') || ' تعداك!', 'في «' || r.gname || '». قم امشِ ورجّع مركزك 💪',
            '🏃 ' || coalesce(new.name, '') || ' passed you!', 'In “' || r.gname || '”. Get walking and take it back 💪',
            'overtake-' || r.group_code || '-' || today);
        end if;
      end loop;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists darbak_profiles_push on public.darbak_profiles;
create trigger darbak_profiles_push after update on public.darbak_profiles
  for each row execute function public.darbak_push_on_profile();

-- إشعار من الأدمن للكل (أو بلس، أو لغة). يحط الإشعارات في الصندوق ويرجع كم واحد
create or replace function public.darbak_admin_broadcast(p_id uuid, p_secret text, p_title text, p_body text, p_audience text)
returns int language plpgsql security definer set search_path = public, extensions as $$
declare
  n int;
begin
  perform darbak_admin_check(p_id, p_secret);
  if coalesce(btrim(p_title), '') = '' then raise exception 'empty'; end if;
  insert into darbak_push_outbox (member_id, title, body, collapse)
  select t.member_id, left(p_title, 80), left(coalesce(p_body, ''), 240), 'news-' || extract(epoch from now())::bigint
    from darbak_push_tokens t join darbak_profiles p on p.id = t.member_id
   where t.news and not p.banned
     and case coalesce(p_audience, 'all')
           when 'plus' then (p.plus or p.plus_granted)
           when 'ar' then t.lang = 'ar'
           when 'en' then t.lang = 'en'
           else true end;
  get diagnostics n = row_count;
  return n;
end $$;

-- كم جهاز مسجل للإشعارات (للوحة)
create or replace function public.darbak_admin_push_stats(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  return jsonb_build_object(
    'tokens', (select count(*) from darbak_push_tokens),
    'news', (select count(*) from darbak_push_tokens where news),
    'ar', (select count(*) from darbak_push_tokens where news and lang = 'ar'),
    'en', (select count(*) from darbak_push_tokens where news and lang = 'en'),
    'plus', (select count(*) from darbak_push_tokens t join darbak_profiles p on p.id = t.member_id where t.news and (p.plus or p.plus_granted)),
    'ready', exists (select 1 from darbak_push_cfg where id = 1 and coalesce(url, '') <> '' and coalesce(secret, '') <> ''),
    'pending', (select count(*) from darbak_push_outbox where sent_at is null and tries < 3)
  );
end $$;

-- ========== حماية بلس ==========
-- بلس ما ينفتح في السيرفر إلا بعد ما الدالة verify-plus تتأكد من إيصال أبل (موقّع من أبل).
alter table public.darbak_profiles add column if not exists plus_verified boolean not null default false;

-- الحماية تشتغل بس لما تفعّلها من لوحة الأدمن (بعد ما تنشر verify-plus)
alter table public.darbak_config add column if not exists plus_strict boolean not null default false;

create or replace function public.darbak_plus_guard()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
begin
  if new.plus and not new.plus_verified
     and coalesce((select plus_strict from darbak_config where id = 1), false) then
    new.plus := false;
  end if;
  return new;
end $$;
drop trigger if exists darbak_profiles_plus_guard on public.darbak_profiles;
create trigger darbak_profiles_plus_guard before insert or update on public.darbak_profiles
  for each row execute function public.darbak_plus_guard();

-- ========== لدالة push بس (service role) ==========
alter table public.darbak_push_outbox add column if not exists claimed_at timestamptz;

create or replace function public.darbak_push_claim(p_limit int)
returns table (id bigint, token text, title text, body text, collapse text)
language plpgsql security definer set search_path = public, extensions as $$
#variable_conflict use_column
begin
  return query
  with c as (
    select o.id from darbak_push_outbox o
     where o.sent_at is null and o.tries < 3
       and (o.claimed_at is null or o.claimed_at < now() - interval '2 minutes')
     order by o.id
     limit greatest(least(coalesce(p_limit, 300), 1000), 1)
     for update skip locked
  ), u as (
    update darbak_push_outbox o set claimed_at = now(), tries = o.tries + 1
      from c where o.id = c.id
    returning o.id, o.member_id, o.title, o.body, o.collapse
  )
  select u.id, t.token, u.title, u.body, u.collapse
    from u join darbak_push_tokens t on t.member_id = u.member_id;
  -- اللي ما عنده جهاز مسجل: نعتبره خلص
  update darbak_push_outbox o set sent_at = now()
   where o.sent_at is null and not exists (select 1 from darbak_push_tokens t where t.member_id = o.member_id);
end $$;

create or replace function public.darbak_push_done(p_sent bigint[], p_bad text[])
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  update darbak_push_outbox set sent_at = now() where id = any(coalesce(p_sent, '{}'));
  delete from darbak_push_tokens where token = any(coalesce(p_bad, '{}'));
  delete from darbak_push_outbox where created_at < now() - interval '14 days';
end $$;

revoke execute on function public.darbak_push_claim(int) from public, anon, authenticated;
revoke execute on function public.darbak_push_done(bigint[], text[]) from public, anon, authenticated;

-- لدالة verify-plus بس (service role): يثبت بلس بعد ما يتأكد من إيصال أبل
-- نفس الإيصال يفتح بلس لـ٥ حسابات بالكثير (نفس الشخص يحذف التطبيق ويرجع، أو جواله الثاني)
create table if not exists public.darbak_plus_links (
  tx_id     text not null,
  member_id uuid not null,
  at        timestamptz not null default now(),
  primary key (tx_id, member_id)
);
alter table public.darbak_plus_links enable row level security;
revoke all on public.darbak_plus_links from anon, authenticated;

create or replace function public.darbak_plus_verified(p_member uuid, p_tx text, p_product text, p_date double precision, p_env text, p_active boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if not exists (select 1 from darbak_plus_links where tx_id = p_tx and member_id = p_member)
     and (select count(*) from darbak_plus_links where tx_id = p_tx) >= 5 then
    raise exception 'too_many_accounts';
  end if;
  insert into darbak_plus_links (tx_id, member_id) values (left(p_tx, 64), p_member) on conflict do nothing;
  update darbak_profiles set plus_verified = true, plus = coalesce(p_active, true) where id = p_member;
  insert into darbak_purchases (tx_id, member_id, product, purchased_at, env)
  values (left(p_tx, 64), p_member, p_product, coalesce(to_timestamp(p_date), now()), left(coalesce(p_env, ''), 20))
  on conflict (tx_id) do nothing;
end $$;
revoke execute on function public.darbak_plus_verified(uuid, text, text, double precision, text, boolean) from public, anon, authenticated;
grant execute on function public.darbak_push_claim(int) to service_role;
grant execute on function public.darbak_push_done(bigint[], text[]) to service_role;
grant execute on function public.darbak_plus_verified(uuid, text, text, double precision, text, boolean) to service_role;
grant execute on function public.darbak_check(uuid, text) to service_role;

-- ========== آخر خطوة (مرة وحدة، بعد ما تنشر دالة push) ==========
-- غيّر PROJECT_REF لرقم مشروعك (موجود في رابط Supabase) وكلمة السر نفس PUSH_SECRET، وشغّل السطر:
-- update public.darbak_push_cfg set url = 'https://PROJECT_REF.supabase.co/functions/v1/push', secret = 'نفس_PUSH_SECRET' where id = 1;


create or replace function public.darbak_admin_set_plus_strict(p_id uuid, p_secret text, p_on boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_config set plus_strict = coalesce(p_on, false), updated_at = now() where id = 1;
end $$;

-- إنشاء قروب: بلس المدفوع أو بلس الهدية من الأدمن (قبل كان المدفوع بس)
create or replace function public.darbak_create_group(p_id uuid, p_secret text, p_name text, p_private boolean default false)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  c text;
  b bytea;
  i int;
begin
  perform darbak_check(p_id, p_secret);
  if not exists (select 1 from darbak_profiles where id = p_id and (plus or plus_granted)) then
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
