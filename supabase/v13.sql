-- خطوتك — © 0xF8D
-- v13: الاشتراك يعلّم «بلس» في جدول البروفايل مباشرة (مو بس في جدول المشتريات).
-- شغّل هذا الملف مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run) بعد v12.sql.
-- تقدر تعيد تشغيله بدون مشاكل.

-- المسار السريع: التطبيق يسجّل الشراء مباشرة بعد نجاحه في StoreKit.
-- الآن: نعلّم plus = true في البروفايل على طول عشان يطلع مشترك في جدول البروفايل
-- والفلتر واللوحة. التحقق (plus_verified) يبقى للمسار الموثّق (verify-plus) فقط،
-- لأنه هو المعتمد في «حماية بلس».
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
  -- بلس يطلع في البروفايل مباشرة
  update darbak_profiles set plus = true where id = p_id and plus is distinct from true;
  if v_new > 0 then
    perform darbak_notify_new_purchase(p_id, p_product, p_env);
  end if;
end $$;

-- ترحيل: أي عضو عنده عملية شراء مسجّلة من قبل، نعلّم بلس في بروفايله الآن.
update darbak_profiles p set plus = true
where p.plus is distinct from true
  and exists (select 1 from darbak_purchases pu where pu.member_id = p.id);
