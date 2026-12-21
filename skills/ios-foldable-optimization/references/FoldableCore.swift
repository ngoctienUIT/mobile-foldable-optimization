import Combine
import SwiftUI
import UIKit

public enum WindowWidthClass: Equatable {
    case compact, medium, expanded
}

public enum WindowHeightClass: Equatable {
    case compact, medium, expanded
}

public enum DeviceFoldPosture: Equatable {
    case flat, bookHalfOpened, tabletopHalfOpened
}

public enum NavigationRailEdge: String, Equatable {
    case left, right
}

public enum HingeStatus: String, Equatable {
    case unknown, closed, partiallyOpen, fullyOpen
}

public struct FoldRegion: Equatable {
    public let isDivision: Bool
    public let isActive: Bool
    public let rect: CGRect

    public init(isDivision: Bool, isActive: Bool, rect: CGRect) {
        self.isDivision = isDivision
        self.isActive = isActive
        self.rect = rect
    }

    public var isUsable: Bool {
        isActive && rect.width > 0 && rect.height > 0
    }
}

public struct FoldGeometry: Equatable {
    public static let empty = FoldGeometry()

    public let hingeStatus: HingeStatus
    public let regions: [FoldRegion]
    public let verticalBarEdge: NavigationRailEdge?
    public let isLogicalBarEdge: Bool
    public let cameraEdge: NavigationRailEdge?

    public init(
        hingeStatus: HingeStatus = .unknown,
        regions: [FoldRegion] = [],
        verticalBarEdge: NavigationRailEdge? = nil,
        isLogicalBarEdge: Bool = true,
        cameraEdge: NavigationRailEdge? = nil
    ) {
        self.hingeStatus = hingeStatus
        self.regions = regions
        self.verticalBarEdge = verticalBarEdge
        self.isLogicalBarEdge = isLogicalBarEdge
        self.cameraEdge = cameraEdge
    }

    public var isSupported: Bool { hingeStatus != .unknown }

    public func verticalBarEdge(for layoutDirection: LayoutDirection) -> NavigationRailEdge? {
        guard let edge = verticalBarEdge else { return nil }
        if !isLogicalBarEdge || layoutDirection == .leftToRight { return edge }
        return edge == .left ? .right : .left
    }

    public var hasFold: Bool {
        isSupported || !regions.isEmpty || verticalBarEdge != nil
    }

    public func separatingVerticalFeature(in size: CGSize) -> FoldRegion? {
        splitFeature(in: size, vertical: true)
    }

    public func separatingHorizontalFeature(in size: CGSize) -> FoldRegion? {
        splitFeature(in: size, vertical: false)
    }

    public func posture(in size: CGSize) -> DeviceFoldPosture {
        if hingeStatus == .partiallyOpen {
            if separatingVerticalFeature(in: size) != nil { return .bookHalfOpened }
            if separatingHorizontalFeature(in: size) != nil { return .tabletopHalfOpened }
        }
        return .flat
    }

    private func splitFeature(in size: CGSize, vertical: Bool) -> FoldRegion? {
        guard hingeStatus == .partiallyOpen else { return nil }
        for region in regions where region.isDivision && region.isUsable {
            let isVertical = region.rect.width < region.rect.height
            guard isVertical == vertical else { continue }
            let span = vertical ? region.rect.height : region.rect.width
            let axis = vertical ? size.height : size.width
            if axis > 0 && span >= axis * 0.5 { return region }
        }
        return nil
    }
}

public struct PaneConfinement: Equatable {
    public let leftInset: CGFloat
    public let rightInset: CGFloat
    public let paneWidth: CGFloat
    public let useRightPane: Bool
    public let remainingRegions: [FoldRegion]
}

public enum FoldableBreakpoints {
    public static let compactWidthMax: CGFloat = 600
    public static let mediumWidthMax: CGFloat = 840
    public static let largeWidthMin: CGFloat = 1200
    public static let compactHeightMax: CGFloat = 500
    public static let maxSlabLandscapeHeight: CGFloat = 450
    public static let expandedHeightMin: CGFloat = 780
    public static let minRailLandscapeWidth: CGFloat = 480
    public static let minStatusStripWidth: CGFloat = 24
    public static let symmetricInsetTolerance: CGFloat = 4

    public static let phoneReferenceWidth: CGFloat = 393
    public static let minReferenceWidth: CGFloat = 300
    public static let maxReferenceWidth: CGFloat = 420

