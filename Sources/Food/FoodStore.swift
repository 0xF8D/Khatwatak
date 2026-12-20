// خطوتك — © 0xF8D
//
// السعرات: حاسبة + مكوناتي (سعرات كل منتج) + طبخاتي (وجبة وحدة أو مجموعة تنقسم على أيام/وجبات) + سجل اليوم.
// كل شي يتخزن على الجوال (ملف JSON) وما يحتاج نت.

import Foundation

enum FoodUnit: String, Codable, CaseIterable, Identifiable {
    case ml, g, piece
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ml: return L("مل")
        case .g: return L("جرام")
        case .piece: return L("حبة")
        }
    }
}

struct Ingredient: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var unit: FoodUnit
    var refAmount: Double   // مثلا 100
    var refKcal: Double     // مثلا 200
    /// الماكروز لنفس الكمية (جرام) — اختياري، يجي من الباركود أو تكتبه
    var refProtein: Double? = nil
    var refCarbs: Double? = nil
    var refFat: Double? = nil

    var hasMacros: Bool { refProtein != nil || refCarbs != nil || refFat != nil }

    func kcal(for amount: Double) -> Double {
        refAmount > 0 ? amount / refAmount * refKcal : 0
    }
    func protein(for amount: Double) -> Double? { refProtein.map { refAmount > 0 ? amount / refAmount * $0 : 0 } }
    func carbs(for amount: Double) -> Double? { refCarbs.map { refAmount > 0 ? amount / refAmount * $0 : 0 } }
    func fat(for amount: Double) -> Double? { refFat.map { refAmount > 0 ? amount / refAmount * $0 : 0 } }
}

struct RecipeItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var ingredientID: UUID
    var name: String
    var unit: FoodUnit
    var amount: Double
    var kcalSnapshot: Double  // احتياط لو انحذف المكون
}

enum RecipeKind: String, Codable, CaseIterable, Identifiable {
    case single, batch
    var id: String { rawValue }
    var title: String {
        switch self {
        case .single: return L("وجبة وحدة")
        case .batch: return L("مجموعة (تقسيم)")
        }
    }
}

struct Recipe: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var kind: RecipeKind
    var days: Int
    var meals: Int
    var items: [RecipeItem]
    var created = Date()
}

struct FoodLogEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var name: String
    var kcal: Double
    var protein: Double? = nil
    var carbs: Double? = nil
    var fat: Double? = nil
}

enum Plan: String, Codable, CaseIterable, Identifiable {
    case cut, maintain, bulk
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cut: return L("تنشيف −٥٠٠")
        case .maintain: return L("ثبات")
        case .bulk: return L("تضخيم +٥٠٠")
        }
    }
    var shortTitle: String {
        switch self {
        case .cut: return L("تنشيف")
        case .maintain: return L("ثبات")
        case .bulk: return L("تضخيم")
        }
    }
    var delta: Double {
        switch self {
        case .cut: return -500
        case .maintain: return 0
        case .bulk: return 500
        }
    }
}

enum ActivityLevel: Int, Codable, CaseIterable, Identifiable {
    case sedentary, light, moderate, high, extreme
    var id: Int { rawValue }
    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .high: return 1.725
        case .extreme: return 1.9
        }
    }
    var title: String {
        switch self {
        case .sedentary: return L("قليل الحركة (دوام مكتبي وما تتمرن)")
        case .light: return L("خفيف (تتمرن ١-٣ أيام بالأسبوع)")
        case .moderate: return L("متوسط (تتمرن ٣-٥ أيام بالأسبوع)")
        case .high: return L("عالي (تتمرن ٦-٧ أيام بالأسبوع)")
        case .extreme: return L("عالي مرة (شغل بدني + تمرين يومي)")
        }
    }
}

struct Profile: Codable, Equatable {
    var weight: Double
    var height: Double
    var age: Int
    var male: Bool
    var activity: ActivityLevel
    var plan: Plan

    /// معادلة Mifflin-St Jeor
    var bmr: Double {
        10 * weight + 6.25 * height - 5 * Double(age) + (male ? 5 : -161)
    }
    var tdee: Double { bmr * activity.factor }
    var target: Double { max(1_200, tdee + plan.delta) }
}

final class FoodStore: ObservableObject {
    static let shared = FoodStore()

    @Published var ingredients: [Ingredient] = [] { didSet { save() } }
    @Published var recipes: [Recipe] = [] { didSet { save() } }
    @Published var log: [FoodLogEntry] = [] { didSet { save() } }
    @Published var profile: Profile? = nil { didSet { save() } }

    private struct Payload: Codable {
        var ingredients: [Ingredient]
        var recipes: [Recipe]
        var log: [FoodLogEntry]
        var profile: Profile?
    }

    private let url: URL = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("food.json")

