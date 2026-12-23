-- خطوتك — © 0xF8D
-- v23: التجربة المجانية صارت ٧ أيام بدل ٣ (داخل التطبيق + قمع التجارب في اللوحة).
-- ملاحظة: مدة تجربة أبل الفعلية (Introductory Offer) تتغيّر من App Store Connect لكل اشتراك.
-- شغّله مرة وحدة في Supabase بعد v22.sql. يعاد تشغيله بدون مشاكل.

-- ١) التجربة الداخلية: نافذة ٧ أيام
create or replace function public.darbak_trial_active(p darbak_profiles)
returns boolean language sql stable as $$
  select p.trial_at is not null and p.trial_at > now() - interval '7 days';
$$;

-- ٢) قمع التجارب في اللوحة: نشطة = داخل ٧ أيام، منتهية = عدّت ٧ أيام
create or replace function public.darbak_admin_trials(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  return jsonb_build_object(
    'total',     (select count(*) from darbak_profiles where trial_at is not null),
    'active',    (select count(*) from darbak_profiles
                   where trial_at is not null and trial_at > now() - interval '7 days' and not plus),
    'converted', (select count(*) from darbak_profiles where trial_at is not null and plus),
    'expired',   (select count(*) from darbak_profiles
                   where trial_at is not null and trial_at <= now() - interval '7 days' and not plus),
    'list', coalesce((
      select jsonb_agg(jsonb_build_object(
        'name',  coalesce(p.name, '—'),
        'emoji', coalesce(p.emoji, '🦁'),
        'at',    extract(epoch from p.trial_at)::bigint,
        'status', case when p.plus then 'converted'
                       when p.trial_at > now() - interval '7 days' then 'active'
                       else 'expired' end)
        order by p.trial_at desc)
      from (select * from darbak_profiles where trial_at is not null order by trial_at desc limit 200) p
    ), '[]'::jsonb)
  );
end $$;