    public static let maxContentWidth: CGFloat = 720
    public static let maxReadingWidth: CGFloat = 560
    public static let maxListWidth: CGFloat = 640
    public static let maxDialogWidth: CGFloat = 440
    public static let maxBottomSheetWidth: CGFloat = 480
    public static let maxPaneWidth: CGFloat = 440
    public static let paneGap: CGFloat = 24
    public static let twoColumnMinWidth: CGFloat = 720
    public static let navigationRailWidth: CGFloat = 72
    public static let minPaneWidth: CGFloat = 240

    public static func widthClass(of width: CGFloat) -> WindowWidthClass {
        if width < compactWidthMax { return .compact }
        if width < mediumWidthMax { return .medium }
        return .expanded
    }

    public static func heightClass(of height: CGFloat) -> WindowHeightClass {
        if height < compactHeightMax { return .compact }
        if height < expandedHeightMin { return .medium }
        return .expanded
    }

    public static func referenceMobileWidth(for size: CGSize) -> CGFloat {
        min(max(min(size.width, size.height * 0.62), minReferenceWidth), maxReferenceWidth)
    }

    public static func scale(for size: CGSize) -> CGFloat {
        referenceMobileWidth(for: size) / phoneReferenceWidth
    }

    public static func centeredInset(for width: CGFloat, cap: CGFloat, minInset: CGFloat = 16) -> CGFloat {
        max(minInset, (width - cap) / 2)
    }

    public static func isTwoPane(_ size: CGSize) -> Bool {
        size.width >= compactWidthMax
    }

    public static func isSidePane(_ size: CGSize) -> Bool {
        size.width >= mediumWidthMax || (size.width >= compactWidthMax && size.width > size.height)
    }

    /// Portrait iPads and unfolded foldables stay single-column by default.
    public static func isTwoColumn(_ size: CGSize, horizontalInset: CGFloat = 0) -> Bool {
        let usable = max(0, size.width - horizontalInset)
        return size.width > size.height && usable >= twoColumnMinWidth
    }

    public static func supportsUpsideDownRotation(_ size: CGSize) -> Bool {
        min(size.width, size.height) >= compactWidthMax
    }

    public static func isSlabPhone(_ size: CGSize) -> Bool {
        let shortest = min(size.width, size.height)
        let longest = max(size.width, size.height)
        return shortest > 0 && (shortest < maxSlabLandscapeHeight || (longest / shortest) > 1.7)
    }

    public static func isSymmetricHorizontalCutout(leftInset: CGFloat, rightInset: CGFloat) -> Bool {
        leftInset >= minStatusStripWidth &&
            rightInset >= minStatusStripWidth &&
            abs(leftInset - rightInset) < symmetricInsetTolerance
    }

    public static func statusStripEdge(leftInset: CGFloat, rightInset: CGFloat) -> NavigationRailEdge? {
        let hasLeft = leftInset >= minStatusStripWidth
        let hasRight = rightInset >= minStatusStripWidth
        if hasLeft && !hasRight { return .left }
        if hasRight && !hasLeft { return .right }
        if hasLeft && hasRight && abs(leftInset - rightInset) >= symmetricInsetTolerance {
            return leftInset > rightInset ? .left : .right
        }
        return nil
    }

    public static func navigationRailEdge(
        for size: CGSize,
        leftInset: CGFloat = 0,
        rightInset: CGFloat = 0,
        preferredEdge: NavigationRailEdge? = nil,
        hasFold: Bool = false,
        cameraEdge: NavigationRailEdge? = nil
    ) -> NavigationRailEdge? {
        let stripEdge = statusStripEdge(leftInset: leftInset, rightInset: rightInset)
        let isCompactLandscape = size.width > size.height &&
            heightClass(of: size.height) == .compact &&
            size.width >= minRailLandscapeWidth
        let isLandscapeRail = size.width > size.height &&
            (size.width >= compactWidthMax || isCompactLandscape)

        if isLandscapeRail {
            let isSlabLandscape = !hasFold &&
                heightClass(of: size.height) == .compact &&
                size.height < maxSlabLandscapeHeight &&
                size.width >= minRailLandscapeWidth
            if isSlabLandscape {
                guard let camera = cameraEdge else { return .right }
                return camera == .left ? .right : .left
            }
            if let columnEdge = preferredEdge ?? stripEdge { return columnEdge }
            return cameraEdge == .right ? .left : .right
        }

        if size.width < maxSlabLandscapeHeight || heightClass(of: size.height) == .expanded {
            return nil
        }
        return preferredEdge ?? stripEdge
    }

