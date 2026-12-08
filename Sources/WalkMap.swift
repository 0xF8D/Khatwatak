// خطوتك — © 0xF8D
//
// مشية بالخريطة: تبدأ مشية ← يرسم مسارك على الخريطة (المسافة، المدة، السرعة، الخطوات)
// ← تخلص ← بطاقة ملخص فيها الخريطة وزر مشاركة، وتنحفظ في «مشياتي».
// الموقع يستخدم بس وأنت مشغّل مشية (ويكمل والشاشة مقفلة عشان المسار ما ينقطع)،
// والمسارات تنحفظ في جوالك بس، ما تنرسل لأي سيرفر.

import SwiftUI
import MapKit
import CoreLocation

// MARK: - البيانات

struct WalkPoint: Codable, Equatable {
    let lat: Double
    let lon: Double
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}

struct WalkSession: Codable, Identifiable, Equatable {
    let id: UUID
    let start: Date
    let end: Date
    let meters: Double
    let steps: Int
    let points: [WalkPoint]

    var duration: TimeInterval { end.timeIntervalSince(start) }
    var km: Double { meters / 1000 }
    /// دقيقة لكل كيلو
    var pace: Double? { meters > 50 ? (duration / 60) / km : nil }
}

enum WalkFormat {
    static func duration(_ t: TimeInterval) -> String {
        let s = Int(max(t, 0))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        let txt = h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
        return AppLang.isArabic ? txt.arabicDigits : txt
    }

    static func pace(_ p: Double?) -> String {
        guard let p, p.isFinite, p < 60 else { return "—" }
        let m = Int(p), s = Int((p - Double(m)) * 60)
        let txt = String(format: "%d:%02d", m, s)
        return AppLang.isArabic ? txt.arabicDigits : txt
    }
}

private extension String {
    var arabicDigits: String {
        let digits: [Character: Character] = ["0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤", "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"]
        return String(self.map { digits[$0] ?? $0 })
    }
}

/// «مشياتي»: محفوظة في جوالك بس
final class WalkHistory: ObservableObject {
    static let shared = WalkHistory()

    @Published private(set) var sessions: [WalkSession] = []

    private var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("walks.json")
    }

    init() {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([WalkSession].self, from: data) {
            sessions = list
        }
    }

    func add(_ s: WalkSession) {
        sessions.insert(s, at: 0)
        save()
    }

    func delete(_ s: WalkSession) {
        sessions.removeAll { $0.id == s.id }
        save()
    }

    func deleteAll() {
        sessions = []
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(sessions) {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}

// MARK: - التسجيل

final class WalkTracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WalkTracker()

    @Published private(set) var recording = false
    @Published private(set) var points: [CLLocationCoordinate2D] = []
    @Published private(set) var meters: Double = 0
    @Published private(set) var start: Date?
    @Published private(set) var denied = false
    @Published var finished: WalkSession?

    private let manager = CLLocationManager()
    private var last: CLLocation?
    private var startSteps = 0
    private var wantsStart = false

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.pausesLocationUpdatesAutomatically = false
    }

    var steps: Int { max(HealthStore.shared.todaySteps - startSteps, 0) }

    func begin() {
        switch manager.authorizationStatus {
        case .notDetermined:
            wantsStart = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            denied = true
        default:
            startRecording()
        }
    }

    private func startRecording() {
        denied = false
        points = []
        meters = 0
        last = nil
        start = Date()
        startSteps = HealthStore.shared.todaySteps
        recording = true
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        if !WalkMode.shared.isOn { WalkMode.shared.start() }
        Haptics.success()
    }

    func finish() {
        guard recording, let start else { return }
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        recording = false
        if WalkMode.shared.isOn { WalkMode.shared.stop() }
        let s = WalkSession(id: UUID(), start: start, end: Date(), meters: meters, steps: steps,
                            points: points.map { WalkPoint(lat: $0.latitude, lon: $0.longitude) })
        self.start = nil
        Haptics.success()
        // مشية أقل من دقيقة ما نحفظها
        guard s.duration >= 60 else { return }
        WalkHistory.shared.add(s)
        finished = s
    }

    func cancel() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        recording = false
        start = nil
        if WalkMode.shared.isOn { WalkMode.shared.stop() }
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        switch m.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            if wantsStart { wantsStart = false; startRecording() }
        case .denied, .restricted:
            if wantsStart { wantsStart = false; denied = true }
        default: break
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard recording else { return }
        for l in locs where l.horizontalAccuracy >= 0 && l.horizontalAccuracy <= 35 {
            if let last {
                let d = l.distance(from: last)
                // نتجاهل القفزات الغلط (أسرع من ٧ م/ث = جري سريع جداً)
                let dt = max(l.timestamp.timeIntervalSince(last.timestamp), 1)
                guard d >= 3, d / dt < 7 else { continue }
                meters += d
            }
            last = l
            points.append(l.coordinate)
        }
    }
}

