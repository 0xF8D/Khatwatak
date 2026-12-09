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

-- ─── ٣. الأسماء ما تتكرر (Az و az نفس الاسم) ───
create or replace function public.darbak_name_key(t text)
returns text language sql immutable as $$ select lower(btrim(coalesce(t, ''))) $$;

-- اسم فاضي؟ لو مأخوذ نزيد رقم: «محمد» ← «محمد 2»
create or replace function public.darbak_unique_name(p_base text, p_except uuid default null)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  base text := left(btrim(coalesce(p_base, '')), 20);
  n int := 2;
  c text;
begin
  if base = '' then base := 'Walker'; end if;
  c := base;
  while exists (select 1 from darbak_profiles
                where darbak_name_key(name) = darbak_name_key(c)
                  and (p_except is null or id <> p_except)) loop
    c := base || ' ' || n;
    n := n + 1;
  end loop;
  return c;
end $$;

-- الأسماء المكررة الموجودة: الأقدم ياخذ الاسم، والباقين يصير لهم رقم (والتطبيق ياخذ الاسم الجديد)
do $$
declare
  r record;
begin
  for r in
    select id, name from (
      select id, name,
             row_number() over (partition by darbak_name_key(name) order by created_at, id) as rn
      from darbak_profiles
    ) x where rn > 1
  loop
    update darbak_profiles set name = darbak_unique_name(r.name, r.id), renamed_at = now() where id = r.id;
  end loop;
end $$;

create unique index if not exists darbak_profiles_name_key on public.darbak_profiles (darbak_name_key(name));

-- تغيير الاسم من التطبيق: ok / taken / short / bad
create or replace function public.darbak_set_name(p_id uuid, p_secret text, p_name text)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  n text := left(btrim(coalesce(p_name, '')), 24);
begin
  perform darbak_check(p_id, p_secret);
  if char_length(n) < 3 then return 'short'; end if;
  if exists (select 1 from darbak_profiles where darbak_name_key(name) = darbak_name_key(n) and id <> p_id) then
    return 'taken';
  end if;
  update darbak_profiles set name = n where id = p_id;
  return 'ok';
end $$;

