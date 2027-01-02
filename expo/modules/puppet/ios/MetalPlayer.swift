import CoreGraphics
import ImageIO
import Metal
import QuartzCore

// Vertices are in stage coordinates. The texture coordinates are atlas pixels,
// and the tint is straight ARGB. The atlas and the output are premultiplied.
private let shader = """
#include <metal_stdlib>
using namespace metal;

struct Varying {
    float4 position [[position]];
    float2 uv;
    float4 tint;
    float edge;
};

vertex Varying puppetVertex(uint id [[vertex_id]],
                            const device float2 *points [[buffer(0)]],
                            const device float2 *texels [[buffer(1)]],
                            const device uint *colors [[buffer(2)]],
                            constant float4 *params [[buffer(3)]]) {
    float2 stage = (points[id] - params[0].xy) / params[0].zw;
    uint c = colors[id];
    float4 color = float4((c >> 16) & 255, (c >> 8) & 255, c & 255, c >> 24) / 255.0;
    Varying out;
    out.position = float4(stage.x * 2 - 1, 1 - stage.y * 2, 0, 1);
    out.uv = texels[id] / params[1].xy;
    out.tint = float4(color.rgb * color.a, color.a);
    out.edge = stage.x;
    return out;
}

fragment float4 puppetFragment(Varying in [[stage_in]],
                               texture2d<float> atlas [[texture(0)]],
                               constant float &fade [[buffer(0)]]) {
    constexpr sampler sampleState(filter::linear, address::clamp_to_edge);
    float mask = fade > 0 ? saturate(min(in.edge, 1 - in.edge) / fade) : 1;
    return atlas.sample(sampleState, in.uv) * in.tint * mask;
}
"""

final class PuppetMetal {
    static let shared = PuppetMetal()
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: shader, options: nil),
              let vertex = library.makeFunction(name: "puppetVertex"),
              let fragment = library.makeFunction(name: "puppetFragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.sourceAlphaBlendFactor = .one
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }

    func texture(from url: URL) -> MTLTexture? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let w = image.width, h = image.height
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false
        )
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        let format = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let texture = device.makeTexture(descriptor: descriptor),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space, bitmapInfo: format),
              let pixels = context.data else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: pixels, bytesPerRow: w * 4)
        return texture
    }
}

// Each in-flight command owns a separate copy. Skip a draw rather than waiting
// for the GPU on the main thread. The serial queue retires frames in order.
private struct Mesh {
    let points: MTLBuffer
    let texels: MTLBuffer
    let colors: MTLBuffer
    let indices: MTLBuffer

    init?(device: MTLDevice, engine: Engine) {
        guard let points = device.makeBuffer(length: engine.vertices.count * 4, options: .storageModeShared),
              let texels = device.makeBuffer(length: engine.textures.count * 4, options: .storageModeShared),
              let colors = device.makeBuffer(length: engine.colors.count * 4, options: .storageModeShared),
              let indices = device.makeBuffer(length: engine.indices.count * 2, options: .storageModeShared) else {
            return nil
        }
        self.points = points
        self.texels = texels
        self.colors = colors
        self.indices = indices
    }

    func copy(_ engine: Engine) {
        engine.vertices.withUnsafeBytes { points.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        engine.textures.withUnsafeBytes { texels.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        engine.colors.withUnsafeBytes { colors.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        engine.indices.withUnsafeBytes { indices.contents().copyMemory(from: $0.baseAddress!, byteCount: engine.count * 2) }
    }
}

final class MetalPlayer {
    private let metal: PuppetMetal
    private let texture: MTLTexture
    private let meshes: [Mesh]
    private let available = DispatchSemaphore(value: 3)
    private var next = 0
    private var fade: Float
    let engine: Engine

    init?(metal: PuppetMetal, texture: MTLTexture, engine: Engine, fadeEnds: Bool) {
        self.metal = metal
        self.texture = texture
        self.engine = engine
        self.fade = fadeEnds ? 0.07 : 0
        meshes = (0..<3).compactMap { _ in Mesh(device: metal.device, engine: engine) }
        guard meshes.count == 3 else { return nil }
    }

    func draw(on layer: CAMetalLayer) {
        let size = layer.drawableSize
        guard size.width > 0, size.height > 0, available.wait(timeout: .now()) == .success else { return }
        let pass = MTLRenderPassDescriptor()
        guard let drawable = layer.nextDrawable(), let command = metal.queue.makeCommandBuffer() else {
            available.signal()
            return
        }
        let color = pass.colorAttachments[0]!
        color.texture = drawable.texture
        color.loadAction = .clear
        color.clearColor = MTLClearColorMake(0, 0, 0, 0)
        color.storeAction = .store
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else {
            available.signal()
            return
        }
        let mesh = meshes[next]
        next = (next + 1) % meshes.count
        mesh.copy(engine)
        let params = [
            SIMD4<Float>(Float(engine.stageX), Float(engine.stageY), Float(engine.stageWidth), Float(engine.stageHeight)),
            SIMD4<Float>(Float(texture.width), Float(texture.height), 0, 0)
        ]
        encoder.setRenderPipelineState(metal.pipeline)
        encoder.setVertexBuffer(mesh.points, offset: 0, index: 0)
        encoder.setVertexBuffer(mesh.texels, offset: 0, index: 1)
        encoder.setVertexBuffer(mesh.colors, offset: 0, index: 2)
        params.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 3) }
        encoder.setFragmentTexture(texture, index: 0)
        encoder.setFragmentBytes(&fade, length: MemoryLayout<Float>.size, index: 0)
        if engine.count > 0 {
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: engine.count, indexType: .uint16,
                                          indexBuffer: mesh.indices, indexBufferOffset: 0)
        }
        encoder.endEncoding()
        command.addCompletedHandler { [available] _ in available.signal() }
        command.present(drawable)
        command.commit()
    }
}
