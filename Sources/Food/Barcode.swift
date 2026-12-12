// خطوتك — © 0xF8D
//
// باركود المكونات: تصور باركود المنتج، ونجيب اسمه وسعراته وبروتينه وكاربه ودهونه (لكل ١٠٠)
// من Open Food Facts (قاعدة بيانات مجانية ومفتوحة). ما ينرسل غير رقم الباركود.

import SwiftUI
import AVFoundation

struct ScannedFood {
    var name: String
    var unit: FoodUnit
    var kcal: Double
    var protein: Double?
    var carbs: Double?
    var fat: Double?
}

enum FoodLookup {
    enum Failure: Error { case notFound, offline }

    /// نتيجة البحث: من وين جاء المنتج (عشان نعرف هل نرسله لقاعدتنا بعدها)
    struct Result {
        var food: ScannedFood
        var fromOurDB: Bool   // لو true يعني موجود عندنا وموافق عليه — ما نرسله مرة ثانية
    }

    /// يبحث في قاعدتنا أول (منتجات الخليج الموافق عليها)، وبعدها Open Food Facts
    static func lookup(_ code: String) async throws -> Result {
        if let f = await fromOurDB(code) {
            return Result(food: f, fromOurDB: true)
        }
        let f = try await product(code)   // يرمي notFound/offline
        return Result(food: f, fromOurDB: false)
    }

    /// من قاعدتنا المشتركة (متاح للكل، بدون حساب)
    static func fromOurDB(_ code: String) async -> ScannedFood? {
        let digits = code.filter(\.isNumber)
        guard !digits.isEmpty, Cloud.isConfigured else { return nil }
        guard let data = try? await Cloud.call("darbak_product_get", ["p_barcode": digits]),
              let obj = (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? [String: Any],
              let name = obj["name"] as? String else { return nil }
        func num(_ k: String) -> Double? {
            if let d = obj[k] as? Double { return d }
            if let i = obj[k] as? Int { return Double(i) }
            return nil
        }
        guard let kcal = num("kcal") else { return nil }
        let unit: FoodUnit = (obj["unit"] as? String) == "ml" ? .ml : .g
        return ScannedFood(name: name, unit: unit, kcal: kcal,
                           protein: num("protein"), carbs: num("carbs"), fat: num("fat"))
    }

    /// يرسل منتج لقاعدتنا «بانتظار موافقة الأدمن» (يتطلب حساب)
    static func submit(_ f: ScannedFood, code: String) {
        let digits = code.filter(\.isNumber)
        guard !digits.isEmpty, Cloud.isConfigured, f.kcal > 0 else { return }
        let fr = FriendStore.shared
        var p = fr.auth()
        p["p_barcode"] = digits
        p["p_name"] = f.name
        p["p_unit"] = f.unit == .ml ? "ml" : "g"
        p["p_kcal"] = f.kcal
        if let v = f.protein { p["p_protein"] = v }
        if let v = f.carbs { p["p_carbs"] = v }
        if let v = f.fat { p["p_fat"] = v }
        Task { _ = try? await Cloud.call("darbak_product_submit", p) }
    }

    static func product(_ code: String) async throws -> ScannedFood {
        let digits = code.filter(\.isNumber)
        guard !digits.isEmpty,
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(digits).json?fields=product_name,product_name_ar,product_name_en,brands,nutriments,nutrition_data_per,quantity")
        else { throw Failure.notFound }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("Khatwatak-iOS/6.3", forHTTPHeaderField: "User-Agent")
        let data: Data
        do {
            (data, _) = try await URLSession.shared.data(for: req)
        } catch {
            throw Failure.offline
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (obj["status"] as? Int) == 1,
              let p = obj["product"] as? [String: Any] else { throw Failure.notFound }
        let n = p["nutriments"] as? [String: Any] ?? [:]
        func num(_ k: String) -> Double? {
            if let d = n[k] as? Double { return d }
            if let i = n[k] as? Int { return Double(i) }
            if let s = n[k] as? String { return Double(s) }
            return nil
        }
        var kcal = num("energy-kcal_100g")
        if kcal == nil, let kj = num("energy_100g") { kcal = kj / 4.184 }
        guard let kcal else { throw Failure.notFound }

        let names = AppLang.isArabic
            ? ["product_name_ar", "product_name", "product_name_en"]
            : ["product_name_en", "product_name", "product_name_ar"]
        var name = names.lazy.compactMap { (p[$0] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        if let brand = (p["brands"] as? String)?.split(separator: ",").first.map(String.init),
           !brand.isEmpty, !name.localizedCaseInsensitiveContains(brand) {
            name = name.isEmpty ? brand : "\(name) - \(brand)"
        }
        // سوائل (مل) لو المنتج مكتوب بالمل
        let per = (p["nutrition_data_per"] as? String ?? "").lowercased()
        let qty = (p["quantity"] as? String ?? "").lowercased()
        let liquid = per.contains("ml") || qty.hasSuffix("ml") || qty.hasSuffix(" l") || qty.hasSuffix("cl")
        return ScannedFood(name: String(name.prefix(40)), unit: liquid ? .ml : .g, kcal: kcal.rounded(),
                           protein: num("proteins_100g"), carbs: num("carbohydrates_100g"), fat: num("fat_100g"))
    }
}

/// شاشة الكاميرا: أول ما تقرا باركود ترجعه وتتسكر
struct BarcodeScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCode: (String) -> Void
    @State private var denied = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if denied {
                VStack(spacing: 14) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(Palette.text2)
                    Text(L("الكاميرا مقفلة على خطوتك"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("افتح الإعدادات ← خطوتك ← شغل الكاميرا"))
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(Palette.text2)
                    Button(L("افتح الإعدادات")) {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                    .buttonStyle(SoftButtonStyle(color: Palette.cyan))
                }
                .padding(30)
            } else {
                CameraScanner { code in
                    Haptics.success()
                    onCode(code)
                    dismiss()
                }
                .ignoresSafeArea()
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Palette.cyan, lineWidth: 3)
                    .frame(width: 270, height: 160)
                VStack {
                    Spacer()
                    Text(L("وجّه الكاميرا على الباركود"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(.bottom, 40)
                }
            }
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.5), in: Circle())
                    }
                }
                Spacer()
            }
            .padding(18)
        }
        .task {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: denied = false
            case .notDetermined:
                let ok = await AVCaptureDevice.requestAccess(for: .video)
                await MainActor.run { denied = !ok }
            default: denied = true
            }
        }
    }
}

private struct CameraScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerController {
        let c = ScannerController()
        c.onCode = onCode
        return c
    }

    func updateUIViewController(_ c: ScannerController, context: Context) {}
}

final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var done = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        let wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128]
        output.metadataObjectTypes = wanted.filter { output.availableMetadataObjectTypes.contains($0) }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { if !s.isRunning { s.startRunning() } }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { if s.isRunning { s.stopRunning() } }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !done, let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
        done = true
        onCode?(code)
    }
}
