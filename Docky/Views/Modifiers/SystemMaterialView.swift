//
//  SystemMaterialView.swift
//  Docky
//
//  Renders one of the system's CoreMaterial recipes (the
//  `.materialrecipe` files in CoreMaterial.framework/Resources) through
//  the private `MTMaterialLayer`, a CABackdropLayer subclass that builds
//  the blur, saturation and luminance filters from the recipe itself.
//  The pre-Liquid Glass Dock drew its background with the `dockLight` /
//  `dockDark` recipes, which macOS 26+ still ships, so themes can bring
//  that exact material back.
//
//  Private API: if the framework or class is missing, nothing renders
//  and the chrome falls back to no material instead of crashing.
//

import AppKit
import SwiftUI

struct SystemMaterial: NSViewRepresentable {
    var cornerRadius: CGFloat
    var lightRecipe: String
    var darkRecipe: String
    /// Inside border drawn plus-lighter over the material, 0 for none.
    var hairlineWidth: CGFloat = 0

    func makeNSView(context: Context) -> SystemMaterialView {
        SystemMaterialView()
    }

    func updateNSView(_ view: SystemMaterialView, context: Context) {
        view.cornerRadius = cornerRadius
        view.hairlineWidth = hairlineWidth
        view.lightRecipe = lightRecipe
        view.darkRecipe = darkRecipe
        view.applyRecipe()
    }
}

final class SystemMaterialView: NSView {
    private static let coreMaterial = Bundle(path: "/System/Library/PrivateFrameworks/CoreMaterial.framework")
    /// How far the material reaches past the mask. The material darkens
    /// along its own boundary, so that boundary has to sit outside the
    /// visible shape.
    private static let overscan: CGFloat = 4

    var lightRecipe = ""
    var darkRecipe = ""
    var cornerRadius: CGFloat = 0 { didSet { needsLayout = true } }
    var hairlineWidth: CGFloat = 0 { didSet { needsLayout = true } }
    /// Masks material and hairline together. Clipping each one on its own
    /// (masksToBounds, or a SwiftUI overlay) lets plus-lighter add the
    /// partial alphas of both on curved edges, which leaves a dark
    /// half-bright ring around the corners.
    private let shape: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = .black
        layer.cornerCurve = .continuous
        return layer
    }()
    /// Sketch's 10% plus-lighter inside border, the same in light and dark.
    private let hairline: CALayer = {
        let layer = CALayer()
        layer.borderColor = CGColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)
        layer.cornerCurve = .continuous
        layer.compositingFilter = "plusL"
        return layer
    }()
    private let material: CALayer? = {
        coreMaterial?.load()
        return (NSClassFromString("MTMaterialLayer") as? CALayer.Type)?.init()
    }()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.mask = shape
        if let material { layer?.addSublayer(material) }
        layer?.addSublayer(hairline)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not available") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        material?.frame = bounds.insetBy(dx: -Self.overscan, dy: -Self.overscan)
        shape.frame = bounds
        shape.cornerRadius = cornerRadius
        // Reaches past the mask so only the mask anti-aliases the outer edge.
        hairline.frame = bounds.insetBy(dx: -hairlineWidth, dy: -hairlineWidth)
        hairline.cornerRadius = cornerRadius + hairlineWidth
        hairline.borderWidth = 2 * hairlineWidth
        CATransaction.commit()
    }

    // Recipes are per appearance, so swap when light/dark mode flips.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyRecipe()
    }

    func applyRecipe() {
        let selector = NSSelectorFromString("setRecipeName:fromBundle:")
        guard let material, material.responds(to: selector) else { return }
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        material.perform(selector, with: isDark ? darkRecipe : lightRecipe, with: Self.coreMaterial)
    }
}
