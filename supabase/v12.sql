-- خطوتك — © 0xF8D
-- v12: إشعار للأدمن أول ما أحد يشترك بلس + أسماء المشتركين في لوحة «أرباحي».
-- شغّل هذا الملف مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run) بعد v9.sql.
-- تقدر تعيد تشغيله بدون مشاكل.

-- زر تشغيل/إطفاء إشعارات الاشتراكات (افتراضي: شغّال). لو التطبيق اشتهر وكثرت
-- الاشتراكات تقدر تطفيه من اللوحة وقتها عشان ما تزعجك.
alter table public.darbak_config add column if not exists notify_purchases boolean not null default true;

-- ─── إشعار اشتراك جديد للأدمن ───
-- يرسل إشعار فوري (APNs) لكل أدمن مسجّل جواله، أول ما ينضاف اشتراك جديد فعلاً.
-- التجريبي (sandbox / TestFlight) ينوصل بعد بس معلّم «تجريبي» عشان تعرف إنه اختبار.
create or replace function public.darbak_notify_new_purchase(p_member uuid, p_product text, p_env text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  buyer   darbak_profiles;
  a_id    uuid;
  prod_ar text;
  prod_en text;
  is_sb   boolean := coalesce(p_env, '') ilike 'sandbox%';
  tag_ar  text := case when is_sb then ' (تجريبي)' else '' end;
  tag_en  text := case when is_sb then ' (sandbox)' else '' end;
begin
  -- لو مطفّي من اللوحة ما نرسل شي
  if not (select notify_purchases from darbak_config where id = 1) then return; end if;
  select * into buyer from darbak_profiles where id = p_member;
  if p_product = 'com.f8d.steps.plus.offer' then
    prod_ar := 'العرض'; prod_en := 'the offer';
  else
    prod_ar := 'العادي'; prod_en := 'regular';
  end if;

  for a_id in select member_id from darbak_admins loop
    perform darbak_push_to(
      a_id,
      'اشتراك بلس جديد 🎉' || tag_ar,
      coalesce(buyer.emoji, '🦁') || ' ' || coalesce(buyer.name, 'عضو') || ' اشترك في بلس ' || prod_ar,
      'New Plus subscriber 🎉' || tag_en,
      coalesce(buyer.emoji, '🦁') || ' ' || coalesce(buyer.name, 'A member') || ' subscribed to Plus (' || prod_en || ')',
      null  -- بدون دمج: كل اشتراك إشعار مستقل
    );
  end loop;
end $$;
revoke execute on function public.darbak_notify_new_purchase(uuid, text, text) from public, anon, authenticated;

-- نربط الإشعار بالمسارين اللي يسجّلون الاشتراك. نرسل الإشعار مرة وحدة بس:
-- أول من يدخل الصف (row_count = 1) هو اللي ينبّه؛ المحاولة الثانية بنفس العملية تنتجاهل.

-- (1) المسار الموثّق: دالة verify-plus (service_role)
create or replace function public.darbak_plus_verified(p_member uuid, p_tx text, p_product text, p_date double precision, p_env text, p_active boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  v_new int;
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
  get diagnostics v_new = row_count;
  if v_new > 0 and coalesce(p_active, true) then
    perform darbak_notify_new_purchase(p_member, p_product, p_env);
  end if;
end $$;
revoke execute on function public.darbak_plus_verified(uuid, text, text, double precision, text, boolean) from public, anon, authenticated;
grant execute on function public.darbak_plus_verified(uuid, text, text, double precision, text, boolean) to service_role;

-- (2) المسار السريع: التطبيق يسجّل الشراء مباشرة بعد نجاحه في StoreKit
create or replace function public.darbak_log_purchase(p_id uuid, p_secret text, p_tx text, p_product text, p_date double precision, p_env text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  v_new int;
begin
  perform darbak_check(p_id, p_secret);
  if p_product not in ('com.f8d.steps.plus', 'com.f8d.steps.plus.offer') then return; end if;
  insert into darbak_purchases (tx_id, member_id, product, purchased_at, env)
  values (left(p_tx, 64), p_id, p_product, coalesce(to_timestamp(p_date), now()), left(coalesce(p_env, ''), 20))
  on conflict (tx_id) do nothing;
  get diagnostics v_new = row_count;
  if v_new > 0 then
    perform darbak_notify_new_purchase(p_id, p_product, p_env);
  end if;
end $$;

-- ─── أسماء المشتركين في لوحة «أرباحي» ───
-- نضيف للمشتريات: وقت الشراء واسم العضو وإيموجيه، عشان تطلع قائمة «المشتركين».
-- (إعادة تعريف darbak_admin_more بالكامل — نفس v9 بس المشتريات صارت أغنى.)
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
        'day', to_char((pu.purchased_at at time zone 'Asia/Riyadh')::date, 'YYYY-MM-DD'),
        'product', pu.product,
        'sandbox', pu.env ilike 'sandbox%',
        'at', extract(epoch from pu.purchased_at)::bigint,
        'name', coalesce(pr.name, '—'),
        'emoji', coalesce(pr.emoji, '🦁'))
        order by pu.purchased_at desc)
      from (select * from darbak_purchases order by purchased_at desc limit 300) pu
      left join darbak_profiles pr on pr.id = pu.member_id), '[]'::jsonb),
    'money', (select jsonb_build_object('regular', price_regular, 'offer', price_offer, 'vat', vat_pct, 'fee', fee_pct,
                                        'plusStrict', plus_strict, 'notifyPurchases', notify_purchases,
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

-- ─── زر إشعارات الاشتراكات (للأدمن) ───
create or replace function public.darbak_admin_set_notify_purchases(p_id uuid, p_secret text, p_on boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  update darbak_config set notify_purchases = coalesce(p_on, true), updated_at = now() where id = 1;
end $$;
