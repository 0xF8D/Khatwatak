-- خطوتك — v25
-- (١) القروبات: بدون حد لعدد الأعضاء + أقصى قروبين للمنشئ.
-- (٢) فئتي: صدارة وأبطال بالفئات (كل واحد مع رتبته) — دوال جديدة، إضافية، ما تكسر النسخة الحالية.
-- شغّله بعد groups.sql و v16.sql و v24.sql. آمن تشغّله قبل قبول ٦.٧.

-- ───────────────────────── (١) القروبات ─────────────────────────

-- إنشاء قروب: أقصى قروبين (كان ٣)
create or replace function public.darbak_create_group(p_id uuid, p_secret text, p_name text, p_private boolean default false)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  c text;
  b bytea;
  i int;
begin
  perform darbak_check(p_id, p_secret);
  if not exists (select 1 from darbak_profiles where id = p_id and plus) then
    raise exception 'plus_required';
  end if;
  if (select count(*) from darbak_groups where owner_id = p_id) >= 2 then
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

-- الدخول: بدون حد لعدد الأعضاء (شِلنا تحقق الـ ٥٠)
create or replace function public.darbak_join_group(p_id uuid, p_secret text, p_code text)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  g darbak_groups;
begin
  perform darbak_check(p_id, p_secret);
  select * into g from darbak_groups where code = upper(btrim(coalesce(p_code, '')));
  if not found then raise exception 'not_found'; end if;
  if exists (select 1 from darbak_bans where group_code = g.code and member_id = p_id) then
    raise exception 'banned';
  end if;
  if exists (select 1 from darbak_members where group_code = g.code and member_id = p_id) then
    return g.name;
  end if;
  -- الخاص: نسجل طلب ونرجع «pending|اسم القروب»
  if g.is_private then
    insert into darbak_requests (group_code, member_id) values (g.code, p_id) on conflict do nothing;
    return 'pending|' || g.name;
  end if;
  insert into darbak_members (group_code, member_id) values (g.code, p_id) on conflict do nothing;
  return g.name;
end $$;

-- قبول طلب: بدون حد لعدد الأعضاء (شِلنا تحقق الـ ٥٠)
create or replace function public.darbak_respond_request(p_id uuid, p_secret text, p_code text, p_member uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_check(p_id, p_secret);
  perform darbak_require_manager(p_code, p_id);
  if not exists (select 1 from darbak_requests where group_code = p_code and member_id = p_member) then
    raise exception 'not_found';
  end if;
  delete from darbak_requests where group_code = p_code and member_id = p_member;
  if p_accept then
    insert into darbak_members (group_code, member_id) values (p_code, p_member) on conflict do nothing;
  end if;
end $$;

-- ───────────────────────── (٢) فئتي ─────────────────────────
-- الرتب حسب المستوى: برونزي ١-٩، فضي ١٠-٢٤، ذهبي ٢٥-٤٤، ياقوتي ٤٥-٦٤،
-- ملكي ٦٥-٨٤، الماسي ٨٥-١٠٠، أسطوري ١٠١+ (نفس حدود التطبيق بالضبط).

-- صدارة فئتي: نفس darbak_leaderboard بس محصورة بناس في رتبتك
create or replace function public.darbak_leaderboard_tier(p_id uuid, p_secret text, p_period text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  d0 date;
  lv int;
  lo int;
  hi int;
  result jsonb;
begin
  perform darbak_check(p_id, p_secret);
  select coalesce(level, 1) into lv from darbak_profiles where id = p_id;
  lv := coalesce(lv, 1);
  lo := case when lv<=9 then 1 when lv<=24 then 10 when lv<=44 then 25 when lv<=64 then 45 when lv<=84 then 65 when lv<=100 then 85 else 101 end;
  hi := case when lv<=9 then 9 when lv<=24 then 24 when lv<=44 then 44 when lv<=64 then 64 when lv<=84 then 84 when lv<=100 then 100 else 2147483647 end;
  d0 := case p_period
          when 'week'  then today - extract(dow from today)::int
          when 'month' then date_trunc('month', today)::date
          else today
        end;
  with t as (
    select p.id, p.name, p.emoji, p.level, (coalesce(p.plus, false) or p.plus_granted) as plus, p.streak,
           sum(d.steps)::int as steps
    from darbak_profiles p
    join darbak_daily d on d.member_id = p.id and d.day between d0 and today
    where p.board and not p.board_hidden and p.level between lo and hi
    group by p.id
    having sum(d.steps) > 0
  ), r as (
    select t.*, rank() over (order by t.steps desc) as rnk from t
  )
  select jsonb_build_object(
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'emoji', x.emoji, 'level', x.level,
                                          'plus', x.plus, 'streak', x.streak, 'steps', x.steps, 'rank', x.rnk)
                       order by x.rnk, x.name)
      from (select * from r order by rnk limit 100) x), '[]'::jsonb),
    'me', (select jsonb_build_object('rank', r.rnk, 'steps', r.steps) from r where r.id = p_id),
    'total', (select count(*) from r),
    'on', (select board from darbak_profiles where id = p_id)
  ) into result;
  return result;