    public static func isCenteredOcclusion(_ frame: CGRect, in bounds: CGRect) -> Bool {
        guard bounds.width > 0 else { return false }
        return abs(frame.midX - bounds.midX) <= bounds.width * 0.15
    }

    public static func resolvePaneConfinement(
        windowSize: CGSize,
        leftInset: CGFloat = 0,
        rightInset: CGFloat = 0,
        geometry: FoldGeometry
    ) -> PaneConfinement? {
        guard let feature = geometry.separatingVerticalFeature(in: windowSize) else { return nil }
        let rightWidth = max(0, windowSize.width - feature.rect.maxX)
        let leftWidth = max(0, feature.rect.minX)
        let rightUsable = max(0, rightWidth - rightInset)
        let leftUsable = max(0, leftWidth - leftInset)
        let useRight = rightUsable >= leftUsable
        let paneWidth = useRight ? rightWidth : leftWidth
        let usablePaneWidth = useRight ? rightUsable : leftUsable
        guard usablePaneWidth >= minPaneWidth else { return nil }

        let shiftX = useRight ? feature.rect.maxX : 0
        let remaining = geometry.regions.compactMap { region -> FoldRegion? in
            if region == feature { return nil }
            let shifted = region.rect.offsetBy(dx: -shiftX, dy: 0)
            if shifted.maxX < 0 || shifted.minX > paneWidth { return nil }
            return FoldRegion(isDivision: region.isDivision, isActive: region.isActive, rect: shifted)
        }
        return PaneConfinement(
            leftInset: useRight ? feature.rect.maxX : 0,
            rightInset: useRight ? 0 : max(0, windowSize.width - feature.rect.minX),
            paneWidth: paneWidth,
            useRightPane: useRight,
            remainingRegions: remaining
        )
    }
}

public enum FoldableOrientationPolicy {
    /// Reads the physical screen bounds of the active window scene, never the
    /// current multi-window size, so Split View and Stage Manager never lock rotation.
    @MainActor
    public static func supportedOrientations(for windowScene: UIWindowScene?) -> UIInterfaceOrientationMask {
        let size = windowScene?.screen.bounds.size ?? CGSize(width: 393, height: 852)
        return FoldableBreakpoints.supportsUpsideDownRotation(size) ? .all : .allButUpsideDown
    }
}

public enum FoldableMotion {
    public static let layoutDuration: Double = 0.28
    public static let chromeDuration: Double = 0.24
    public static let contentSwitchDuration: Double = 0.22

    public static func duration(reduceMotion: Bool, normal: Double = layoutDuration) -> Double {
        reduceMotion ? 0 : normal
    }

    public static func quantizedCacheExtent(
        logicalSize: CGFloat,
        scale: CGFloat,
        step: Int = 128,
        maxExtent: Int? = nil
    ) -> Int? {
        guard logicalSize.isFinite, logicalSize > 0, scale.isFinite, scale > 0 else { return nil }
        let safeStep = max(1, step)
        let raw = Int(ceil(logicalSize * scale))
        let bucket = ((raw + safeStep - 1) / safeStep) * safeStep
        let clamped = maxExtent.map { min(bucket, $0) } ?? bucket
        return max(1, clamped)
    }
}

@MainActor
private final class FoldGeometryObserverView: UIView {
    var onLayout: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        onLayout?()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onLayout?()
    }
}

@MainActor
public final class FoldGeometryMonitor: ObservableObject {
    @Published public private(set) var geometry: FoldGeometry = .empty

    private weak var observedView: UIView?
    private var observerView: FoldGeometryObserverView?
    private var hingeInteraction: AnyObject?
    private var traitRegistration: Any?
    private var hingeStatus: HingeStatus = .unknown
    private var lastGeometry: FoldGeometry?

    public init() {}

    public func attach(to view: UIView) {
        if let current = observedView, current === view, observerView != nil { return }
        detach()
        observedView = view

        let observer = FoldGeometryObserverView(frame: view.bounds)
        observerView = observer
        view.addSubview(observer)

        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            let interaction = UIHingeInteraction { [weak self] _, update in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let status = update.hinge.map { Self.status(from: $0.status) } ?? .unknown
                    guard status != self.hingeStatus else { return }
                    self.hingeStatus = status
                    self.observerView?.setNeedsLayout()
                    self.updateSnapshot()
                }
            }
            observer.addInteraction(interaction)
            hingeInteraction = interaction

