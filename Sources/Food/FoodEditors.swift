// خطوتك — © 0xF8D

import SwiftUI

// MARK: - مكون جديد / تعديل

struct IngredientEditor: View {
    @EnvironmentObject var food: FoodStore
    @Environment(\.dismiss) var dismiss

    let original: Ingredient
    var onSaved: ((Ingredient) -> Void)? = nil

    @State var name: String
    @State var unit: FoodUnit
    @State var amountText: String
    @State var kcalText: String
    @State var proteinText: String
    @State var carbsText: String
    @State var fatText: String
    @State private var scanning = false
    @State private var searching = false
    @State private var looking = false
    @State private var scanHint: ScanHint?

    /// حالة نتيجة البحث عن الباركود
    enum ScanHint {
        case found, notFound, offline
        var tint: Color {
            switch self {
            case .found:            return Palette.green
            case .notFound, .offline: return Palette.orange
            }
        }
    }
    /// رقم الباركود اللي يكتبه المستخدم يدويًا (لو ما انقرأ بالكاميرا)
    @State private var manualBarcode = ""
    /// باركود آخر منتج صوّرناه (عشان نرسله لقاعدتنا لو المستخدم كتب أرقامه)
    @State private var scannedCode: String?
    /// المنتج طلع من قاعدتنا الموافق عليها؟ (لو كذا ما نرسله مرة ثانية)
    @State private var fromOurDB = false

    init(ingredient: Ingredient, onSaved: ((Ingredient) -> Void)? = nil) {
        original = ingredient
        self.onSaved = onSaved
        _name = State(initialValue: ingredient.name)
        _unit = State(initialValue: ingredient.unit)
        _amountText = State(initialValue: Num.string(ingredient.refAmount))
        _kcalText = State(initialValue: ingredient.refKcal > 0 ? Num.string(ingredient.refKcal) : "")
        _proteinText = State(initialValue: ingredient.refProtein.map(Num.string) ?? "")
        _carbsText = State(initialValue: ingredient.refCarbs.map(Num.string) ?? "")
        _fatText = State(initialValue: ingredient.refFat.map(Num.string) ?? "")
    }

    private func apply(_ f: ScannedFood) {
        if !f.name.isEmpty { name = f.name }
        unit = f.unit
        amountText = "100"
        kcalText = Num.string(f.kcal)
        proteinText = f.protein.map { Num.string(($0 * 10).rounded() / 10) } ?? ""
        carbsText = f.carbs.map { Num.string(($0 * 10).rounded() / 10) } ?? ""
        fatText = f.fat.map { Num.string(($0 * 10).rounded() / 10) } ?? ""
    }

    private func lookup(_ code: String) {
        looking = true
        scanHint = nil
        scannedCode = code
        manualBarcode = code   // السكان يعبّي الرقم في الخانة تلقائي
        fromOurDB = false
        Task {
            do {
                let r = try await FoodLookup.lookup(code)
                await MainActor.run {
                    apply(r.food)
                    fromOurDB = r.fromOurDB
                    looking = false
                    scanHint = .found
                }
            } catch FoodLookup.Failure.offline {
                await MainActor.run { looking = false; scanHint = .offline }
            } catch {
                await MainActor.run { looking = false; scanHint = .notFound }
            }
        }
    }

    /// اختار المستخدم منتج من نتائج البحث بالاسم
    private func pick(_ hit: FoodLookup.SearchHit) {
        apply(hit.food)
        fromOurDB = hit.fromOurDB
        scannedCode = hit.barcode
        manualBarcode = hit.barcode ?? ""
        scanHint = .found
    }