end $$;

-- أبطال فئتي: نفس darbak_champions بس أبطال رتبتك فقط
create or replace function public.darbak_champions_tier(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  wk date := today - extract(dow from today)::int;
  mo date := date_trunc('month', today)::date;
  lv int;
  lo int;
  hi int;
begin
  perform darbak_check(p_id, p_secret);
  select coalesce(level, 1) into lv from darbak_profiles where id = p_id;
  lv := coalesce(lv, 1);
  lo := case when lv<=9 then 1 when lv<=24 then 10 when lv<=44 then 25 when lv<=64 then 45 when lv<=84 then 65 when lv<=100 then 85 else 101 end;
  hi := case when lv<=9 then 9 when lv<=24 then 24 when lv<=44 then 44 when lv<=64 then 64 when lv<=84 then 84 when lv<=100 then 100 else 2147483647 end;
  return jsonb_build_object(
    'days', coalesce((
      select jsonb_agg(w order by w->>'from' desc) from (
        select (select jsonb_build_object('from', to_char(s.d0, 'YYYY-MM-DD'), 'id', p.id, 'name', p.name,
                                          'plus', coalesce(p.plus, false) or p.plus_granted, 'steps', sum(d.steps)::int)
                from darbak_daily d join darbak_profiles p on p.id = d.member_id
                where d.day = s.d0 and p.board and not p.board_hidden and p.level between lo and hi
                group by p.id having sum(d.steps) > 0
                order by sum(d.steps) desc limit 1) as w
        from generate_series(today - 7, today - 1, interval '1 day') as s(d0)
      ) x where w is not null), '[]'::jsonb),
    'weeks', coalesce((
      select jsonb_agg(w order by w->>'from' desc) from (
        select (select jsonb_build_object('from', to_char(s.d0, 'YYYY-MM-DD'), 'id', p.id, 'name', p.name,
                                          'plus', coalesce(p.plus, false) or p.plus_granted, 'steps', sum(d.steps)::int)
                from darbak_daily d join darbak_profiles p on p.id = d.member_id
                where d.day between s.d0::date and s.d0::date + 6 and p.board and not p.board_hidden and p.level between lo and hi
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
                  and p.board and not p.board_hidden and p.level between lo and hi
                group by p.id having sum(d.steps) > 0
                order by sum(d.steps) desc limit 1) as w
        from generate_series(mo - interval '12 months', mo - interval '1 month', interval '1 month') as s(d0)
      ) x where w is not null), '[]'::jsonb)
  );
end $$;

revoke all on function public.darbak_leaderboard_tier(uuid, text, text) from public;
revoke all on function public.darbak_champions_tier(uuid, text) from public;
grant execute on function public.darbak_leaderboard_tier(uuid, text, text) to anon, authenticated;
grant execute on function public.darbak_champions_tier(uuid, text) to anon, authenticated;