            traitRegistration = observer.registerForTraitChanges(
                UITraitCollection.systemTraitsAffectingVerticalBarEdge
            ) { [weak self] (_: FoldGeometryObserverView, _) in
                MainActor.assumeIsolated { self?.updateSnapshot() }
            }
        }
        #endif

        observer.onLayout = { [weak self] in self?.updateSnapshot() }
        observer.setNeedsLayout()
        updateSnapshot()
    }

    public func detach() {
        if let observer = observerView {
            if let interaction = hingeInteraction as? UIInteraction {
                observer.removeInteraction(interaction)
            }
            if #available(iOS 17.0, *),
               let registration = traitRegistration as? UITraitChangeRegistration {
                observer.unregisterForTraitChanges(registration)
            }
            observer.onLayout = nil
            observer.removeFromSuperview()
        }
        hingeInteraction = nil
        traitRegistration = nil
        observerView = nil
        observedView = nil
        hingeStatus = .unknown
        lastGeometry = nil
    }

    private func updateSnapshot() {
        guard let view = observerView else { return }
        var regions: [FoldRegion] = []
        var hasDivisionRegion = false
        var occlusionEdge: NavigationRailEdge?
        var traitEdge: NavigationRailEdge?

        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            traitEdge = Self.edge(from: view.traitCollection.verticalBarEdge)
            let kinds: [(UIView.ReservedRegion.Kind, Bool)] = [(.division, true), (.occlusion, false)]
            for (kind, isDivision) in kinds {
                for region in view.reservedRegions(kind: kind, options: [.includeInactive]) {
                    let frame = region.frame
                    if isDivision, frame.width > 0 || frame.height > 0 {
                        hasDivisionRegion = true
                    } else if !isDivision, region.isActive, frame.width > 0, frame.height > 0,
                              !FoldableBreakpoints.isCenteredOcclusion(frame, in: view.bounds),
                              occlusionEdge == nil {
                        occlusionEdge = frame.midX >= view.bounds.midX ? .right : .left
                    }
                    regions.append(FoldRegion(isDivision: isDivision, isActive: region.isActive, rect: frame))
                }
            }
        }
        #endif

        let stripEdge = FoldableBreakpoints.statusStripEdge(
            leftInset: view.safeAreaInsets.left,
            rightInset: view.safeAreaInsets.right
        )
        let isDuoDevice = UIDevice.current.userInterfaceIdiom == .phone &&
            !FoldableBreakpoints.isSlabPhone(view.bounds.size) &&
            (hingeStatus != .unknown || hasDivisionRegion || stripEdge != nil ||
                min(view.bounds.width, view.bounds.height) >= 450)

        let next: FoldGeometry
        if isDuoDevice {
            let barEdge = stripEdge ?? occlusionEdge ?? traitEdge
            let isLogical = (stripEdge == nil && occlusionEdge == nil && traitEdge != nil)
            next = FoldGeometry(
                hingeStatus: hingeStatus,
                regions: regions,
                verticalBarEdge: barEdge,
                isLogicalBarEdge: isLogical
            )
        } else if UIDevice.current.userInterfaceIdiom == .phone, view.bounds.width > view.bounds.height {
            let camera: NavigationRailEdge? = switch view.window?.windowScene?.interfaceOrientation {
            case .landscapeLeft: .right
            case .landscapeRight: .left
            default: occlusionEdge
            }
            next = FoldGeometry(cameraEdge: camera)
        } else {
            next = .empty
        }

        if next != lastGeometry {
            lastGeometry = next
            geometry = next
        }
    }

    #if compiler(>=6.4)
    @available(iOS 27.1, *)
    private static func status(from status: UIHinge.Status) -> HingeStatus {
        switch status {
        case .closed: return .closed
        case .partiallyOpen: return .partiallyOpen
        case .fullyOpen: return .fullyOpen
        default: return .unknown
        }
    }

    @available(iOS 27.1, *)
    private static func edge(from edge: UIVerticalBarEdge) -> NavigationRailEdge? {
        switch edge {
        case .leading: return .left
        case .trailing: return .right
        default: return nil
        }
    }
    #endif
}

