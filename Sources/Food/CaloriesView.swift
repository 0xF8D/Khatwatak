// خطوتك — © 0xF8D

import SwiftUI

enum FoodSection: String, CaseIterable, Identifiable {
    case today = "اليوم"
    case water = "مويتي"
    case recipes = "طبخاتي"
    case ingredients = "مكوناتي"
    case calculator = "حاسبتي"
    var id: String { rawValue }
}

struct CaloriesView: View {
    @EnvironmentObject var food: FoodStore
    @State var section: FoodSection = .today
    @State var editingIngredient: Ingredient?
    @State var editingRecipe: Recipe?
    @State var showQuickAdd = false
    @ObservedObject private var plus = PlusStore.shared
    @State private var showPlus = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenTitle(title: L("السعرات"))

                        Picker("", selection: $section) {
                            ForEach(FoodSection.allCases) { s in
                                Text(L(s.rawValue)).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)

                        if !plus.active && section != .water {
                            CaloriesLocked(openPlus: { showPlus = true }, openWater: { section = .water })
                        } else {
                        switch section {
                        case .today:
                            TodayFoodSection(section: $section, showQuickAdd: $showQuickAdd)
                        case .water:
                            WaterSection()
                        case .recipes:
                            RecipesSection(editingRecipe: $editingRecipe)
                        case .ingredients:
                            IngredientsSection(editingIngredient: $editingIngredient)
                        case .calculator:
                            CalculatorSection()
                        }
                        }
                    }
                    .padding(.horizontal, 18)
                    .screenWidth()
                    .padding(.bottom, 30)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("تم")) { hideKeyboard() }
                }
            }
        }
        .sheet(isPresented: $showPlus) {
            PlusOffer(feature: L("حاسبة السعرات"), icon: "fork.knife",
                      perk: L("سجّل أكلك وطبخاتك واحسب احتياجك اليومي")).appEnvironment()
        }
        .sheet(item: $editingIngredient) { ing in
            IngredientEditor(ingredient: ing)
                .appEnvironment()
        }
        .sheet(item: $editingRecipe) { r in
            RecipeEditor(recipe: r)
                .appEnvironment()
        }
        .sheet(isPresented: $showQuickAdd) {
            QuickAddSheet()
                .appEnvironment()
                .presentationDetents([.medium])
        }
    }
}

// MARK: - اليوم

struct TodayFoodSection: View {
    @EnvironmentObject var food: FoodStore
    @Binding var section: FoodSection
    @Binding var showQuickAdd: Bool
    /// الأكلات المحدّدة (نجمع ماكروزها؛ لو فاضي نعرض اليوم كامل)
    @State private var selected: Set<UUID> = []
    /// قائمة الطبخات مفتوحة ولا لا
    @State private var showRecipes = false

