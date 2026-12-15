-- خطوتك — سجل الأبطال: أبطال الشهور يرجعون ١٢ شهر بدل ٣
-- شغّله في Supabase بعد v10.sql. تقدر تعيد تشغيله بدون مشاكل.
--
-- أبطال الأيام (آخر ٧)، أبطال الأسابيع (آخر ٤)، أبطال الشهور (آخر ١٢).
-- ملاحظة: البطل ينحسب من أرقام الأيام المرفوعة فقط، والعميل الحين ما يرفع
-- أيام قبل تحميل البرنامج (يرفعها صفر)، فما حد يصير بطل ليوم ما كان فيه محمّل البرنامج.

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
        from generate_series(mo - interval '12 months', mo - interval '1 month', interval '1 month') as s(d0)
      ) x where w is not null), '[]'::jsonb)
  );
end $$;

revoke all on function public.darbak_champions(uuid, text) from public;
grant execute on function public.darbak_champions(uuid, text) to anon, authenticated;