private struct FoldGeometryKey: EnvironmentKey {
    static let defaultValue: FoldGeometry = .empty
}

public extension EnvironmentValues {
    var foldGeometry: FoldGeometry {
        get { self[FoldGeometryKey.self] }
        set { self[FoldGeometryKey.self] = newValue }
    }
}

private struct FoldObserverHost: UIViewRepresentable {
    let monitor: FoldGeometryMonitor

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let container = uiView.window?.rootViewController?.view ?? uiView.superview {
            monitor.attach(to: container)
        }
    }
}

public struct FoldableRootView<Content: View>: View {
    @StateObject private var monitor = FoldGeometryMonitor()
    private let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        content()
            .environment(\.foldGeometry, monitor.geometry)
            .background(FoldObserverHost(monitor: monitor).allowsHitTesting(false))
    }
}

public struct FoldPaneConfiner<Content: View>: View {
    @Environment(\.foldGeometry) private var foldGeometry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    private let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        GeometryReader { proxy in
            // Hinge rects are physical window coordinates. `proxy.size` leaves
            // out the safe area and `.leading` mirrors in RTL, so undo both.
            let isRTL = layoutDirection == .rightToLeft
            let safe = proxy.safeAreaInsets
            let safeLeft = isRTL ? safe.trailing : safe.leading
            let safeRight = isRTL ? safe.leading : safe.trailing
            let confinement = FoldableBreakpoints.resolvePaneConfinement(
                windowSize: CGSize(
                    width: proxy.size.width + safeLeft + safeRight,
                    height: proxy.size.height + safe.top + safe.bottom
                ),
                leftInset: safeLeft,
                rightInset: safeRight,
                geometry: foldGeometry
            )
            let padLeft = max(0, (confinement?.leftInset ?? 0) - safeLeft)
            let padRight = max(0, (confinement?.rightInset ?? 0) - safeRight)
            let scopedGeometry = confinement.map {
                FoldGeometry(
                    hingeStatus: foldGeometry.hingeStatus,
                    regions: $0.remainingRegions,
                    verticalBarEdge: foldGeometry.verticalBarEdge,
                    isLogicalBarEdge: foldGeometry.isLogicalBarEdge,
                    cameraEdge: foldGeometry.cameraEdge
                )
            } ?? foldGeometry

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.leading, isRTL ? padRight : padLeft)
                .padding(.trailing, isRTL ? padLeft : padRight)
                .environment(\.foldGeometry, scopedGeometry)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: FoldableMotion.layoutDuration),
                    value: confinement
                )
        }
    }
}

public struct ResponsiveContentBody<Content: View>: View {
    private let maxWidth: CGFloat
    private let content: (CGFloat) -> Content

    public init(
        maxWidth: CGFloat = FoldableBreakpoints.maxReadingWidth,
        @ViewBuilder content: @escaping (CGFloat) -> Content
    ) {
        self.maxWidth = maxWidth
        self.content = content
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content(proxy.size.height)
                    .frame(maxWidth: maxWidth)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
    }
}

/// UIKit helper to confine a `UILayoutGuide` to the larger usable side of a
/// vertical separating hinge.
@MainActor
public final class FoldablePaneLayoutHelper {
    public let guide = UILayoutGuide()
    private var leftConstraint: NSLayoutConstraint?
    private var rightConstraint: NSLayoutConstraint?

    public init() {}

    public func install(in view: UIView) {
        view.addLayoutGuide(guide)
        // Physical anchors: the hinge does not move in RTL.
        let left = guide.leftAnchor.constraint(equalTo: view.leftAnchor)
        let right = guide.rightAnchor.constraint(equalTo: view.rightAnchor)
        leftConstraint = left
        rightConstraint = right
        NSLayoutConstraint.activate([
            guide.topAnchor.constraint(equalTo: view.topAnchor),
            guide.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            left,
            right,
        ])
    }

    public func update(in view: UIView, geometry: FoldGeometry) {
        let confinement = FoldableBreakpoints.resolvePaneConfinement(
            windowSize: view.bounds.size,
            leftInset: view.safeAreaInsets.left,
            rightInset: view.safeAreaInsets.right,
            geometry: geometry
        )
        leftConstraint?.constant = confinement?.leftInset ?? 0
        rightConstraint?.constant = -(confinement?.rightInset ?? 0)
    }
}