    var body: some View {
        let eaten = food.todayEaten
        let entries = food.todayLog
        let shown = selected.isEmpty ? entries : entries.filter { selected.contains($0.id) }
        let m = FoodStore.macros(of: shown)
        VStack(alignment: .leading, spacing: 16) {
            if let profile = food.profile {
                targetCard(profile: profile, eaten: eaten)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("احسب سعراتك أول"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("حط وزنك وطولك ونشاطك، ونطلع لك هدفك اليومي (تنشيف أو ثبات أو تضخيم)."))
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Button(L("افتح الحاسبة")) { section = .calculator }
                        .buttonStyle(NeonButtonStyle())
                }
                .padding(16)
                .glassCard()
            }

            // ماكروز: ثابتة دايم — ٠ لو ما فيه تسجيل، أو مجموع اليوم/المحدّد
            macroTiles(m: m)

            // سجل اليوم
            dayLog(entries: entries)

            // أكلت من طبخاتي — تنفتح داخل البطاقة
            if !food.recipes.isEmpty {
                recipesSection
            }

            // سعرات مو مسجلة (يدوي) — آخر شي
            Button {
                showQuickAdd = true
            } label: {
                Label(L("سعرات مو مسجلة"), systemImage: "plus")
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.orange, Palette.pink]))
        }
    }

    // MARK: - ماكروز ٤ مربعات

    private func macroTiles(m: (kcal: Double, p: Double, c: Double, f: Double)) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(selected.isEmpty ? L("ماكروز اليوم") : L("المحدّد · %1$@", "\(Fmt.num(Double(selected.count)))"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                if !selected.isEmpty {
                    Button { withAnimation { selected.removeAll() } } label: {
                        Text(L("ألغِ التحديد"))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                    }
                    .buttonStyle(.plain)
                }
            }
            // السعرات — مستطيل عريض فوق
            calorieTile(Fmt.num(m.kcal))
            // تحتها ٣ مستطيلات
            HStack(spacing: 8) {
                macroTile(L("بروتين"), Fmt.num(m.p), Palette.cyan, "bolt.fill")
                macroTile(L("كارب"), Fmt.num(m.c), Palette.violet, "leaf.fill")
                macroTile(L("دهون"), Fmt.num(m.f), Palette.gold, "drop.fill")
            }
        }
    }

    private func calorieTile(_ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Palette.orange)
            Text(L("سعرة"))
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
            Spacer()
            Text(value)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .glassCard(radius: 16, tint: Palette.orange)
    }

    private func macroTile(_ label: String, _ value: String, _ color: Color, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(radius: 14, tint: color)
    }

    // MARK: - قائمة الطبخات المنسدلة

    private var recipesSection: some View {
        VStack(spacing: 0) {
            // الرأس: يفتح/يقفل القائمة
            Button {
                Haptics.tap()
                withAnimation(.easeInOut(duration: 0.25)) { showRecipes.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "fork.knife")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Palette.orange)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("أكلت من طبخاتي"))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(L("اختر طبخة وتنضاف للسجل"))
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text2)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.text2)
                        .rotationEffect(.degrees(showRecipes ? 180 : 0))
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // القائمة: صفوف متناسقة داخل نفس البطاقة
            if showRecipes {
                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 1)
                    .padding(.horizontal, 14)
                VStack(spacing: 8) {
                    ForEach(food.recipes) { r in
                        Button {
                            Haptics.tap()
                            food.logMeal(r)
                            withAnimation(.easeInOut(duration: 0.25)) { showRecipes = false }
                        } label: {
                            HStack(spacing: 11) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Palette.orange.opacity(0.15))
                                    Image(systemName: "fork.knife")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Palette.orange)
                                }
                                .frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.name)
                                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(L("%1$@ سعرة", "\(Fmt.num(food.perMeal(r)))"))
                                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Palette.orange)
                                }
                                Spacer(minLength: 6)
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(Palette.orange)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 12)
            }
        }
        .glassCard(radius: 14, tint: Palette.orange)
    }

    // MARK: - سجل اليوم (قابل للتحديد)

    private func dayLog(entries: [FoodLogEntry]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L("سجل اليوم"))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                if !entries.isEmpty {
                    Text(L("اضغط أكلة تشوف الماكروز حقها"))
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }
            }
            .padding(.bottom, 10)
            if entries.isEmpty {
                Text(L("ما سجلت شي اليوم."))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text3)
            } else {
                ForEach(entries) { e in
                    let isSel = selected.contains(e.id)
                    HStack {
                        Image(systemName: isSel ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 17))
                            .foregroundStyle(isSel ? Palette.cyan : Palette.text3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name.isEmpty ? L("سعرات") : e.name)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(Fmt.time(e.date))
                                .font(.system(size: 11, design: .rounded))
                                .foregroundStyle(Palette.text3)
                        }
                        Spacer()
                        Text(L("%1$@ سعرة", "\(Fmt.num(e.kcal))"))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.orange)
                        Button {
                            food.deleteLog(e)
                            selected.remove(e.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Palette.text3)
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 6)
                    }
                    .padding(.vertical, 9)
                    .padding(.horizontal, 6)
                    .background(isSel ? Palette.cyan.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Haptics.tap()
                        withAnimation(.easeOut(duration: 0.15)) {
                            if isSel { selected.remove(e.id) } else { selected.insert(e.id) }
                        }
                    }
                    Divider().overlay(Color.white.opacity(0.08))
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private func targetCard(profile: Profile, eaten: Double) -> some View {
        let target = profile.target
        let remaining = target - eaten
        let p = min(eaten / max(target, 1), 1)
        let over = remaining < 0
        return VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("هدفك اليومي · %1$@", "\(profile.plan.shortTitle)"))
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Text(L("%1$@ سعرة", "\(Fmt.num(target))"))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(over ? L("زيادة") : L("باقي لك"))
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Text(Fmt.num(abs(remaining)))
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(over ? Palette.pink : Palette.green)
                        .shadow(color: (over ? Palette.pink : Palette.green).opacity(0.6), radius: 8)
                        .contentTransition(.numericText())
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: over ? [Palette.orange, Palette.pink] : [Palette.green, Palette.cyan],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(g.size.width * p, 6))
                }
            }
            .frame(height: 12)
            HStack {
                Text(L("أكلت %1$@", "\(Fmt.num(eaten))"))
                Spacer()
                Text("\(Fmt.num(p * 100))٪")
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(Palette.text2)
        }
        .padding(16)
        .glassCard(tint: over ? Palette.pink : Palette.green)
    }
}

