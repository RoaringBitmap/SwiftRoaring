import Foundation
import XCTest
@testable import SwiftRoaring

///
/// Covers the inplace operations whose second operand is a serialized bitmap.
///
class portableInPlaceTests: XCTestCase {

    private struct Operation32 {
        let name: String
        let onBitmap: (RoaringBitmap, RoaringBitmap) -> Void
        let onBytes: (RoaringBitmap, [UInt8]) -> Int?
        let onData: (RoaringBitmap, Data) -> Int?
        let onBuffer: (RoaringBitmap, UnsafeRawBufferPointer) -> Int?
    }

    private struct Operation64 {
        let name: String
        let onBitmap: (Roaring64Bitmap, Roaring64Bitmap) -> Void
        let onBytes: (Roaring64Bitmap, [UInt8]) -> Int?
        let onData: (Roaring64Bitmap, Data) -> Int?
        let onBuffer: (Roaring64Bitmap, UnsafeRawBufferPointer) -> Int?
    }

    private let operations32 = [
        Operation32(name: "or", onBitmap: { $0.formUnion($1) }, onBytes: { $0.formUnion(portableBytes: $1) },
                    onData: { $0.formUnion(portableBytes: $1) }, onBuffer: { $0.formUnion(portableBytes: $1) }),
        Operation32(name: "and", onBitmap: { $0.formIntersection($1) }, onBytes: { $0.formIntersection(portableBytes: $1) },
                    onData: { $0.formIntersection(portableBytes: $1) }, onBuffer: { $0.formIntersection(portableBytes: $1) }),
        Operation32(name: "andnot", onBitmap: { $0.subtract($1) }, onBytes: { $0.subtract(portableBytes: $1) },
                    onData: { $0.subtract(portableBytes: $1) }, onBuffer: { $0.subtract(portableBytes: $1) }),
        Operation32(name: "xor", onBitmap: { $0.formSymmetricDifference($1) },
                    onBytes: { $0.formSymmetricDifference(portableBytes: $1) },
                    onData: { $0.formSymmetricDifference(portableBytes: $1) },
                    onBuffer: { $0.formSymmetricDifference(portableBytes: $1) })
    ]

    private let operations64 = [
        Operation64(name: "or", onBitmap: { $0.formUnion($1) }, onBytes: { $0.formUnion(portableBytes: $1) },
                    onData: { $0.formUnion(portableBytes: $1) }, onBuffer: { $0.formUnion(portableBytes: $1) }),
        Operation64(name: "and", onBitmap: { $0.formIntersection($1) }, onBytes: { $0.formIntersection(portableBytes: $1) },
                    onData: { $0.formIntersection(portableBytes: $1) }, onBuffer: { $0.formIntersection(portableBytes: $1) }),
        Operation64(name: "andnot", onBitmap: { $0.subtract($1) }, onBytes: { $0.subtract(portableBytes: $1) },
                    onData: { $0.subtract(portableBytes: $1) }, onBuffer: { $0.subtract(portableBytes: $1) }),
        Operation64(name: "xor", onBitmap: { $0.formSymmetricDifference($1) },
                    onBytes: { $0.formSymmetricDifference(portableBytes: $1) },
                    onData: { $0.formSymmetricDifference(portableBytes: $1) },
                    onBuffer: { $0.formSymmetricDifference(portableBytes: $1) })
    ]

    /// Empty, array, bitset, run and mixed containers, with equal and disjoint keys.
    private func samples32() -> [RoaringBitmap] {
        let runs = RoaringBitmap()
        runs.add(UInt64(1_000)..<UInt64(60_000))
        runs.add(UInt64(196_608)..<UInt64(200_000))
        _ = runs.runOptimize()
        let full = RoaringBitmap()
        full.add(UInt64(0)..<UInt64(131_072))
        _ = full.runOptimize()
        let mixed = RoaringBitmap(range: 65_536..<131_072, step: 3)
        mixed.add(UInt64(131_072)..<UInt64(140_000))
        mixed.add(7)
        mixed.add(200_000)
        mixed.add(UInt32.max)
        _ = mixed.runOptimize()
        return [
            RoaringBitmap(),
            RoaringBitmap([1, 2, 3, 1_000, 65_535]),
            RoaringBitmap(range: 0..<65_536, step: 100),
            RoaringBitmap(range: 0..<200_000, step: 3),
            RoaringBitmap(range: 1_000_000..<1_200_000, step: 2),
            runs, full, mixed
        ]
    }

