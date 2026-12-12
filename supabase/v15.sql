-- خطوتك — قاعدة بيانات المنتجات (باركود) المشتركة
-- شغّله في Supabase بعد باقي الملفات. تقدر تعيد تشغيله بدون مشاكل.
--
-- الفكرة: أي مستخدم يسكان منتج ما نلقاه، يكتب أرقامه، ونحفظه عنده محليًا على طول،
-- وكمان نرسله للسيرفر «بانتظار الموافقة». الأدمن يوافق → يصير يطلع لكل الناس
-- أول ما يسكانون نفس الباركود. كذا القاعدة تكبر مع الوقت ومنتجات الخليج تتغطى.

create table if not exists public.darbak_products (
  barcode     text primary key,
  name        text not null,
  unit        text not null default 'g',        -- 'g' للمواد الصلبة، 'ml' للسوائل
  kcal        double precision not null,          -- لكل ١٠٠
  protein     double precision,
  carbs       double precision,
  fat         double precision,
  added_by    uuid,
  approved    boolean not null default false,
  created_at  timestamptz not null default now(),
  approved_at timestamptz
);
alter table public.darbak_products enable row level security;
revoke all on public.darbak_products from anon, authenticated;
create index if not exists darbak_products_pending on public.darbak_products (created_at) where not approved;

-- جلب منتج موافق عليه (متاح للكل — ما فيه بيانات خاصة)
create or replace function public.darbak_product_get(p_barcode text)
returns jsonb language sql security definer set search_path = public, extensions stable as $$
  select jsonb_build_object(
    'barcode', barcode, 'name', name, 'unit', unit, 'kcal', kcal,
    'protein', protein, 'carbs', carbs, 'fat', fat)
  from darbak_products
  where barcode = left(coalesce(p_barcode, ''), 32) and approved
  limit 1;
$$;
grant execute on function public.darbak_product_get(text) to anon, authenticated;

-- إرسال منتج «بانتظار الموافقة» (يتطلب حساب). لو المنتج موافق عليه نتجاهل.
-- لو مُرسل من قبل وما تمت الموافقة، نحدّث الأرقام.
create or replace function public.darbak_product_submit(
  p_id uuid, p_secret text, p_barcode text, p_name text, p_unit text,
  p_kcal double precision, p_protein double precision default null,
  p_carbs double precision default null, p_fat double precision default null)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  code text := left(btrim(coalesce(p_barcode, '')), 32);
  nm   text := left(btrim(coalesce(p_name, '')), 40);
begin
  perform darbak_check(p_id, p_secret);
  if code = '' or nm = '' or p_kcal is null or p_kcal <= 0 or p_kcal > 1000 then return; end if;
  insert into darbak_products (barcode, name, unit, kcal, protein, carbs, fat, added_by)
  values (code, nm, case when lower(coalesce(p_unit,'')) = 'ml' then 'ml' else 'g' end,
          round(p_kcal::numeric, 1), p_protein, p_carbs, p_fat, p_id)
  on conflict (barcode) do update
    set name = excluded.name, unit = excluded.unit, kcal = excluded.kcal,
        protein = excluded.protein, carbs = excluded.carbs, fat = excluded.fat
    where not darbak_products.approved;   -- ما نلمس المنتجات الموافق عليها
end $$;
grant execute on function public.darbak_product_submit(uuid, text, text, text, text, double precision, double precision, double precision, double precision) to anon, authenticated;

-- الأدمن: قائمة المنتجات المنتظرة الموافقة
create or replace function public.darbak_admin_products(p_id uuid, p_secret text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare r jsonb;
begin
  perform darbak_admin_check(p_id, p_secret);
  select coalesce(jsonb_agg(jsonb_build_object(
           'barcode', barcode, 'name', name, 'unit', unit, 'kcal', kcal,
           'protein', protein, 'carbs', carbs, 'fat', fat,
           'at', extract(epoch from created_at)::bigint) order by created_at), '[]'::jsonb)
    into r from darbak_products where not approved;
  return r;
end $$;
grant execute on function public.darbak_admin_products(uuid, text) to anon, authenticated;

-- الأدمن: يوافق (p_ok = true) أو يرفض ويحذف (p_ok = false)
create or replace function public.darbak_admin_product_review(p_id uuid, p_secret text, p_barcode text, p_ok boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  perform darbak_admin_check(p_id, p_secret);
  if p_ok then
    update darbak_products set approved = true, approved_at = now()
      where barcode = left(coalesce(p_barcode, ''), 32);
  else
    delete from darbak_products where barcode = left(coalesce(p_barcode, ''), 32) and not approved;
  end if;
end $$;
grant execute on function public.darbak_admin_product_review(uuid, text, text, boolean) to anon, authenticated;
