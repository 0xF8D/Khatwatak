-- خطوتك — © 0xF8D
-- v17: التحويل لاشتراك كل ٦ أشهر (com.f8d.steps.plus.6m) مع ٣ أيام تجربة مجانية.
-- شغّل هذا الملف مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run) بعد v16.sql.
-- تقدر تعيد تشغيله بدون مشاكل.
--
-- المنطق:
--   • التجربة المجانية (٣ أيام من أبل) تفتح الثيمات والسعرات والأرقام بس — في التطبيق.
--     التطبيق ما يرفع «بلس» للسيرفر وقت التجربة، فالقروب يبقى مقفول لين يصير دفع فعلي.
--   • القروب يتطلب «بلس» حقيقي (اشتراك مدفوع أو لايف تايم قديم أو هدية أدمن).
--   • اللي اشتروا «لمرة وحدة» قبل (لايف تايم) يبقون بلس للأبد.

-- ─── (1) إنشاء القروب: مدفوع فقط (نشيل سماح التجربة اللي كان في v14) ───
create or replace function public.darbak_create_group(p_id uuid, p_secret text, p_name text, p_private boolean default false)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  c text;
  b bytea;
  i int;
begin
  perform darbak_check(p_id, p_secret);
  -- لازم بلس فعلي (اشتراك/لايف تايم) أو هدية أدمن — التجربة المجانية ما تكفي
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

-- ─── (2) تسجيل الشراء (المسار السريع): نضيف منتج الاشتراك ───
create or replace function public.darbak_log_purchase(p_id uuid, p_secret text, p_tx text, p_product text, p_date double precision, p_env text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  v_new int;
begin
  perform darbak_check(p_id, p_secret);
  if p_product not in ('com.f8d.steps.plus', 'com.f8d.steps.plus.offer', 'com.f8d.steps.plus.6m', 'com.f8d.steps.plus.1y') then return; end if;
  insert into darbak_purchases (tx_id, member_id, product, purchased_at, env)
  values (left(p_tx, 64), p_id, p_product, coalesce(to_timestamp(p_date), now()), left(coalesce(p_env, ''), 20))
  on conflict (tx_id) do nothing;
  get diagnostics v_new = row_count;
  -- بلس يطلع في البروفايل مباشرة (التطبيق ما يرسل هذا إلا بعد دفع فعلي، مو وقت التجربة)
  update darbak_profiles set plus = true where id = p_id and plus is distinct from true;
  if v_new > 0 then
    perform darbak_notify_new_purchase(p_id, p_product, p_env);
  end if;
end $$;

-- ─── (3) إشعار الأدمن: نضيف مسمّى الاشتراك ───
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
  if not (select notify_purchases from darbak_config where id = 1) then return; end if;
  select * into buyer from darbak_profiles where id = p_member;
  if p_product = 'com.f8d.steps.plus.1y' then
    prod_ar := 'اشتراك سنة'; prod_en := '1-year';
  elsif p_product = 'com.f8d.steps.plus.6m' then
    prod_ar := 'اشتراك ٦ أشهر'; prod_en := '6-month';
  elsif p_product = 'com.f8d.steps.plus.offer' then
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
      null
    );
  end loop;
end $$;
revoke execute on function public.darbak_notify_new_purchase(uuid, text, text) from public, anon, authenticated;

-- ─── (4) نثبّت مشتري «لمرة وحدة» (اللايف تايم) دائمين للأبد ───
-- أي عضو عنده شراء لايف تايم حقيقي (مو تجريبي) نعطيه plus_granted عشان ما يتأثر أبداً
-- بأي منطق اشتراك مستقبلاً.
update darbak_profiles p set plus_granted = true
where p.plus_granted is distinct from true
  and exists (
    select 1 from darbak_purchases pu
    where pu.member_id = p.id
      and pu.product in ('com.f8d.steps.plus', 'com.f8d.steps.plus.offer')
      and coalesce(pu.env, '') not ilike 'sandbox%'
  );