    /// The 32-bit samples, at the bottom of the range and straddling high keys.
    private func samples64() -> [Roaring64Bitmap] {
        return samples32().flatMap { sample -> [Roaring64Bitmap] in
            let low = Roaring64Bitmap(sample)
            let high = low.addOffset(5 << 32)
            return [low, high, low.union(high)]
        }
    }

    private func check(_ a: RoaringBitmap, _ b: RoaringBitmap, line: UInt = #line) {
        let bytes = b.portableSerialize()
        for operation in operations32 {
            let expected = a.copy()
            operation.onBitmap(expected, b)

            let actual = a.copy()
            XCTAssertEqual(operation.onBytes(actual, bytes), bytes.count, operation.name, line: line)
            XCTAssertEqual(actual, expected, operation.name, line: line)
            XCTAssertNil(actual.internalValidate(), operation.name, line: line)

            // One byte off alignment, with bytes after the bitmap.
            let shifted: [UInt8] = [0xff] + bytes + [1, 2, 3]
            let unaligned = a.copy()
            let read = shifted.withUnsafeBytes {
                operation.onBuffer(unaligned, UnsafeRawBufferPointer(rebasing: $0[1...]))
            }
            XCTAssertEqual(read, bytes.count, operation.name, line: line)
            XCTAssertEqual(unaligned, expected, operation.name, line: line)
        }
    }

    private func check(_ a: Roaring64Bitmap, _ b: Roaring64Bitmap, line: UInt = #line) {
        let bytes = b.portableSerialize()
        for operation in operations64 {
            let expected = a.copy()
            operation.onBitmap(expected, b)

            let actual = a.copy()
            XCTAssertEqual(operation.onBytes(actual, bytes), bytes.count, operation.name, line: line)
            XCTAssertEqual(actual, expected, operation.name, line: line)
            XCTAssertNil(actual.internalValidate(), operation.name, line: line)

            let shifted: [UInt8] = [0xff] + bytes + [1, 2, 3]
            let unaligned = a.copy()
            let read = shifted.withUnsafeBytes {
                operation.onBuffer(unaligned, UnsafeRawBufferPointer(rebasing: $0[1...]))
            }
            XCTAssertEqual(read, bytes.count, operation.name, line: line)
            XCTAssertEqual(unaligned, expected, operation.name, line: line)
        }
    }

    func testMatchesDeserializedOperand() {
        for a in samples32() {
            for b in samples32() { check(a, b) }
        }
        for a in samples64() {
            for b in samples64() { check(a, b) }
        }
    }

    func testOwnSerialization() {
        for a in samples32() { check(a, a) }
        for a in samples64() { check(a, a) }
    }

    func testData() {
        let a: RoaringBitmap = [1, 2, 3]
        let bytes = Data(RoaringBitmap([2, 3, 4]).portableSerialize())
        let results = operations32.map { operation -> [UInt32] in
            let r = a.copy()
            XCTAssertEqual(operation.onData(r, bytes), bytes.count)
            return r.toArray()
        }
        XCTAssertEqual(results, [[1, 2, 3, 4], [2, 3], [1], [1, 4]])

        let a64: Roaring64Bitmap = [1, 2, 1 << 40]
        let bytes64 = Data(Roaring64Bitmap([2, 1 << 40, 1 << 41]).portableSerialize())
        let results64 = operations64.map { operation -> [UInt64] in
            let r = a64.copy()
            XCTAssertEqual(operation.onData(r, bytes64), bytes64.count)
            return r.toArray()
        }
        XCTAssertEqual(results64, [[1, 2, 1 << 40, 1 << 41], [2, 1 << 40], [1], [1, 1 << 41]])
    }

    func testConcatenatedBitmaps() {
        let bytes = RoaringBitmap([1, 2]).portableSerialize() + RoaringBitmap([3]).portableSerialize()
        let r = RoaringBitmap()
        var position = 0
        bytes.withUnsafeBytes { raw in
            while position < raw.count,
                  let read = r.formUnion(portableBytes: UnsafeRawBufferPointer(rebasing: raw[position...])) {
                position += read
            }
        }
        XCTAssertEqual(position, bytes.count)
        XCTAssertEqual(r.toArray(), [1, 2, 3])
    }

    func testCopyOnWrite() {
        let a = RoaringBitmap(range: 0..<200_000, step: 3)
        a.copyOnWrite = true
        let bytes = RoaringBitmap(range: 0..<200_000, step: 2).portableSerialize()
        for operation in operations32 {
            let shared = a.copy()
            let before = a.toArray()
            XCTAssertEqual(operation.onBytes(shared, bytes), bytes.count, operation.name)
            XCTAssertEqual(a.toArray(), before, operation.name)
            XCTAssertNil(shared.internalValidate(), operation.name)
            XCTAssertTrue(shared.copyOnWrite, operation.name)
        }
    }

