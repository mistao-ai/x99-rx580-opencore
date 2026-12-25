import Foundation
import Metal

func now() -> Double { return CFAbsoluteTimeGetCurrent() }

guard let dev = MTLCreateSystemDefaultDevice() else {
    print("METAL_DEVICE: NONE")
    exit(1)
}

print("METAL_DEVICE: \(dev.name)")
print("HEADLESS: \(dev.isHeadless) LOW_POWER: \(dev.isLowPower) REMOVABLE: \(dev.isRemovable)")
print("MAX_WORKING_SET_MB: \(dev.recommendedMaxWorkingSetSize / (1024 * 1024))")
print("MAX_THREADS_PER_THREADGROUP: \(dev.maxThreadsPerThreadgroup)")

let src = """
#include <metal_stdlib>
using namespace metal;

kernel void stress_kernel(device float4 *out [[buffer(0)]],
                          constant uint &iters [[buffer(1)]],
                          uint gid [[thread_position_in_grid]]) {
    float seed = float(gid & 1023u) * 1.0e-4f;
    const float4 b = float4(0.999999f, 1.000001f, 0.999998f, 1.000002f);
    const float4 c = float4(0.000001f, 0.000000f, 0.000001f, 0.000000f);
    float4 a0 = float4(1.0f + seed, 1.0f - seed, 1.0f, 1.0f);
    float4 a1 = a0 * 1.0001f;
    float4 a2 = a0 * 0.9999f;
    float4 a3 = a0 + 0.5f;
    for (uint i = 0; i < iters; i++) {
        a0 = fma(a0, b, c);
        a1 = fma(a1, b, c);
        a2 = fma(a2, b, c);
        a3 = fma(a3, b, c);
    }
    out[gid] = a0 + a1 + a2 + a3;
}
"""

guard let lib = try? dev.makeLibrary(source: src, options: nil),
      let fn = lib.makeFunction(name: "stress_kernel"),
      let pipe = try? dev.makeComputePipelineState(function: fn),
      let queue = dev.makeCommandQueue() else {
    print("PIPELINE_SETUP: FAILED")
    exit(2)
}
print("PIPELINE_SETUP: OK maxTotalThreadsPerThreadgroup=\(pipe.maxTotalThreadsPerThreadgroup)")

let threads = 1 << 20
let iters: UInt32 = 4096
let flopsPerDispatch = Double(threads) * Double(iters) * 4.0 * 4.0 * 2.0

guard let outBuf = dev.makeBuffer(length: threads * MemoryLayout<Float>.size * 4, options: .storageModeShared) else {
    print("BUFFER_ALLOC: FAILED")
    exit(3)
}

let tg = min(pipe.maxTotalThreadsPerThreadgroup, 256)
let grid = MTLSize(width: threads / tg, height: 1, depth: 1)
let tgs = MTLSize(width: tg, height: 1, depth: 1)

let stressSeconds = 20.0
let start = now()
var dispatched = 0
var errors = 0
var lastErr = ""

while now() - start < stressSeconds {
    guard let cmd = queue.makeCommandBuffer(),
          let enc = cmd.makeComputeCommandEncoder() else {
        errors += 1
        lastErr = "command buffer / encoder creation failed"
        break
    }
    enc.setComputePipelineState(pipe)
    enc.setBuffer(outBuf, offset: 0, index: 0)
    var it = iters
    enc.setBytes(&it, length: MemoryLayout<UInt32>.size, index: 1)
    enc.dispatchThreadgroups(grid, threadsPerThreadgroup: tgs)
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()
    if cmd.status == .error {
        errors += 1
        lastErr = cmd.error?.localizedDescription ?? "unknown command buffer error"
        break
    }
    dispatched += 1
}
let elapsed = now() - start
let totalFlops = Double(dispatched) * flopsPerDispatch

print(String(format: "COMPUTE_SECONDS: %.2f", elapsed))
print("COMPUTE_DISPATCHES: \(dispatched)")
print(String(format: "COMPUTE_GFLOPS: %.1f", totalFlops / elapsed / 1e9))
print(String(format: "COMPUTE_TFLOPS: %.3f", totalFlops / elapsed / 1e12))
print("COMPUTE_ERRORS: \(errors) \(lastErr)")

let ptr = outBuf.contents().bindMemory(to: Float.self, capacity: threads * 4)
var finite = true
var sample = ""
for i in 0..<16 {
    let v = ptr[i]
    if !v.isFinite { finite = false }
    sample += String(format: "%.5f ", v)
}
print("RESULT_FINITE: \(finite)")
print("RESULT_SAMPLE: \(sample)")

// VRAM copy bandwidth test: 2 x 512MB private buffers
let vramLen = 512 * 1024 * 1024
let vramSeconds = 4.0
if let bufA = dev.makeBuffer(length: vramLen, options: .storageModePrivate),
   let bufB = dev.makeBuffer(length: vramLen, options: .storageModePrivate) {
    let t0 = now()
    var copies = 0
    var vramErr = ""
    while now() - t0 < vramSeconds {
        guard let cmd = queue.makeCommandBuffer(),
              let blit = cmd.makeBlitCommandEncoder() else {
            vramErr = "blit creation failed"
            break
        }
        blit.copy(from: bufA, sourceOffset: 0, to: bufB, destinationOffset: 0, size: vramLen)
        blit.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
        if cmd.status == .error {
            vramErr = cmd.error?.localizedDescription ?? "unknown blit error"
            break
        }
        copies += 1
    }
    let ve = now() - t0
    let bw = Double(copies) * Double(vramLen) * 2.0 / ve / 1e9
    print(String(format: "VRAM_SECONDS: %.2f", ve))
    print("VRAM_COPIES: \(copies)")
    print(String(format: "VRAM_BANDWIDTH_GBPS: %.1f", bw))
    print("VRAM_ERROR: \(vramErr)")
} else {
    print("VRAM_ALLOC: FAILED")
}

// Second verification read of compute output after VRAM test
var finite2 = true
for i in 0..<(threads * 4) {
    if !ptr[i].isFinite { finite2 = false; break }
}
print("FINAL_RESULT_ALL_FINITE: \(finite2)")

// Final device presence check
if let d2 = MTLCreateSystemDefaultDevice() {
    print("FINAL_DEVICE: \(d2.name)")
} else {
    print("FINAL_DEVICE: NONE")
}
