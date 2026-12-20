-- خطوتك — © 0xF8D
-- v20: عند التبليغ، لو اختار «شي ثاني» يقدر يكتب السبب، ويوصلك إشعار فوري بكل بلاغ.
-- شغّله مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run) بعد v12.sql.
-- تقدر تعيد تشغيله بدون مشاكل.

-- ١) خانة السبب المكتوب
alter table public.darbak_reports add column if not exists note text;

-- ٢) إشعار فوري للأدمن بكل بلاغ جديد (نفس آلية إشعار الاشتراكات)
create or replace function public.darbak_notify_new_report(p_reporter uuid, p_target uuid, p_reason text, p_note text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  rep   darbak_profiles;
  tgt   darbak_profiles;
  a_id  uuid;
  extra text := case when coalesce(btrim(p_note), '') <> '' then ': ' || left(btrim(p_note), 120) else '' end;
begin
  select * into rep from darbak_profiles where id = p_reporter;
  select * into tgt from darbak_profiles where id = p_target;
  for a_id in select member_id from darbak_admins loop
    perform darbak_push_to(
      a_id,
      'بلاغ جديد 🚩',
      coalesce(rep.name, 'عضو') || ' بلّغ على ' || coalesce(tgt.name, 'عضو') || ' — ' || coalesce(p_reason, '') || extra,
      'New report 🚩',
      coalesce(rep.name, 'A member') || ' reported ' || coalesce(tgt.name, 'a member') || ' — ' || coalesce(p_reason, '') || extra,
      null  -- كل بلاغ إشعار مستقل
    );
  end loop;
end $$;
revoke execute on function public.darbak_notify_new_report(uuid, uuid, text, text) from public, anon, authenticated;

-- ٣) نعيد تعريف دالة التبليغ لتقبل السبب المكتوب وترسل الإشعار
-- نحذف النسخة القديمة (٥ وسائط) عشان ما يصير تعارض
drop function if exists public.darbak_report(uuid, text, uuid, text, text);

create or replace function public.darbak_report(
  p_id uuid, p_secret text, p_target uuid, p_group text, p_reason text, p_note text default null)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  nt text := nullif(left(btrim(coalesce(p_note, '')), 200), '');
begin
  perform darbak_check(p_id, p_secret);
  if p_target = p_id then return; end if;
  if (select count(*) from darbak_reports where reporter = p_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'too_many';
  end if;
  insert into darbak_reports (reporter, target, group_code, reason, note)
  values (p_id, p_target, left(p_group, 8),
          left(coalesce(nullif(btrim(p_reason), ''), 'بدون سبب'), 200), nt);
  -- نبّه الأدمن (ما يوقف البلاغ لو فشل الإشعار)
  begin
    perform darbak_notify_new_report(p_id, p_target, p_reason, nt);
  exception when others then null;
  end;
end $$;
grant execute on function public.darbak_report(uuid, text, uuid, text, text, text) to anon, authenticated;

-- ٤) نضيف السبب المكتوب لبيانات لوحة الأدمن
create or replace function public.darbak_admin_extras(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  return jsonb_build_object(
    'reports', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'reason', r.reason, 'note', r.note, 'group', r.group_code,
        'created', extract(epoch from r.created_at)::bigint,
        'target', r.target, 'targetName', coalesce(t.name, '—'),
        'reporterName', coalesce(p.name, '—'),
        'count', (select count(*) from darbak_reports x where x.target = r.target and not x.resolved)
      ) order by r.created_at desc)
      from darbak_reports r
      left join darbak_profiles t on t.id = r.target
      left join darbak_profiles p on p.id = r.reporter
      where not r.resolved), '[]'::jsonb),
    'granted', coalesce((select jsonb_agg(id) from darbak_profiles where plus_granted), '[]'::jsonb),
    'hidden', coalesce((select jsonb_agg(id) from darbak_profiles where board_hidden), '[]'::jsonb),
    'plusOffer', (select plus_offer from darbak_config where id = 1),
    'plusOfferText', (select plus_offer_text from darbak_config where id = 1),
    'storeUrl', (select store_url from darbak_config where id = 1),
    'challenges', coalesce((select jsonb_object_agg(period_key, data) from darbak_challenge_overrides), '{}'::jsonb)
  );
end $$;