-- الأدمن يغير الاسم: لو مأخوذ يزيد رقم
create or replace function public.darbak_admin_rename(p_id uuid, p_secret text, p_member uuid, p_name text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_profiles
     set name = darbak_unique_name(left(coalesce(nullif(btrim(p_name), ''), 'Walker'), 24), p_member),
         renamed_at = now()
   where id = p_member;
  update darbak_reports set resolved = true where target = p_member;
end $$;

-- حفظ البروفايل: نفس القديم، بس لو الاسم مأخوذ ما نغيره (حساب جديد ياخذ رقم زيادة)
create or replace function public.darbak_save_profile(
  p_id uuid, p_secret text, p_name text, p_emoji text,
  p_level int, p_week_start date, p_days int[], p_version text default null,
  p_plus boolean default null, p_daily jsonb default null
) returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  h text;
  clean int[];
  ch record;
  taken boolean;
  adjusted boolean := false;
begin
  if char_length(coalesce(p_secret, '')) < 16 then raise exception 'forbidden'; end if;
  h := encode(digest(p_secret, 'sha256'), 'hex');
  p_name := left(btrim(coalesce(p_name, '')), 24);
  if p_name = '' then raise exception 'name_required'; end if;
  if coalesce(array_length(p_days, 1), 0) <> 7 then raise exception 'bad_days'; end if;
  select array_agg(greatest(0, least(coalesce(x, 0), 150000)) order by i)
    into clean from unnest(p_days) with ordinality as t(x, i);

  taken := exists (select 1 from darbak_profiles where darbak_name_key(name) = darbak_name_key(p_name) and id <> p_id);
  if taken and not exists (select 1 from darbak_profiles where id = p_id) then
    p_name := darbak_unique_name(p_name, p_id);
    taken := false;
    adjusted := true;
  end if;

  insert into darbak_profiles (id, secret_hash, name, emoji, level, week_start, days, app_version, plus, updated_at, renamed_at)
  values (p_id, h, p_name, left(coalesce(nullif(p_emoji, ''), '🦁'), 8),
          greatest(1, least(coalesce(p_level, 1), 999)), p_week_start, clean, left(p_version, 16),
          coalesce(p_plus, false), now(), case when adjusted then now() end)
  on conflict (id) do update
    set name = case when taken or (char_length(excluded.name) < 3 and excluded.name <> darbak_profiles.name)
                    then darbak_profiles.name else excluded.name end,
        emoji = excluded.emoji, level = excluded.level,
        week_start = excluded.week_start, days = excluded.days,
        app_version = coalesce(excluded.app_version, darbak_profiles.app_version),
        plus = coalesce(p_plus, darbak_profiles.plus),
        updated_at = now()
    where darbak_profiles.secret_hash = h;
  if not found then raise exception 'forbidden'; end if;

  if p_daily is not null and jsonb_typeof(p_daily) = 'array' then
    insert into darbak_daily (member_id, day, steps, floors, meters, goal)
    select p_id, (e->>'d')::date,
           greatest(0, least(coalesce((e->>'s')::int, 0), 150000)),
           greatest(0, least(coalesce((e->>'f')::int, 0), 1000)),
           greatest(0, least(coalesce((e->>'m')::int, 0), 200000)),
           coalesce((e->>'g')::boolean, false)
    from jsonb_array_elements(p_daily) e
    where (e->>'d') ~ '^\d{4}-\d{2}-\d{2}$'
      and (e->>'d')::date between current_date - 40 and current_date + 1
    on conflict (member_id, day) do update
      set steps = excluded.steps, floors = excluded.floors, meters = excluded.meters, goal = excluded.goal;

    for ch in
      select c.id, c.target from darbak_challenges c
      join darbak_members m on m.group_code = c.group_code and m.member_id = p_id
      where c.kind = 'race' and not c.cancelled
        and current_date between c.start_day - 1 and c.end_day + 1
        and not exists (select 1 from darbak_challenge_reached r where r.challenge_id = c.id and r.member_id = p_id)
    loop
      if darbak_challenge_total(ch.id, p_id) >= ch.target then
        insert into darbak_challenge_reached (challenge_id, member_id) values (ch.id, p_id) on conflict do nothing;
      end if;
    end loop;
  end if;
end $$;

-- ─── ٤. سجل الأبطال العام (زر 🏆 في الرئيسية) ───
-- بطل كل يوم (آخر ٧ أيام)، كل أسبوع (آخر ٤)، كل شهر (آخر ٣). من اللي مشغلين «اظهر في الصدارة» بس.
create or replace function public.darbak_champions(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  wk date := today - extract(dow from today)::int;
  mo date := date_trunc('month', today)::date;
begin
  perform darbak_check(p_id, p_secret);
  return jsonb_build_object(
    'days', coalesce((
      select jsonb_agg(w order by w->>'from' desc) from (
        select (select jsonb_build_object('from', to_char(s.d0, 'YYYY-MM-DD'), 'id', p.id, 'name', p.name,
                                          'plus', coalesce(p.plus, false) or p.plus_granted, 'steps', sum(d.steps)::int)
                from darbak_daily d join darbak_profiles p on p.id = d.member_id
                where d.day = s.d0 and p.board and not p.board_hidden
                group by p.id having sum(d.steps) > 0
                order by sum(d.steps) desc limit 1) as w
        from generate_series(today - 7, today - 1, interval '1 day') as s(d0)
      ) x where w is not null), '[]'::jsonb),
    'weeks', coalesce((
      select jsonb_agg(w order by w->>'from' desc) from (
        select (select jsonb_build_object('from', to_char(s.d0, 'YYYY-MM-DD'), 'id', p.id, 'name', p.name,
                                          'plus', coalesce(p.plus, false) or p.plus_granted, 'steps', sum(d.steps)::int)
                from darbak_daily d join darbak_profiles p on p.id = d.member_id
                where d.day between s.d0::date and s.d0::date + 6 and p.board and not p.board_hidden
                group by p.id having sum(d.steps) > 0
                order by sum(d.steps) desc limit 1) as w
        from generate_series(wk - 28, wk - 7, interval '7 days') as s(d0)
      ) x where w is not null), '[]'::jsonb),
    'months', coalesce((
      select jsonb_agg(w order by w->>'from' desc) from (
        select (select jsonb_build_object('from', to_char(s.d0, 'YYYY-MM-DD'), 'id', p.id, 'name', p.name,
                                          'plus', coalesce(p.plus, false) or p.plus_granted, 'steps', sum(d.steps)::int)
                from darbak_daily d join darbak_profiles p on p.id = d.member_id
                where d.day >= s.d0::date and d.day < (s.d0 + interval '1 month')::date
                  and p.board and not p.board_hidden
                group by p.id having sum(d.steps) > 0
                order by sum(d.steps) desc limit 1) as w
        from generate_series(mo - interval '3 months', mo - interval '1 month', interval '1 month') as s(d0)
      ) x where w is not null), '[]'::jsonb)
  );
end $$;

-- ─── ٥. صدارة القروب (تبويب «الصدارة» جنب «قروبي») ───
-- p_period: day / week / month (بتوقيت الرياض، والأسبوع يبدأ الأحد)
create or replace function public.darbak_group_board(p_id uuid, p_secret text, p_code text, p_period text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  d0 date;
begin
  perform darbak_check(p_id, p_secret);
  if not exists (select 1 from darbak_members where group_code = p_code and member_id = p_id) then
    raise exception 'not_found';
  end if;
  d0 := case p_period
          when 'week'  then today - extract(dow from today)::int
          when 'month' then date_trunc('month', today)::date
          else today
        end;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'level', x.level, 'plus', x.plus,
                                        'streak', x.streak, 'steps', x.steps, 'rank', x.rnk)
                     order by x.rnk, x.name)
    from (
      select p.id, p.name, p.level, coalesce(p.plus, false) or p.plus_granted as plus, p.streak,
             coalesce(sum(d.steps), 0)::int as steps,
             rank() over (order by coalesce(sum(d.steps), 0) desc) as rnk
      from darbak_members m
      join darbak_profiles p on p.id = m.member_id
      left join darbak_daily d on d.member_id = p.id and d.day between d0 and today
      where m.group_code = p_code
      group by p.id
    ) x), '[]'::jsonb);
end $$;

revoke all on function public.darbak_unique_name(text, uuid) from public, anon, authenticated;
revoke all on function public.darbak_set_name(uuid, text, text) from public;
revoke all on function public.darbak_champions(uuid, text) from public;
revoke all on function public.darbak_group_board(uuid, text, text, text) from public;
grant execute on function public.darbak_set_name(uuid, text, text) to anon, authenticated;
grant execute on function public.darbak_champions(uuid, text) to anon, authenticated;
grant execute on function public.darbak_group_board(uuid, text, text, text) to anon, authenticated;
grant execute on function public.darbak_save_profile(uuid, text, text, text, int, date, int[], text, boolean, jsonb) to anon, authenticated;