// MARK: - الخريطة

struct RouteMap: UIViewRepresentable {
    let points: [CLLocationCoordinate2D]
    var follow = false
    var interactive = true

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.overrideUserInterfaceStyle = .dark
        map.pointOfInterestFilter = .excludingAll
        map.showsUserLocation = follow
        map.isUserInteractionEnabled = interactive
        if follow { map.setUserTrackingMode(.follow, animated: false) }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations.filter { !($0 is MKUserLocation) })
        guard points.count >= 1 else { return }
        if points.count >= 2 {
            map.addOverlay(MKPolyline(coordinates: points, count: points.count))
        }
        let a = MKPointAnnotation(); a.coordinate = points[0]; a.title = "start"
        map.addAnnotation(a)
        if !follow, points.count >= 2 {
            let b = MKPointAnnotation(); b.coordinate = points[points.count - 1]; b.title = "end"
            map.addAnnotation(b)
            let rect = MKPolyline(coordinates: points, count: points.count).boundingMapRect
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 40, left: 40, bottom: 40, right: 40), animated: false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let r = MKPolylineRenderer(overlay: overlay)
            r.strokeColor = UIColor(Palette.cyan)
            r.lineWidth = 6
            r.lineCap = .round
            r.lineJoin = .round
            return r
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard !(annotation is MKUserLocation) else { return nil }
            let v = MKAnnotationView(annotation: annotation, reuseIdentifier: "pt")
            let isStart = (annotation.title ?? nil) == "start"
            let size: CGFloat = 16
            v.frame = CGRect(x: 0, y: 0, width: size, height: size)
            v.backgroundColor = isStart ? UIColor(Palette.green) : UIColor(Palette.pink)
            v.layer.cornerRadius = size / 2
            v.layer.borderColor = UIColor.white.cgColor
            v.layer.borderWidth = 3
            return v
        }
    }
}

/// صورة الخريطة مع المسار (للمشاركة والسجل)
enum RouteSnapshot {
    static func make(_ s: WalkSession, size: CGSize, completion: @escaping (UIImage?) -> Void) {
        let coords = s.points.map(\.coordinate)
        guard coords.count >= 2 else { completion(nil); return }
        let rect = MKPolyline(coordinates: coords, count: coords.count).boundingMapRect
        let opts = MKMapSnapshotter.Options()
        let padded = rect.insetBy(dx: -max(rect.width * 0.25, 300), dy: -max(rect.height * 0.25, 300))
        opts.mapRect = padded
        opts.size = size
        opts.scale = 3
        opts.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        opts.pointOfInterestFilter = .excludingAll
        MKMapSnapshotter(options: opts).start { snap, _ in
            guard let snap else { completion(nil); return }
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                snap.image.draw(at: .zero)
                let c = ctx.cgContext
                c.setLineCap(.round)
                c.setLineJoin(.round)
                c.setLineWidth(6)
                c.setStrokeColor(UIColor(Palette.cyan).cgColor)
                c.setShadow(offset: .zero, blur: 8, color: UIColor(Palette.cyan).withAlphaComponent(0.8).cgColor)
                for (i, p) in coords.enumerated() {
                    let pt = snap.point(for: p)
                    if i == 0 { c.move(to: pt) } else { c.addLine(to: pt) }
                }
                c.strokePath()
                c.setShadow(offset: .zero, blur: 0, color: nil)
                for (p, col) in [(coords[0], UIColor(Palette.green)), (coords[coords.count - 1], UIColor(Palette.pink))] {
                    let pt = snap.point(for: p)
                    let r = CGRect(x: pt.x - 8, y: pt.y - 8, width: 16, height: 16)
                    c.setFillColor(UIColor.white.cgColor); c.fillEllipse(in: r)
                    c.setFillColor(col.cgColor); c.fillEllipse(in: r.insetBy(dx: 3, dy: 3))
                }
            }
            DispatchQueue.main.async { completion(img) }
        }
    }
}

