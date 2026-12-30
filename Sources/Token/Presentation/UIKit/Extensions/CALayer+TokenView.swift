#if canImport(UIKit)
import QuartzCore

extension CALayer: TokenView {

    internal nonisolated var tokenViewRoot: TokenView? {
        nil
    }

    internal nonisolated var tokenViewParent: TokenView? {
        if let view = delegate as? TokenView {
            return view
        }

        return superlayer
    }

    internal nonisolated var tokenViewChildren: [TokenView] {
        // SwiftUI меняет слои и вне главного потока, а sublayers возвращает внутренний массив без копии.
        CATransaction.lock()
        let sublayers = sublayers
        CATransaction.unlock()

        return sublayers?.filter { !($0.delegate is TokenView) } ?? []
    }

    internal nonisolated func overrideUserInterfaceStyle(themeScheme: TokenThemeScheme) { }
}

extension CALayer {

    internal static func handleTokenViewEvents() {
        MethodSwizzler.swizzle(
            class: CALayer.self,
            originalSelector: #selector(CALayer.addSublayer(_:)),
            swizzledSelector: #selector(CALayer._addSublayer(_:))
        )

        MethodSwizzler.swizzle(
            class: CALayer.self,
            originalSelector: #selector(CALayer.insertSublayer(_:at:)),
            swizzledSelector: #selector(CALayer._insertSublayer(_:at:))
        )

        MethodSwizzler.swizzle(
            class: CALayer.self,
            originalSelector: #selector(CALayer.insertSublayer(_:above:)),
            swizzledSelector: #selector(CALayer._insertSublayer(_:above:))
        )

        MethodSwizzler.swizzle(
            class: CALayer.self,
            originalSelector: #selector(CALayer.insertSublayer(_:below:)),
            swizzledSelector: #selector(CALayer._insertSublayer(_:below:))
        )

        MethodSwizzler.swizzle(
            class: CALayer.self,
            originalSelector: #selector(CALayer.layoutSublayers),
            swizzledSelector: #selector(CALayer._layoutSublayers)
        )
    }

    private func updateThemeOnMainThread(layer: CALayer) {
        // Вне главного потока слои добавляет только асинхронный рендер SwiftUI, токенов на них нет.
        // Ждать главный поток здесь нельзя, рендер удерживает глобальный лок графа SwiftUI.
        guard Thread.isMainThread else {
            return
        }

        performSelector(
            onMainThread: #selector(updateTheme),
            with: nil,
            waitUntilDone: true
        )
    }

    @MainActor
    @objc
    private dynamic func updateTheme() {
        tokenViewManager.updateTheme()
    }

    @objc
    private dynamic func _addSublayer(_ layer: CALayer) {
        if let frontLayer {
            _insertSublayer(layer, below: frontLayer)
        } else {
            _addSublayer(layer)
        }

        if layer.tokenViewParent === self {
            updateThemeOnMainThread(layer: layer)
        }
    }

    @objc
    private dynamic func _insertSublayer(_ layer: CALayer, at index: UInt32) {
        if let frontLayer, index == sublayers?.count ?? .zero {
            _insertSublayer(layer, below: frontLayer)
        } else if let backLayer, index == .zero {
            _insertSublayer(layer, above: backLayer)
        } else {
            _insertSublayer(layer, at: index)
        }

        if layer.tokenViewParent === self {
            updateThemeOnMainThread(layer: layer)
        }
    }

    @objc
    private dynamic func _insertSublayer(_ layer: CALayer, above sublayer: CALayer?) {
        if let frontLayer, frontLayer === sublayer {
            _insertSublayer(layer, below: frontLayer)
        } else {
            _insertSublayer(layer, above: sublayer)
        }

        if layer.tokenViewParent === self {
            updateThemeOnMainThread(layer: layer)
        }
    }

    @objc
    private dynamic func _insertSublayer(_ layer: CALayer, below sublayer: CALayer?) {
        if let backLayer, backLayer === sublayer {
            _insertSublayer(layer, above: backLayer)
        } else {
            _insertSublayer(layer, below: sublayer)
        }

        if layer.tokenViewParent === self {
            updateThemeOnMainThread(layer: layer)
        }
    }

    @objc
    private dynamic func _layoutSublayers() {
        _layoutSublayers()

        frontLayer?.frame = bounds
        backLayer?.frame = bounds

        if !(superlayer is TokenShapeLayer) {
            maskLayer?.frame = bounds
        }
    }
}
#endif