    private var isNew: Bool { food.ingredient(original.id) == nil }
    private var amount: Double? { Num.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }
    private var kcal: Double? { Num.parse(kcalText) }
    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && amount != nil && kcal != nil
    }

    // MARK: - كرت نتيجة البحث

    @ViewBuilder
    private func scanHintCard(_ hint: ScanHint) -> some View {
        switch hint {
        case .found:
            hintRow(icon: "checkmark.seal.fill", tint: Palette.green,
                    title: L("لقيناه ✓"), note: L("راجع الأرقام واحفظ"))
        case .offline:
            hintRow(icon: "wifi.slash", tint: Palette.orange,
                    title: L("ما فيه نت"), note: L("جرب مرة ثانية"))
        case .notFound:
            VStack(alignment: .leading, spacing: 10) {
                hintRow(icon: "square.and.pencil", tint: Palette.orange,
                        title: L("ما لقيناه — اكتبه من ملصق المنتج"),
                        note: L("الاسم والسعرات من الملصق واحفظ"))
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text(L("ينحفظ عندك، ويطلع لغيرك بعد المراجعة"))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Palette.green)
            }
        }
    }

    private func hintRow(icon: String, tint: Color, title: String, note: String?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                if let note {
                    Text(note)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 10) {
                            Button {
                                Haptics.tap()
                                scanning = true
                            } label: {
                                HStack(spacing: 8) {
                                    if looking {
                                        ProgressView().tint(.white)
                                    } else {
                                        Image(systemName: "barcode.viewfinder")
                                    }
                                    Text(L("باركود"))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                            .disabled(looking)

                            Button {
                                Haptics.tap()
                                searching = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                    Text(L("بحث بالاسم"))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(NeonButtonStyle(colors: [Palette.violet, Palette.pink]))
                        }
                        if let scanHint {
                            scanHintCard(scanHint)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .glassCard(radius: 14, tint: scanHint.tint)
                        }

                        // باركود يدوي: لو الكاميرا ما قرأت الرقم، يكتبه هنا
                        InputField(title: L("أو اكتب رقم الباركود يدويًا"), text: $manualBarcode,
                                   placeholder: "6281006...", keyboard: .numberPad)
                        if manualBarcode.filter(\.isNumber).count >= 6 {
                            Button {
                                hideKeyboard()
                                lookup(manualBarcode)
                            } label: {
                                HStack(spacing: 8) {
                                    if looking { ProgressView().tint(.white) }
                                    else { Image(systemName: "magnifyingglass") }
                                    Text(L("ابحث عن الرقم"))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                            .disabled(looking)
                        }

                        InputField(title: L("اسم المكون"), text: $name, placeholder: L("مثلا: كريمة طبخ"))

                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("الوحدة"))
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(Palette.text2)
                            Picker("", selection: $unit) {
                                ForEach(FoodUnit.allCases) { u in
                                    Text(u.title).tag(u)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        HStack(spacing: 12) {
                            InputField(title: L("الكمية"), text: $amountText, placeholder: "100",
                                       keyboard: .decimalPad, suffix: unit.title)
                            Text("=")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(Palette.text2)
                                .padding(.top, 22)
                            InputField(title: L("السعرات"), text: $kcalText, placeholder: "200",
                                       keyboard: .decimalPad, suffix: L("سعرة"))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("الماكروز لنفس الكمية (اختياري)"))
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(Palette.text2)
                            HStack(spacing: 10) {
                                InputField(title: L("بروتين"), text: $proteinText, placeholder: "0",
                                           keyboard: .decimalPad, suffix: L("جم"))
                                InputField(title: L("كارب"), text: $carbsText, placeholder: "0",
                                           keyboard: .decimalPad, suffix: L("جم"))
                                InputField(title: L("دهون"), text: $fatText, placeholder: "0",
                                           keyboard: .decimalPad, suffix: L("جم"))
                            }
                        }

                        if let a = amount, let k = kcal {
                            let perOne = k / a
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("كل ١ %1$@ = %2$@ سعرة", "\(unit.title)", "\(Fmt.dec(perOne))"))
                                Text(L("يعني ١٠ %1$@ = %2$@ سعرة", "\(unit.title)", "\(Fmt.num(perOne * 10))"))
                            }
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.orange)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(radius: 16, tint: Palette.orange)
                        }
                    }
                    .padding(18)
                    .screenWidth()
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .fullScreenCover(isPresented: $scanning) {
                BarcodeScannerSheet { code in lookup(code) }
            }
            .sheet(isPresented: $searching) {
                FoodSearchSheet { hit in pick(hit) }
            }
            .navigationTitle(isNew ? L("مكون جديد") : L("تعديل المكون"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("إلغاء")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("احفظ")) { save() }
                        .fontWeight(.bold)
                        .disabled(!valid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("تم")) { hideKeyboard() }
                }
            }
        }
    }

    private func save() {
        guard let a = amount, let k = kcal else { return }
        var ing = original
        ing.name = name.trimmingCharacters(in: .whitespaces)
        ing.unit = unit
        ing.refAmount = a
        ing.refKcal = k
        ing.refProtein = Num.parse(proteinText)
        ing.refCarbs = Num.parse(carbsText)
        ing.refFat = Num.parse(fatText)
        food.upsert(ing)
        // الباركود: اللي صوّرناه، أو اللي كتبه المستخدم يدويًا
        let code = scannedCode ?? (manualBarcode.filter(\.isNumber).count >= 6 ? manualBarcode : nil)
        // منتج فيه باركود وما كان موجود عندنا → نرسله لقاعدتنا (ينتظر موافقة الأدمن)
        if let code, !fromOurDB, unit != .piece, a > 0 {
            let per = 100.0 / a   // نحوّل الأرقام لكل ١٠٠
            let scanned = ScannedFood(
                name: ing.name, unit: unit, kcal: (k * per).rounded(),
                protein: ing.refProtein.map { ($0 * per * 10).rounded() / 10 },
                carbs: ing.refCarbs.map { ($0 * per * 10).rounded() / 10 },
                fat: ing.refFat.map { ($0 * per * 10).rounded() / 10 })
            FoodLookup.submit(scanned, code: code)
        }
        onSaved?(ing)
        dismiss()
    }
}