// MARK: - شاشة المشية

struct WalkScreen: View {
    @ObservedObject private var tracker = WalkTracker.shared
    @EnvironmentObject var health: HealthStore
    @Environment(\.dismiss) private var dismiss
    @State private var showHistory = false
    @State private var confirmStop = false

    var body: some View {
        ZStack(alignment: .top) {
            RouteMap(points: tracker.points, follow: true)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                    Button { showHistory = true } label: {
                        Label(L("مشياتي"), systemImage: "clock.arrow.circlepath")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 14) {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        HStack(spacing: 0) {
                            stat(WalkFormat.duration(tracker.start.map { ctx.date.timeIntervalSince($0) } ?? 0), L("المدة"))
                            stat(Fmt.dec(tracker.meters / 1000), L("كم"))
                            stat(WalkFormat.pace(tracker.meters > 50 ? ((tracker.start.map { ctx.date.timeIntervalSince($0) } ?? 0) / 60) / (tracker.meters / 1000) : nil), L("د/كم"))
                            stat(Fmt.num(tracker.recording ? tracker.steps : 0), L("خطوة"))
                        }
                    }

                    if tracker.denied {
                        Text(L("عشان نرسم مسارك، اسمح لخطوتك بالموقع من الإعدادات ← خطوتك ← الموقع ← «أثناء استخدام التطبيق»"))
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.orange)
                            .multilineTextAlignment(.center)
                        Button(L("افتح الإعدادات")) {
                            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                        }
                        .buttonStyle(SoftButtonStyle(color: Palette.orange))
                    }

                    if tracker.recording {
                        Button {
                            confirmStop = true
                        } label: {
                            Label(L("خلّصت"), systemImage: "stop.fill")
                        }
                        .buttonStyle(NeonButtonStyle(colors: [Palette.orange, Palette.pink]))
                    } else {
                        Button {
                            tracker.begin()
                        } label: {
                            Label(L("ابدأ المشية"), systemImage: "figure.walk")
                        }
                        .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                        Text(L("نرسم مسارك ونحسب المسافة وأنت تمشي، حتى والشاشة مقفلة. المسار ينحفظ في جوالك بس."))
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text2)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(18)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(Palette.bgTop.opacity(0.92))
                        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .environment(\.layoutDirection, AppLang.direction)
        .confirmationDialog(L("تخلّص المشية؟"), isPresented: $confirmStop, titleVisibility: .visible) {
            Button(L("خلّصت وحفظ")) { tracker.finish() }
            Button(L("إلغاء المشية بدون حفظ"), role: .destructive) { tracker.cancel() }
            Button(L("كمّل"), role: .cancel) {}
        }
        .sheet(item: $tracker.finished) { s in
            WalkSummaryView(session: s)
                .appEnvironment()
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showHistory) {
            WalkHistoryView()
                .appEnvironment()
        }
    }

    private func stat(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - الملخص والمشاركة

struct WalkSummaryCard: View {
    let session: WalkSession
    let map: UIImage?

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if let map {
                    Image(uiImage: map).resizable().scaledToFill()
                } else {
                    Palette.card
                }
                Text(L("خطوتك"))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 6)
                    .padding(18)
            }
            .frame(width: 360, height: 420)
            .clipped()

