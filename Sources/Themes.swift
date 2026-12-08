// خطوتك — © 0xF8D
//
// اختيار الثيم: نيون للكل، والباقي (ليلي، ذهبي، ياقوتي، زمردي) لمشتركين بلس.

import SwiftUI
import UIKit
import WidgetKit

final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published private(set) var current: AppTheme

    init() {
        let saved = AppTheme.active
        // لو لغى بلس يرجع نيون
        current = Self.allowed(saved) ? saved : .neon
        AppTheme.active = current
        applyUIKit()
    }

    func set(_ t: AppTheme) {
        guard Self.allowed(t) else { return }
        AppTheme.active = t
        SharedStore.defaults.set(t.rawValue, forKey: "appTheme")
        applyUIKit()
        withAnimation(.easeInOut(duration: 0.3)) { current = t }
        WidgetCenter.shared.reloadAllTimelines()
        Haptics.tap()
        AppIconSwitcher.apply()
    }

    func plusChanged() {
        if !Self.allowed(current) { set(.neon) }
    }

    /// نيون للكل، والباقي لبلس، وثيم هدية الدعوة
    static func allowed(_ t: AppTheme) -> Bool {
        if t == .neon || PlusStore.shared.active { return true }
        let d = UserDefaults.standard
        return d.string(forKey: "bonusTheme") == t.rawValue || (d.stringArray(forKey: "bonusThemes") ?? []).contains(t.rawValue)
    }

    func applyUIKit() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(Palette.bgTop)
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor(Palette.blue)
        UISegmentedControl.appearance().backgroundColor = UIColor(Palette.card)
        UISegmentedControl.appearance().setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        UISegmentedControl.appearance().setTitleTextAttributes([.foregroundColor: UIColor.white.withAlphaComponent(0.7)], for: .normal)
    }
}

extension AppTheme {
    /// أيقونة التطبيق لهذا الثيم (nil = الأساسية)
    var iconName: String? {
        switch self {
        case .neon: return nil
        case .night: return "AppIcon-Night"
        case .gold: return "AppIcon-Gold"
        case .ruby: return "AppIcon-Ruby"
        case .emerald: return "AppIcon-Emerald"
        }
    }

    /// الشخص بدون خلفية (شاشة البداية)
    var markName: String { "Mark-" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// اللوقو داخل التطبيق (بطاقات المشاركة)
    var logoName: String {
        switch self {
        case .neon: return "AppLogo"
        case .night: return "AppLogo-Night"
        case .gold: return "AppLogo-Gold"
        case .ruby: return "AppLogo-Ruby"
        case .emerald: return "AppLogo-Emerald"
        }
    }
}

/// أيقونة التطبيق تتبع الثيم (أو الأيقونة الأصلية لو طفّاها)
enum AppIconSwitcher {
    static var followsTheme: Bool {
        get { UserDefaults.standard.object(forKey: "iconFollowsTheme") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "iconFollowsTheme")
            apply()
        }
    }

    static func apply() {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return }
        let want = followsTheme ? ThemeStore.shared.current.iconName : nil
        guard app.alternateIconName != want else { return }
        app.setAlternateIconName(want) { _ in }
    }
}

/// بطاقة الثيمات في الإعدادات
struct ThemePicker: View {
    @State private var iconFollows = AppIconSwitcher.followsTheme
    @ObservedObject private var theme = ThemeStore.shared
    @ObservedObject private var plus = PlusStore.shared
    @ObservedObject private var community = CommunityStore.shared
    let openPlus: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(L("الثيم"), systemImage: "paintpalette.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                if community.canPickBonus && !plus.active {
                    Text(L("🎁 اختار ثيم هدية"))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.green)
                } else if !plus.active {
                    Text(L("الباقي لمشتركين بلس 👑"))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.gold)
                }
            }
            HStack(spacing: 8) {
                ForEach(AppTheme.allCases) { t in
                    let locked = !ThemeStore.allowed(t)
                    let on = theme.current == t
                    Button {
                        if locked && community.canPickBonus {
                            community.pickBonus(t)
                        } else if locked {
                            openPlus()
                        } else {
                            theme.set(t)
                        }
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(LinearGradient(colors: [Color(hex: t.surfaces[0]), Color(hex: t.surfaces[2])],
                                                         startPoint: .top, endPoint: .bottom))
                                Circle()
                                    .stroke(AngularGradient(colors: t.accents.map { Color(hex: $0) } + [Color(hex: t.accents[0])],
                                                            center: .center), lineWidth: 6)
                                    .frame(width: 30, height: 30)
                                    .shadow(color: Color(hex: t.accents[0]).opacity(0.6), radius: 5)
                                if locked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(5)
                                        .background(Color.black.opacity(0.55), in: Circle())
                                        .offset(x: 18, y: -18)
                                }
                            }
                            .frame(height: 58)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(on ? Color(hex: t.accents[0]) : Color.white.opacity(0.1), lineWidth: on ? 2 : 1))
                            Text(t.title)
                                .font(.system(size: 11, weight: on ? .heavy : .semibold, design: .rounded))
                                .foregroundStyle(on ? .white : Palette.text2)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            Toggle(isOn: Binding(get: { iconFollows }, set: { v in
                iconFollows = v
                AppIconSwitcher.followsTheme = v
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("أيقونة التطبيق تتبع الثيم"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(L("طفّها عشان ترجع الأيقونة الأصلية"))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Palette.text2)
                }
            }
            .tint(Palette.cyan)
            .padding(.top, 2)
        }
        .padding(16)
        .glassCard()
    }
}