    init() {
        guard let data = try? Data(contentsOf: url),
              let p = try? JSONDecoder().decode(Payload.self, from: data) else { return }
        let cutoff = Date().addingTimeInterval(-90 * 24 * 3600)
        ingredients = p.ingredients
        recipes = p.recipes
        log = p.log.filter { $0.date > cutoff }
        profile = p.profile
    }

    /// بعد استرجاع النسخة الاحتياطية
    func reload() {
        guard let data = try? Data(contentsOf: url),
              let p = try? JSONDecoder().decode(Payload.self, from: data) else { return }
        let cutoff = Date().addingTimeInterval(-90 * 24 * 3600)
        ingredients = p.ingredients
        recipes = p.recipes
        log = p.log.filter { $0.date > cutoff }
        profile = p.profile
    }

    private func save() {
        let p = Payload(ingredients: ingredients, recipes: recipes, log: log, profile: profile)
        guard let data = try? JSONEncoder().encode(p) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Ingredients

    func upsert(_ ing: Ingredient) {
        if let i = ingredients.firstIndex(where: { $0.id == ing.id }) {
            ingredients[i] = ing
        } else {
            ingredients.append(ing)
        }
    }

    func delete(_ ing: Ingredient) {
        ingredients.removeAll { $0.id == ing.id }
    }

    func ingredient(_ id: UUID) -> Ingredient? {
        ingredients.first { $0.id == id }
    }

    // MARK: - Recipes

    func upsert(_ recipe: Recipe) {
        if let i = recipes.firstIndex(where: { $0.id == recipe.id }) {
            recipes[i] = recipe
        } else {
            recipes.insert(recipe, at: 0)
        }
    }

    func delete(_ recipe: Recipe) {
        recipes.removeAll { $0.id == recipe.id }
    }

    func kcal(of item: RecipeItem) -> Double {
        if let ing = ingredient(item.ingredientID) { return ing.kcal(for: item.amount) }
        return item.kcalSnapshot
    }

    func total(_ r: Recipe) -> Double {
        r.items.reduce(0) { $0 + kcal(of: $1) }
    }

    func perMeal(_ r: Recipe) -> Double {
        r.kind == .single ? total(r) : total(r) / Double(max(r.meals, 1))
    }

    func perDay(_ r: Recipe) -> Double {
        r.kind == .single ? total(r) : total(r) / Double(max(r.days, 1))
    }

    // MARK: - Macros

    /// ماكروز الطبخة كاملة (جمع مكوناتها)
    func totalMacros(_ r: Recipe) -> (p: Double, c: Double, f: Double) {
        var p = 0.0, c = 0.0, f = 0.0
        for it in r.items {
            if let ing = ingredient(it.ingredientID) {
                p += ing.protein(for: it.amount) ?? 0
                c += ing.carbs(for: it.amount) ?? 0
                f += ing.fat(for: it.amount) ?? 0
            }
        }
        return (p, c, f)
    }

    /// ماكروز الوجبة الوحدة (بعد القسمة لو مجموعة)
    func perMealMacros(_ r: Recipe) -> (p: Double, c: Double, f: Double) {
        let t = totalMacros(r)
        let d = r.kind == .single ? 1.0 : Double(max(r.meals, 1))
        return (t.p / d, t.c / d, t.f / d)
    }

    // MARK: - Log

    func logMeal(_ r: Recipe) {
        let m = perMealMacros(r)
        log.append(FoodLogEntry(date: Date(), name: r.name, kcal: perMeal(r),
                                protein: m.p > 0 ? m.p : nil,
                                carbs: m.c > 0 ? m.c : nil,
                                fat: m.f > 0 ? m.f : nil))
    }

    func addLog(name: String, kcal: Double, protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil) {
        log.append(FoodLogEntry(date: Date(), name: name, kcal: kcal,
                                protein: protein, carbs: carbs, fat: fat))
    }

    func deleteLog(_ e: FoodLogEntry) {
        log.removeAll { $0.id == e.id }
    }

    var todayLog: [FoodLogEntry] {
        let cal = AppCalendar.local
        let t = AppCalendar.startOfToday()
        return log.filter { cal.startOfDay(for: $0.date) == t }.sorted { $0.date > $1.date }
    }

    var todayEaten: Double { todayLog.reduce(0) { $0 + $1.kcal } }

    /// مجموع ماكروز سجل اليوم كامل
    var todayMacros: (p: Double, c: Double, f: Double) {
        FoodStore.macros(of: todayLog)
    }

    /// مجموع الماكروز والسعرات لمجموعة سجلات (نستخدمه للتحديد)
    static func macros(of entries: [FoodLogEntry]) -> (kcal: Double, p: Double, c: Double, f: Double) {
        var k = 0.0, p = 0.0, c = 0.0, f = 0.0
        for e in entries {
            k += e.kcal; p += e.protein ?? 0; c += e.carbs ?? 0; f += e.fat ?? 0
        }
        return (k, p, c, f)
    }
}
