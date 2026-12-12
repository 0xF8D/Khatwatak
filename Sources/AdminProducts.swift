// خطوتك — © 0xF8D
//
// مراجعة المنتجات: الأدمن يشوف المنتجات اللي أرسلها الناس (باركود + أرقام)
// ويوافق عليها عشان تطلع لكل الناس، أو يرفضها. (supabase/v15.sql)

import SwiftUI

struct PendingProduct: Identifiable {
    let barcode: String
    let name: String
    let unit: String
    let kcal: Double
    let protein: Double?
    let carbs: Double?
    let fat: Double?
    var id: String { barcode }
}

struct ProductsAdminCard: View {
    @EnvironmentObject var friends: FriendStore
    @State private var items: [PendingProduct] = []
    @State private var loading = true
    @State private var message: String?
    @State private var busy: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L("منتجات بانتظار المراجعة"), systemImage: "barcode")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                if !items.isEmpty {
                    Text("\(items.count)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.bgTop)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Palette.gold, in: Capsule())
                }
            }

            Text(L("أول ما توافق، يطلع المنتج لكل الناس لما يسكانون نفس الباركود."))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.text2)

            if loading {
                ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.vertical, 18)
            } else if items.isEmpty {
                Text(L("ما فيه منتجات منتظرة 👌"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 14)
            } else {
                ForEach(items) { p in row(p) }
            }

            if let message {
                Text(message)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.orange)
            }
        }
        .padding(16)
        .glassCard(tint: Palette.gold)
        .task { await load() }
    }

    private func row(_ p: PendingProduct) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(p.name)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(macros(p))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Text(p.barcode)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.text3)
                }
                Spacer()
            }
            HStack(spacing: 10) {
                Button {
                    Task { await review(p, ok: true) }
                } label: {
                    if busy == p.barcode {
                        ProgressView().tint(.white)
                    } else {
                        Label(L("وافق"), systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(SoftButtonStyle(color: Palette.green))
                .disabled(busy != nil)

                Button {
                    Task { await review(p, ok: false) }
                } label: {
                    Label(L("ارفض"), systemImage: "trash").frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButtonStyle(color: Palette.pink))
                .disabled(busy != nil)
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func macros(_ p: PendingProduct) -> String {
        let u = p.unit == "ml" ? L("مل") : L("جم")
        var s = L("%1$@ سعرة / ١٠٠ %2$@", Fmt.num(p.kcal), u)
        var parts: [String] = []
        if let v = p.protein { parts.append(L("بروتين %1$@", Fmt.dec(v))) }
        if let v = p.carbs { parts.append(L("كارب %1$@", Fmt.dec(v))) }
        if let v = p.fat { parts.append(L("دهون %1$@", Fmt.dec(v))) }
        if !parts.isEmpty { s += " · " + parts.joined(separator: " · ") }
        return s
    }

    private func load() async {
        loading = true
        defer { loading = false }
        guard let data = try? await friends.adminCall("darbak_admin_products"),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            message = L("شغّل ملف supabase/v15.sql عشان تشتغل المراجعة")
            return
        }
        message = nil
        items = arr.compactMap { o in
            guard let b = o["barcode"] as? String, let n = o["name"] as? String else { return nil }
            func d(_ k: String) -> Double? {
                if let x = o[k] as? Double { return x }
                if let i = o[k] as? Int { return Double(i) }
                return nil
            }
            return PendingProduct(barcode: b, name: n, unit: o["unit"] as? String ?? "g",
                                  kcal: d("kcal") ?? 0, protein: d("protein"), carbs: d("carbs"), fat: d("fat"))
        }
    }

    private func review(_ p: PendingProduct, ok: Bool) async {
        busy = p.barcode
        defer { busy = nil }
        do {
            _ = try await friends.adminCall("darbak_admin_product_review", ["p_barcode": p.barcode, "p_ok": ok])
            _ = try? await friends.adminCall("darbak_admin_add_log",
                                             ["p_action": ok ? "وافق على منتج «\(p.name)»" : "رفض منتج «\(p.name)»"])
            Haptics.success()
            items.removeAll { $0.barcode == p.barcode }
        } catch {
            message = Cloud.message(for: error)
        }
    }
}