    /// Puts the last two values of a final array container in the wrong order:
    /// the bytes still deserialize, but not to a valid bitmap.
    private func swappingLastValues(_ bytes: [UInt8]) -> [UInt8] {
        var bytes = bytes
        bytes.swapAt(bytes.count - 4, bytes.count - 2)
        bytes.swapAt(bytes.count - 3, bytes.count - 1)
        return bytes
    }

    func testInvalidBytes() {
        let a = RoaringBitmap(range: 0..<200_000, step: 3)
        let a64 = Roaring64Bitmap(a)
        let small = RoaringBitmap([1, 2, 3, 70_000])
        let bytes = small.portableSerialize()
        let bytes64 = Roaring64Bitmap(small).portableSerialize()

        var invalid = (0..<bytes.count).map { Array(bytes.prefix($0)) }
        invalid.append(swappingLastValues(RoaringBitmap([1, 2, 3]).portableSerialize()))
        invalid.append([UInt8](repeating: 0xff, count: 64))
        var invalid64 = (0..<bytes64.count).map { Array(bytes64.prefix($0)) }
        invalid64.append(swappingLastValues(Roaring64Bitmap([1, 2, 3]).portableSerialize()))
        invalid64.append([UInt8](repeating: 0xff, count: 64))

        for operation in operations32 {
            let r = a.copy()
            for input in invalid { XCTAssertNil(operation.onBytes(r, input), operation.name) }
            XCTAssertNil(operation.onData(r, Data()), operation.name)
            XCTAssertNil(operation.onBuffer(r, UnsafeRawBufferPointer(start: nil, count: 0)), operation.name)
            XCTAssertEqual(r, a, operation.name)
        }
        for operation in operations64 {
            let r = a64.copy()
            for input in invalid64 { XCTAssertNil(operation.onBytes(r, input), operation.name) }
            XCTAssertNil(operation.onData(r, Data()), operation.name)
            XCTAssertNil(operation.onBuffer(r, UnsafeRawBufferPointer(start: nil, count: 0)), operation.name)
            XCTAssertEqual(r, a64, operation.name)
        }
    }

    // MARK: - Randomized

