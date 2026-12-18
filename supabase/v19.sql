-- خطوتك — © 0xF8D
-- v19: بحث عن المنتجات بالاسم (عربي أو إنجليزي) في قاعدتنا الموافق عليها.
-- شغّله مرة وحدة في Supabase (SQL Editor ← New query ← الصق ← Run) بعد v15.sql.
-- تقدر تعيد تشغيله بدون مشاكل.
--
-- الفكرة: المستخدم يكتب «مكرونة» أو «حليب» فنرجع له كل المنتجات الموافق عليها
-- اللي اسمها يحتوي النص. البحث غير حساس لحالة الأحرف، وبحد أقصى ٢٥ نتيجة.

-- فهرس يسرّع البحث بالاسم (trigram) — لو الامتداد مو مفعّل نتجاهله بهدوء
do $$
begin
  create extension if not exists pg_trgm with schema extensions;
  create index if not exists darbak_products_name_trgm
    on public.darbak_products using gin (name extensions.gin_trgm_ops) where approved;
exception when others then
  -- لو ما نقدر نسوي الامتداد/الفهرس، البحث يشتغل بدونه (أبطأ شوي بس يشتغل)
  null;
end $$;

create or replace function public.darbak_product_search(p_q text)
returns jsonb language plpgsql security definer set search_path = public, extensions stable as $$
declare
  q text := btrim(coalesce(p_q, ''));
  r jsonb;
begin
  -- نحتاج حرفين على الأقل عشان ما نرجّع القاعدة كلها
  if length(q) < 2 then return '[]'::jsonb; end if;
  select coalesce(jsonb_agg(j order by nm), '[]'::jsonb) into r
  from (
    select name as nm,
           jsonb_build_object(
             'barcode', barcode, 'name', name, 'unit', unit, 'kcal', kcal,
             'protein', protein, 'carbs', carbs, 'fat', fat) as j
    from darbak_products
    where approved and name ilike '%' || q || '%'
    order by name
    limit 25
  ) s;
  return r;
end $$;
grant execute on function public.darbak_product_search(text) to anon, authenticated;