// MARK: - طبخاتي

struct RecipesSection: View {
    @EnvironmentObject var food: FoodStore
    @Binding var editingRecipe: Recipe?
    @State var toDelete: Recipe?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                editingRecipe = Recipe(name: "", kind: .single, days: 1, meals: 1, items: [])
            } label: {
                Label(L("طبخة جديدة"), systemImage: "plus")
            }
            .buttonStyle(NeonButtonStyle())

            if food.recipes.isEmpty {
                emptyHint(L("سو طبخة وحط مكوناتها بالكمية، ونحسب لك السعرات. لو طبخت كمية لأكثر من يوم اختر «مجموعة» ونقسمها لك على الأيام والوجبات."))
            }

            ForEach(food.recipes) { r in
                recipeCard(r)
            }
        }
        .confirmationDialog(L("تحذف الطبخة؟"), isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible) {
            Button(L("حذف"), role: .destructive) {
                if let r = toDelete { food.delete(r) }
                toDelete = nil
            }
            Button(L("إلغاء"), role: .cancel) { toDelete = nil }
        }
    }

    private func recipeCard(_ r: Recipe) -> some View {
        let total = food.total(r)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(r.name)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text(r.kind == .single ? L("وجبة") : L("مجموعة"))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(r.kind == .single ? Palette.cyan : Palette.violet)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((r.kind == .single ? Palette.cyan : Palette.violet).opacity(0.15), in: Capsule())
            }

            HStack(spacing: 10) {
                miniStat(L("المجموع"), Fmt.num(total), Palette.orange)
                if r.kind == .batch {
                    miniStat(L("الوجبة (%1$@)", "\(Fmt.num(r.meals))"), Fmt.num(food.perMeal(r)), Palette.green)
                    miniStat(L("اليوم (%1$@)", "\(Fmt.num(r.days))"), Fmt.num(food.perDay(r)), Palette.cyan)
                }
            }

            Text(r.items.map { "\($0.name) \(Num.string($0.amount)) \($0.unit.title)" }.joined(separator: " · "))
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(Palette.text3)
                .lineLimit(3)

            HStack(spacing: 8) {
                Button(L("أكلت وجبة")) {
                    Haptics.tap()
                    food.logMeal(r)
                }
                .buttonStyle(SoftButtonStyle(color: Palette.green))
                Button(L("تعديل")) { editingRecipe = r }
                    .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                Spacer()
                Button {
                    toDelete = r
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.pink))
            }
        }
        .padding(16)
        .glassCard()
    }

    private func miniStat(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Palette.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - مكوناتي

struct IngredientsSection: View {
    @EnvironmentObject var food: FoodStore
    @Binding var editingIngredient: Ingredient?
    @State var toDelete: Ingredient?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                editingIngredient = Ingredient(name: "", unit: .ml, refAmount: 100, refKcal: 0)
            } label: {
                Label(L("مكون جديد"), systemImage: "plus")
            }
            .buttonStyle(NeonButtonStyle())

            if food.ingredients.isEmpty {
                emptyHint(L("سجل المنتجات اللي تطبخ فيها مرة وحدة. مثال: كريمة طبخ — ١٠٠ مل = ٢٠٠ سعرة. بعدين لما تحطها في طبخة بـ ١٠ مل يحسبها لك ٢٠ سعرة."))
            }

            ForEach(food.ingredients) { ing in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ing.name)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(L("%1$@ %2$@ = %3$@ سعرة", "\(Num.string(ing.refAmount))", "\(ing.unit.title)", "\(Fmt.num(ing.refKcal))"))
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(Palette.orange)
                        if ing.hasMacros {
                            Text(L("بروتين %1$@ · كارب %2$@ · دهون %3$@ جم",
                                   Num.string(ing.refProtein ?? 0), Num.string(ing.refCarbs ?? 0), Num.string(ing.refFat ?? 0)))
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Palette.text2)
                        }
                    }
                    Spacer()
                    Button {
                        editingIngredient = ing
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                    Button {
                        toDelete = ing
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.pink))
                }
                .padding(14)
                .glassCard(radius: 18)
            }
        }
        .confirmationDialog(L("تحذف المكون؟"), isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible) {
            Button(L("حذف"), role: .destructive) {
                if let i = toDelete { food.delete(i) }
                toDelete = nil
            }
            Button(L("إلغاء"), role: .cancel) { toDelete = nil }
        } message: {
            Text(L("الطبخات اللي فيها هذا المكون بتحتفظ بسعراته القديمة."))
        }
    }
}

// MARK: - حاسبتي

