-- خطوتك — © 0xF8D
-- v22: متابعة التجارب المجانية في لوحة الأدمن.
-- تشوف كم واحد بدأ تجربة، كم تحوّل مشترك مدفوع، وكم ما كمّل — مؤشّر الاهتمام.
-- شغّله مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run) بعد v14.sql.
-- تقدر تعيد تشغيله بدون مشاكل.
--
-- الحالات:
--   active    = لسه داخل الـ٣ أيام وما صار مدفوع (يجرّب الحين)
--   converted = بدأ تجربة وصار مشترك مدفوع (تحوّل ✓)
--   expired   = عدّت الـ٣ أيام وما اشترك (ما كمّل)

create or replace function public.darbak_admin_trials(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  return jsonb_build_object(
    'total',     (select count(*) from darbak_profiles where trial_at is not null),
    'active',    (select count(*) from darbak_profiles
                   where trial_at is not null and trial_at > now() - interval '3 days' and not plus),
    'converted', (select count(*) from darbak_profiles where trial_at is not null and plus),
    'expired',   (select count(*) from darbak_profiles
                   where trial_at is not null and trial_at <= now() - interval '3 days' and not plus),
    'list', coalesce((
      select jsonb_agg(jsonb_build_object(
        'name',  coalesce(p.name, '—'),
        'emoji', coalesce(p.emoji, '🦁'),
        'at',    extract(epoch from p.trial_at)::bigint,
        'status', case when p.plus then 'converted'
                       when p.trial_at > now() - interval '3 days' then 'active'
                       else 'expired' end)
        order by p.trial_at desc)
      from (select * from darbak_profiles where trial_at is not null order by trial_at desc limit 200) p
    ), '[]'::jsonb)
  );
end $$;
