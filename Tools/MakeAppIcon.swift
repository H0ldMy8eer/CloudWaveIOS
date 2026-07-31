#!/usr/bin/env swift
//
//  Генератор иконки CloudWave: 1024×1024 PNG без скруглений —
//  маску-squircle накладывает сама система.
//
//  Запуск:  swift Tools/MakeAppIcon.swift CloudWave/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "AppIcon.png"

let space = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: side,
    height: side,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Не удалось создать графический контекст")
}

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1
    )
}

// Диагональный фирменный градиент: глубокий фиолетовый → сиреневый.
let backdrop = CGGradient(
    colorsSpace: space,
    colors: [rgb(0x4C1D95), rgb(0x9333EA), rgb(0xC026D3)] as CFArray,
    locations: [0, 0.55, 1]
)!
ctx.drawLinearGradient(
    backdrop,
    start: CGPoint(x: 0, y: side),
    end: CGPoint(x: side, y: 0),
    options: []
)

// Мягкое свечение сверху добавляет иконке объём.
let glow = CGGradient(
    colorsSpace: space,
    colors: [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.28),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0),
    ] as CFArray,
    locations: [0, 1]
)!
ctx.drawRadialGradient(
    glow,
    startCenter: CGPoint(x: Double(side) * 0.32, y: Double(side) * 0.78),
    startRadius: 0,
    endCenter: CGPoint(x: Double(side) * 0.32, y: Double(side) * 0.78),
    endRadius: Double(side) * 0.62,
    options: []
)

// Столбики эквалайзера — тот же мотив, что у играющего трека в списках.
let heights: [Double] = [0.30, 0.52, 0.78, 1.0, 0.78, 0.52, 0.30]
let barWidth = Double(side) * 0.072
let gap = Double(side) * 0.038
let totalWidth = Double(heights.count) * barWidth + Double(heights.count - 1) * gap
let originX = (Double(side) - totalWidth) / 2
let centerY = Double(side) / 2
let maxHeight = Double(side) * 0.46

ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.97))
for (index, factor) in heights.enumerated() {
    let height = maxHeight * factor
    let x = originX + Double(index) * (barWidth + gap)
    let rect = CGRect(x: x, y: centerY - height / 2, width: barWidth, height: height)
    let path = CGPath(
        roundedRect: rect,
        cornerWidth: barWidth / 2,
        cornerHeight: barWidth / 2,
        transform: nil
    )
    ctx.addPath(path)
    ctx.fillPath()
}

guard let image = ctx.makeImage() else { fatalError("Не удалось отрисовать изображение") }
let url = URL(fileURLWithPath: outputPath) as CFURL
guard let destination = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Не удалось открыть файл на запись: \(outputPath)")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Не удалось сохранить PNG") }
print("Иконка сохранена: \(outputPath)")