// MARK: - طبخة جديدة / تعديل

struct RecipeEditor: View {
    @EnvironmentObject var food: FoodStore
    @Environment(\.dismiss) var dismiss

    @State var recipe: Recipe
    @State var addingItem = false
    private let isNew: Bool

    init(recipe: Recipe) {
        _recipe = State(initialValue: recipe)
        isNew = recipe.name.isEmpty && recipe.items.isEmpty
    }

    private var valid: Bool {
        !recipe.name.trimmingCharacters(in: .whitespaces).isEmpty && !recipe.items.isEmpty
    }

    var body: some View {
        let total = food.total(recipe)

        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        InputField(title: L("اسم الطبخة"), text: $recipe.name, placeholder: L("مثلا: باستا بالكريمة"))

                        Picker("", selection: $recipe.kind) {
                            ForEach(RecipeKind.allCases) { k in
                                Text(k.title).tag(k)
                            }
                        }
                        .pickerStyle(.segmented)

                        if recipe.kind == .batch {
                            VStack(spacing: 12) {
                                Stepper(value: $recipe.days, in: 1...30) {
                                    stepperLabel(L("عدد الأيام"), recipe.days)
                                }
                                Divider().overlay(Color.white.opacity(0.08))
                                Stepper(value: $recipe.meals, in: 1...90) {
                                    stepperLabel(L("عدد الوجبات"), recipe.meals)
                                }
                            }
                            .padding(16)
                            .glassCard(tint: Palette.violet)
                        }

                        itemsCard

                        totalsCard(total)
                    }
                    .padding(18)
                    .screenWidth()
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(isNew ? L("طبخة جديدة") : L("تعديل الطبخة"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("إلغاء")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("احفظ")) { save() }
                        .fontWeight(.bold)
                        .disabled(!valid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("تم")) { hideKeyboard() }
                }
            }
        }
        .onChange(of: recipe.kind) { new in
            if new == .batch && recipe.meals == 1 && recipe.days == 1 {
                recipe.days = 3
                recipe.meals = 6
            }
        }
        .sheet(isPresented: $addingItem) {
            AddItemSheet { item in
                recipe.items.append(item)
            }
            .appEnvironment()
        }
    }

    private func stepperLabel(_ title: String, _ value: Int) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15, design: .rounded))
                .foregroundStyle(Palette.text2)
            Spacer()
            Text(Fmt.num(value))
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.trailing, 8)
        }
    }

    private var itemsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L("المكونات"))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    hideKeyboard()
                    addingItem = true
                } label: {
                    Label(L("ضيف مكون"), systemImage: "plus")
                }
                .buttonStyle(SoftButtonStyle(color: Palette.cyan))
            }
            .padding(.bottom, 10)

            if recipe.items.isEmpty {
                Text(L("ما فيه مكونات، اضغط «ضيف مكون»."))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Palette.text3)
            } else {
                ForEach(recipe.items) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("\(Num.string(item.amount)) \(item.unit.title)")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Palette.text2)
                        }
                        Spacer()
                        Text(L("%1$@ سعرة", "\(Fmt.num(food.kcal(of: item)))"))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.orange)
                        Button {
                            recipe.items.removeAll { $0.id == item.id }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Palette.text3)
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 6)
                    }
                    .padding(.vertical, 9)
                    Divider().overlay(Color.white.opacity(0.08))
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private func totalsCard(_ total: Double) -> some View {
        VStack(spacing: 12) {
            row(L("مجموع الطبخة"), total, Palette.orange, big: recipe.kind == .single)
            if recipe.kind == .batch {
                Divider().overlay(Color.white.opacity(0.1))
                row(L("الوجبة الوحدة (من %1$@)", "\(Fmt.num(recipe.meals))"), total / Double(max(recipe.meals, 1)), Palette.green, big: true)
                row(L("اليوم الواحد (من %1$@)", "\(Fmt.num(recipe.days))"), total / Double(max(recipe.days, 1)), Palette.cyan, big: false)
                let perDayMeals = Double(recipe.meals) / Double(max(recipe.days, 1))
                Text(L("يعني تقريبا %1$@ وجبة باليوم", "\(Fmt.dec(perDayMeals))"))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.text3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .glassCard(tint: Palette.orange)
    }

    private func row(_ title: String, _ value: Double, _ color: Color, big: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14, weight: big ? .bold : .regular, design: .rounded))
                .foregroundStyle(big ? Color.white : Palette.text2)
            Spacer()
            Text(L("%1$@ سعرة", "\(Fmt.num(value))"))
                .font(.system(size: big ? 24 : 17, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
        }
    }

    private func save() {
        recipe.name = recipe.name.trimmingCharacters(in: .whitespaces)
        if recipe.kind == .single {
            recipe.days = 1
            recipe.meals = 1
        }
        food.upsert(recipe)
        dismiss()
    }
}