            VStack(spacing: 14) {
                Text(Fmt.longDate(session.start))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
                HStack(spacing: 0) {
                    cell(Fmt.dec(session.km), L("كم"))
                    cell(WalkFormat.duration(session.duration), L("المدة"))
                    cell(Fmt.num(session.steps), L("خطوة"))
                    cell(WalkFormat.pace(session.pace), L("د/كم"))
                }
            }
            .padding(.vertical, 20)
            .frame(width: 360)
            .background(LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom))
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func cell(_ v: String, _ u: String) -> some View {
        VStack(spacing: 2) {
            Text(v)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(u)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text2)
        }
        .frame(maxWidth: .infinity)
    }
}

struct WalkSummaryView: View {
    let session: WalkSession
    @State private var map: UIImage?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    Text(L("مشية حلوة 👟"))
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.top, 24)
                    WalkSummaryCard(session: session, map: map)
                        .scaleEffect(0.92)
                    if let image {
                        ShareLink(item: Image(uiImage: image),
                                  preview: SharePreview(L("مشيتي في خطوتك"), image: Image(uiImage: image))) {
                            Label(L("شارك المشية"), systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(NeonButtonStyle(colors: [Palette.cyan, Palette.blue]))
                        .padding(.horizontal, 24)
                    }
                }
                .screenWidth()
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            RouteSnapshot.make(session, size: CGSize(width: 360, height: 420)) { img in
                map = img
                render()
            }
        }
    }

    @MainActor
    private func render() {
        let r = ImageRenderer(content: WalkSummaryCard(session: session, map: map)
            .environment(\.layoutDirection, AppLang.direction)
            .environment(\.locale, AppLang.locale))
        r.scale = 3
        image = r.uiImage
    }
}

// MARK: - مشياتي

struct WalkHistoryView: View {
    @ObservedObject private var history = WalkHistory.shared
    @State private var open: WalkSession?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 12) {
                        if history.sessions.isEmpty {
                            Text(L("ما عندك مشيات محفوظة للحين. ابدأ مشية وبيطلع مسارك هنا 🗺️"))
                                .font(.system(size: 14, design: .rounded))
                                .foregroundStyle(Palette.text2)
                                .multilineTextAlignment(.center)
                                .padding(.top, 40)
                        }
                        ForEach(history.sessions) { s in
                            Button { open = s } label: { row(s) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) { history.delete(s) } label: {
                                        Label(L("احذف"), systemImage: "trash")
                                    }
                                }
                        }
                        Text(L("مشياتك محفوظة في جوالك بس، ما تنرسل لأي أحد"))
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Palette.text3)
                            .padding(.top, 8)
                    }
                    .padding(.horizontal, 18)
                    .screenWidth()
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle(L("مشياتي"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $open) { s in
                WalkSummaryView(session: s)
                    .appEnvironment()
                    .presentationDetents([.large])
            }
        }
    }

    private func row(_ s: WalkSession) -> some View {
        HStack(spacing: 12) {
            RouteMap(points: s.points.map(\.coordinate), interactive: false)
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 4) {
                Text(Fmt.longDate(s.start))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(L("%1$@ كم · %2$@ · %3$@ خطوة", "\(Fmt.dec(s.km))", "\(WalkFormat.duration(s.duration))", "\(Fmt.num(s.steps))"))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.text2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.text3)
        }
        .padding(12)
        .glassCard()
    }
}

/// زر «ابدأ مشية» في الرئيسية
struct WalkMapButton: View {
    @ObservedObject private var tracker = WalkTracker.shared
    @State private var open = false

    var body: some View {
        Button {
            Haptics.tap()
            open = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: tracker.recording ? "location.fill" : "map.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Palette.cyan)
                    .frame(width: 42, height: 42)
                    .background(Palette.cyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tracker.recording ? L("مشيتك شغالة 🟢") : L("ابدأ مشية بالخريطة 🗺️"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(tracker.recording ? L("%1$@ كم للحين، اضغط تشوف مسارك", "\(Fmt.dec(tracker.meters / 1000))")
                                           : L("نرسم مسارك ونحسب المسافة والمدة"))
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.text3)
            }
            .padding(14)
            .glassCard(radius: 18, tint: Palette.cyan)
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $open) {
            WalkScreen()
                .appEnvironment()
        }
    }
}