    /// SplitMix64, so that failures can be reproduced.
    private struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9e3779b97f4a7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
            z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
            return z ^ (z >> 31)
        }
    }

    /// Up to six chunks of 2^16 values, each absent, sparse, dense or made of runs.
    private func randomBitmap(_ generator: inout Generator) -> RoaringBitmap {
        let r = RoaringBitmap()
        for key in 0..<UInt32(6) {
            let base = key << 16
            switch Int.random(in: 0..<4, using: &generator) {
            case 0:
                break
            case 1:
                for _ in 0..<Int.random(in: 1..<200, using: &generator) {
                    r.add(base + UInt32.random(in: 0..<65_536, using: &generator))
                }
            case 2:
                for _ in 0..<10_000 { r.add(base + UInt32.random(in: 0..<65_536, using: &generator)) }
            default:
                for _ in 0..<5 {
                    let start = base + UInt32.random(in: 0..<60_000, using: &generator)
                    r.add(start...(start + UInt32.random(in: 0..<5_000, using: &generator)))
                }
            }
        }
        if Bool.random(using: &generator) { _ = r.runOptimize() }
        return r
    }

    func testRandomBitmaps() {
        var generator = Generator(state: 1234)
        for _ in 0..<50 {
            let a = randomBitmap(&generator), b = randomBitmap(&generator)
            check(a, b)
            let a64 = Roaring64Bitmap(a).union(Roaring64Bitmap(b).addOffset(3 << 32))
            let b64 = Roaring64Bitmap(b).union(Roaring64Bitmap(a).addOffset(UInt64.random(in: 2..<5, using: &generator) << 32))
            check(a64, b64)
        }
    }

    /// Corrupted bytes are accepted exactly when they deserialize to a valid bitmap.
    func testRandomCorruption() {
        var generator = Generator(state: 5678)
        let a = randomBitmap(&generator), a64 = Roaring64Bitmap(a)
        for round in 0..<300 {
            let b = randomBitmap(&generator)
            var bytes = b.portableSerialize()
            var bytes64 = Roaring64Bitmap(b).portableSerialize()
            for _ in 0...(round % 3) {
                // Mostly in the headers, where most of the checks are.
                let limit = Bool.random(using: &generator) ? 64 : Int.max
                bytes[Int.random(in: 0..<min(limit, bytes.count), using: &generator)] = UInt8.random(in: 0...255, using: &generator)
                bytes64[Int.random(in: 0..<min(limit, bytes64.count), using: &generator)] = UInt8.random(in: 0...255, using: &generator)
            }

            let operand = deserialize(bytes)
            for operation in operations32 {
                let expected = a.copy(), actual = a.copy()
                if let operand = operand { operation.onBitmap(expected, operand) }
                XCTAssertEqual(operation.onBytes(actual, bytes) != nil, operand != nil, "\(operation.name), round \(round)")
                XCTAssertEqual(actual, expected, "\(operation.name), round \(round)")
            }

            let candidate = Roaring64Bitmap.portableDeserializeSafe(bytes: bytes64)
            let operand64 = candidate?.internalValidate() == nil ? candidate : nil
            for operation in operations64 {
                let expected = a64.copy(), actual = a64.copy()
                if let operand = operand64 { operation.onBitmap(expected, operand) }
                XCTAssertEqual(operation.onBytes(actual, bytes64) != nil, operand64 != nil, "\(operation.name), round \(round)")
                XCTAssertEqual(actual, expected, "\(operation.name), round \(round)")
            }
        }
    }

    /// The valid bitmap at the start of `bytes`, or nil.
    private func deserialize(_ bytes: [UInt8]) -> RoaringBitmap? {
        let signed = bytes.map { Int8(bitPattern: $0) }
        guard RoaringBitmap.portableDeserializeSize(buffer: signed, maxbytes: signed.count) != 0 else { return nil }
        let r = RoaringBitmap.portableDeserializeSafe(buffer: signed, maxbytes: signed.count)
        return r.internalValidate() == nil ? r : nil
    }

    #if compiler(>=6.2)
    @available(macOS 10.14.4, iOS 12.2, watchOS 5.2, tvOS 12.2, visionOS 1.0, *)
    func testRawSpan() {
        let operations: [(RoaringBitmap, RawSpan) -> Int?] = [
            { $0.formUnion(portableBytes: $1) }, { $0.formIntersection(portableBytes: $1) },
            { $0.subtract(portableBytes: $1) }, { $0.formSymmetricDifference(portableBytes: $1) }
        ]
        let a: RoaringBitmap = [1, 2, 3]
        let bytes = RoaringBitmap([2, 3, 4]).portableSerialize()
        bytes.withUnsafeBytes { raw in
            let results = operations.map { operation -> [UInt32] in
                let r = a.copy()
                XCTAssertEqual(operation(r, RawSpan(_unsafeBytes: raw)), bytes.count)
                XCTAssertNil(operation(r, RawSpan(_unsafeBytes: UnsafeRawBufferPointer(rebasing: raw.dropLast()))))
                XCTAssertNil(operation(r, RawSpan(_unsafeBytes: UnsafeRawBufferPointer(rebasing: raw[0..<0]))))
                return r.toArray()
            }
            XCTAssertEqual(results, [[1, 2, 3, 4], [2, 3], [1], [1, 4]])
        }

        let operations64: [(Roaring64Bitmap, RawSpan) -> Int?] = [
            { $0.formUnion(portableBytes: $1) }, { $0.formIntersection(portableBytes: $1) },
            { $0.subtract(portableBytes: $1) }, { $0.formSymmetricDifference(portableBytes: $1) }
        ]
        let a64: Roaring64Bitmap = [1, 2, 1 << 40]
        let bytes64 = Roaring64Bitmap([2, 1 << 40, 1 << 41]).portableSerialize()
        bytes64.withUnsafeBytes { raw in
            let results = operations64.map { operation -> [UInt64] in
                let r = a64.copy()
                XCTAssertEqual(operation(r, RawSpan(_unsafeBytes: raw)), bytes64.count)
                XCTAssertNil(operation(r, RawSpan(_unsafeBytes: UnsafeRawBufferPointer(rebasing: raw.dropLast()))))
                XCTAssertNil(operation(r, RawSpan(_unsafeBytes: UnsafeRawBufferPointer(rebasing: raw[0..<0]))))
                return r.toArray()
            }
            XCTAssertEqual(results, [[1, 2, 1 << 40, 1 << 41], [2, 1 << 40], [1], [1, 1 << 41]])
        }
    }
    #endif
}