// MARK: - إضافة مكون للطبخة

struct AddItemSheet: View {
    @EnvironmentObject var food: FoodStore
    @Environment(\.dismiss) var dismiss
    var onAdd: (RecipeItem) -> Void

    @State var search = ""
    @State var selectedID: UUID?
    @State var amountText = ""
    @State var newIngredient: Ingredient?

    private var selected: Ingredient? { selectedID.flatMap { food.ingredient($0) } }
    private var amount: Double? { Num.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }

    private var filtered: [Ingredient] {
        let q = search.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return food.ingredients }
        return food.ingredients.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let ing = selected {
                            amountCard(ing)
                        }

                        HStack(spacing: 10) {
                            InputField(title: L("دور"), text: $search, placeholder: L("اسم المكون"))
                            Button {
                                newIngredient = Ingredient(name: search, unit: .ml, refAmount: 100, refKcal: 0)
                            } label: {
                                Image(systemName: "plus")
                            }
                            .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                            .padding(.top, 22)
                        }

                        if food.ingredients.isEmpty {
                            emptyHint(L("ما عندك مكونات محفوظة. اضغط + وسجل أول مكون (مثلا كريمة طبخ ١٠٠ مل = ٢٠٠ سعرة)."))
                        }

                        ForEach(filtered) { ing in
                            Button {
                                Haptics.tap()
                                selectedID = ing.id
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(ing.name)
                                            .font(.system(size: 15, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                        Text(L("%1$@ %2$@ = %3$@ سعرة", "\(Num.string(ing.refAmount))", "\(ing.unit.title)", "\(Fmt.num(ing.refKcal))"))
                                            .font(.system(size: 12, design: .rounded))
                                            .foregroundStyle(Palette.text2)
                                    }
                                    Spacer()
                                    Image(systemName: selectedID == ing.id ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selectedID == ing.id ? Palette.green : Palette.text3)
                                        .font(.system(size: 20))
                                }
                                .padding(14)
                                .glassCard(radius: 16, tint: selectedID == ing.id ? Palette.green : Palette.blue)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                    .screenWidth()
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(L("ضيف مكون"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("إلغاء")) { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("تم")) { hideKeyboard() }
                }
            }
        }
        .sheet(item: $newIngredient) { ing in
            IngredientEditor(ingredient: ing) { saved in
                selectedID = saved.id
            }
            .appEnvironment()
        }
    }

    private func amountCard(_ ing: Ingredient) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ing.name)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            InputField(title: L("كم حطيت؟"), text: $amountText, placeholder: "10",
                       keyboard: .decimalPad, suffix: ing.unit.title)
            if let a = amount {
                Text(L("%1$@ %2$@ = %3$@ سعرة", "\(Num.string(a))", "\(ing.unit.title)", "\(Fmt.num(ing.kcal(for: a)))"))
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
            Button(L("ضيفه للطبخة")) {
                guard let a = amount else { return }
                onAdd(RecipeItem(ingredientID: ing.id, name: ing.name, unit: ing.unit,
                                 amount: a, kcalSnapshot: ing.kcal(for: a)))
                Haptics.tap()
                dismiss()
            }
            .buttonStyle(NeonButtonStyle(colors: [Palette.green, Palette.cyan]))
            .disabled(amount == nil)
            .opacity(amount == nil ? 0.5 : 1)
        }
        .padding(16)
        .glassCard(tint: Palette.green)
    }
}