struct CalculatorSection: View {
    @EnvironmentObject var food: FoodStore
    @State var weight = ""
    @State var height = ""
    @State var age = ""
    @State var male = true
    @State var activity: ActivityLevel = .moderate
    @State var plan: Plan = .maintain
    @State var loaded = false
    @State var saved = false

    private var current: Profile? {
        guard let w = Num.parse(weight), let h = Num.parse(height), let a = Num.parse(age),
              w >= 25, w <= 350, h >= 100, h <= 250, a >= 10, a <= 100 else { return nil }
        return Profile(weight: w, height: h, age: Int(a), male: male, activity: activity, plan: plan)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    InputField(title: L("الوزن"), text: $weight, placeholder: "75", keyboard: .decimalPad, suffix: L("كجم"))
                    InputField(title: L("الطول"), text: $height, placeholder: "172", keyboard: .numberPad, suffix: L("سم"))
                }
                HStack(alignment: .bottom, spacing: 12) {
                    InputField(title: L("العمر"), text: $age, placeholder: "25", keyboard: .numberPad, suffix: L("سنة"))
                    Picker("", selection: $male) {
                        Text(L("ذكر")).tag(true)
                        Text(L("أنثى")).tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 8)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L("نشاطك"))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Picker("", selection: $activity) {
                        ForEach(ActivityLevel.allCases) { a in
                            Text(a.title).tag(a)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 4)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Text(L("لا تحسب المشي اليومي رياضة. لو دوامك مكتبي وتتمرن ٣ أيام، اختر «خفيف»."))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.text3)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(L("هدفك"))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Picker("", selection: $plan) {
                        ForEach(Plan.allCases) { p in
                            Text(p.title).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding(16)
            .glassCard()

            if let p = current {
                VStack(spacing: 12) {
                    resultRow(L("سعرات الثبات"), p.tdee, Palette.cyan)
                    Divider().overlay(Color.white.opacity(0.1))
                    HStack {
                        Text(L("هدفك اليومي (%1$@)", "\(p.plan.shortTitle)"))
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(L("%1$@ سعرة", "\(Fmt.num(p.target))"))
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(Palette.green)
                            .shadow(color: Palette.green.opacity(0.6), radius: 8)
                    }
                }
                .padding(16)
                .glassCard(tint: Palette.green)

                Button(saved ? L("انحفظ ✓") : L("احفظه كهدفي")) {
                    food.profile = p
                    saved = true
                    Haptics.tap()
                    hideKeyboard()
                }
                .buttonStyle(NeonButtonStyle(colors: [Palette.green, Palette.cyan]))
            } else {
                emptyHint(L("اكتب وزنك وطولك وعمرك عشان نحسب لك."))
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let p = food.profile {
                weight = Num.string(p.weight)
                height = Num.string(p.height)
                age = String(p.age)
                male = p.male
                activity = p.activity
                plan = p.plan
            }
        }
        .onChange(of: current) { _ in saved = false }
    }

    private func resultRow(_ title: String, _ value: Double, _ color: Color) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14, design: .rounded))
                .foregroundStyle(Palette.text2)
            Spacer()
            Text(L("%1$@ سعرة", "\(Fmt.num(value))"))
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(color)
        }
    }
}

func emptyHint(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 13, design: .rounded))
        .foregroundStyle(Palette.text2)
        .multilineTextAlignment(.leading)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 18)
}


/// السعرات لمشتركين بلس: المجاني يشوف وش فيها، والمويه تبقى مجانية
struct CaloriesLocked: View {
    let openPlus: () -> Void
    let openWater: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Palette.gold.opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: 80))
                    .frame(width: 150, height: 150)
                Image(systemName: "fork.knife.circle.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Palette.goldLight, Palette.gold], startPoint: .top, endPoint: .bottom))
            }
            .padding(.top, 10)
            Text(L("حاسبة السعرات مع بلس 👑"))
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 12) {
                row("list.bullet.clipboard.fill", L("سجل أكلك اليومي وشوف كم أكلت وكم حرقت"))
                row("frying.pan.fill", L("طبخاتك ومكوناتها، وتنحسب سعراتها لحالها"))
                row("function", L("حاسبة احتياجك اليومي حسب وزنك وطولك ونشاطك"))
            }
            .padding(16)
            .glassCard(tint: Palette.gold)

            Button(action: openPlus) {
                Label(L("اشترك في بلس"), systemImage: "crown.fill")
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.goldLight, Palette.goldDeep]))

            Button(action: openWater) {
                Label(L("سجل المويه مجاني 💧"), systemImage: "drop.fill")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.cyan)
            }
            .buttonStyle(.plain)
        }
    }

    private func row(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Palette.gold)
                .frame(width: 22)
            Text(text)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