// MARK: - تسجيل سريع

struct QuickAddSheet: View {
    @EnvironmentObject var food: FoodStore
    @Environment(\.dismiss) var dismiss
    @State var name = ""
    @State var kcalText = ""
    @State var proteinText = ""
    @State var carbsText = ""
    @State var fatText = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                VStack(spacing: 14) {
                    InputField(title: L("وش أكلت؟ (اختياري)"), text: $name, placeholder: L("مثلا: سناك"))
                    InputField(title: L("السعرات"), text: $kcalText, placeholder: "250",
                               keyboard: .numberPad, suffix: L("سعرة"))
                    // الماكروز اختيارية — لو تركتها فاضية تنحسب ٠
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("الماكروز (اختياري)"))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text2)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        HStack(spacing: 8) {
                            InputField(title: L("بروتين"), text: $proteinText, placeholder: "0", keyboard: .numberPad, suffix: L("جم"))
                            InputField(title: L("كارب"), text: $carbsText, placeholder: "0", keyboard: .numberPad, suffix: L("جم"))
                            InputField(title: L("دهون"), text: $fatText, placeholder: "0", keyboard: .numberPad, suffix: L("جم"))
                        }
                    }
                    Button(L("سجل")) {
                        guard let k = Num.parse(kcalText), k > 0 else { return }
                        food.addLog(name: name.trimmingCharacters(in: .whitespaces), kcal: k,
                                    protein: Num.parse(proteinText),
                                    carbs: Num.parse(carbsText),
                                    fat: Num.parse(fatText))
                        Haptics.tap()
                        dismiss()
                    }
                    .buttonStyle(NeonButtonStyle(colors: [Palette.orange, Palette.pink]))
                    .disabled(Num.parse(kcalText) == nil)
                    Spacer()
                }
                .padding(18)
                .screenWidth()
            }
            .navigationTitle(L("سجل سعرات"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("إلغاء")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - شاشة البحث عن منتج بالاسم

struct FoodSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onPick: (FoodLookup.SearchHit) -> Void

    @State private var query = ""
    @State private var results: [FoodLookup.SearchHit] = []
    @State private var busy = false
    @State private var didSearch = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    // خانة البحث
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Palette.text2)
                        TextField(L("اكتب اسم المنتج… مثلا: مكرونة"), text: $query)
                            .focused($focused)
                            .submitLabel(.search)
                            .foregroundStyle(.white)
                            .onSubmit { run() }
                        if !query.isEmpty {
                            Button {
                                query = ""; results = []; didSearch = false
                                focused = true
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(Palette.text2)
                            }
                        }
                    }
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .padding(.horizontal, 14).padding(.vertical, 13)
                    .glassCard(radius: 14)
                    .padding(.horizontal, 16).padding(.top, 10)

                    if busy {
                        Spacer()
                        ProgressView().tint(Palette.cyan)
                        Spacer()
                    } else if didSearch && results.isEmpty {
                        Spacer()
                        VStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(Palette.text2)
                            Text(L("ما لقينا شي بهالاسم"))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(L("جرّب اسم ثاني، أو صوّر الباركود"))
                                .font(.system(size: 13, design: .rounded))
                                .foregroundStyle(Palette.text2)
                        }
                        .padding(30)
                        Spacer()
                    } else if results.isEmpty {
                        Spacer()
                        VStack(spacing: 10) {
                            Image(systemName: "fork.knife")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(Palette.text2)
                            Text(L("اكتب اسم منتج ودوّر عليه"))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(L("نبحث في منتجاتنا الموثّقة وفي قاعدة عالمية كبيرة"))
                                .font(.system(size: 13, design: .rounded))
                                .foregroundStyle(Palette.text2)
                                .multilineTextAlignment(.center)
                        }
                        .padding(30)
                        Spacer()
                    } else {
                        ScrollView {
                            VStack(spacing: 10) {
                                ForEach(results) { hit in
                                    Button {
                                        Haptics.tap()
                                        onPick(hit)
                                        dismiss()
                                    } label: { row(hit) }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 24)
                        }
                        .scrollDismissesKeyboard(.interactively)
                    }
                }
            }
            .navigationTitle(L("ابحث عن منتج"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("إغلاق")) { dismiss() }
                }
            }
        }
        .onAppear { focused = true }
    }

    private func run() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return }
        hideKeyboard()
        busy = true; didSearch = true
        Task {
            let r = await FoodLookup.search(q)
            await MainActor.run { results = r; busy = false }
        }
    }

    private func row(_ hit: FoodLookup.SearchHit) -> some View {
        let tint = hit.fromOurDB ? Palette.green : Palette.cyan
        return HStack(spacing: 12) {
            Image(systemName: hit.food.unit == .ml ? "drop.fill" : "fork.knife")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(hit.food.name)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(L("%1$@ سعرة · لكل ١٠٠ %2$@", "\(Fmt.num(hit.food.kcal))", hit.food.unit == .ml ? L("مل") : L("جم")))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    if hit.fromOurDB {
                        Text(L("موثّق ✓"))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.green)
                    }
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.left")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.text2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 14, tint: hit.fromOurDB ? Palette.green : Palette.blue)
    }
}
