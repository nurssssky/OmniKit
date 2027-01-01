// Swift 5.8, arm64, iOS 16 only.
//
// Literal AnyObject-specialized bodies of the libswiftCore Array entry points
// listed under family `SwiftCore.Array` in docs/research/claude-requirements.json.
// Written as `extension` methods so `self` uses the Swift `swiftself` register
// (`x20`) matching the real ABI of the `..._Ts5` specializations.
//
// Upstream copyright: Apple Inc. and the Swift project authors, Apache 2.0 with
// Runtime Library Exception. See ../../../Tweaks/Compatibility/SwiftCore/README.md.

// MARK: - Array (specialized for Element == AnyObject)

extension Array where Element == AnyObject {
    @_silgen_name("$sSa034_makeUniqueAndReserveCapacityIfNotB0yyFyXl_Ts5")
    internal mutating func _ok_makeUniqueAndReserveCapacityIfNotUniqueAnyObject() {
        if _slowPath(!self._buffer.beginCOWMutation()) {
            self._buffer = self._buffer._consumeAndCreateNew(
                bufferIsUnique: false,
                minimumCapacity: self.count &+ 1,
                growForAppend: true)
        }
    }

    @_silgen_name("$sSa16_createNewBuffer14bufferIsUnique15minimumCapacity13growForAppendySb_SiSbtFyXl_Ts5")
    internal mutating func _ok_createNewBufferAnyObject(
        bufferIsUnique: Bool,
        minimumCapacity: Int,
        growForAppend: Bool
    ) {
        _internalInvariant(!bufferIsUnique || self._buffer.isUniquelyReferenced())
        self._buffer = self._buffer._consumeAndCreateNew(
            bufferIsUnique: bufferIsUnique,
            minimumCapacity: minimumCapacity,
            growForAppend: growForAppend)
    }

    @_silgen_name("$sSa37_appendElementAssumeUniqueAndCapacity_03newB0ySi_xntFyXl_Ts5")
    internal mutating func _ok_appendElementAssumeUniqueAndCapacityAnyObject(
        _ oldCount: Int,
        newElement: __owned AnyObject
    ) {
        _internalInvariant(self._buffer.isMutableAndUniquelyReferenced())
        _internalInvariant(self._buffer.mutableCapacity >= self._buffer.mutableCount &+ 1)

        self._buffer.mutableCount = oldCount &+ 1
        (self._buffer.mutableFirstElementAddress + oldCount).initialize(to: newElement)
    }
}

// MARK: - _ArrayBuffer (specialized for Element == AnyObject)

extension _ArrayBuffer where Element == AnyObject {
    @_silgen_name("$ss12_ArrayBufferV13_copyContents12initializings16IndexingIteratorVyAByxGG_SitSryxG_tFyXl_Ts5")
    internal func _ok_copyContentsAnyObject(
        initializing buffer: UnsafeMutableBufferPointer<AnyObject>
    ) -> (IndexingIterator<_ArrayBuffer<AnyObject>>, UnsafeMutableBufferPointer<AnyObject>.Index) {
        if _fastPath(self._isNative) {
            let (_, c) = self._native._copyContents(initializing: buffer)
            return (IndexingIterator(_elements: self, _position: c), c)
        }
        guard buffer.count > 0 else { return (self.makeIterator(), 0) }
        let ptr = UnsafeMutableRawPointer(buffer.baseAddress)?
            .assumingMemoryBound(to: AnyObject.self)
        let (_, c) = self._nonNative._copyContents(
            initializing: UnsafeMutableBufferPointer(start: ptr, count: buffer.count))
        return (IndexingIterator(_elements: self, _position: c), c)
    }

    @_silgen_name("$ss12_ArrayBufferV19_getElementSlowPathyyXlSiFyXl_Ts5")
    internal func _ok_getElementSlowPathAnyObject(_ i: Int) -> AnyObject {
        return self._getElementSlowPath(i)
    }

    @_silgen_name("$ss12_ArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
    internal __consuming func _ok_consumeAndCreateNewAnyObject(
        bufferIsUnique: Bool,
        minimumCapacity: Int,
        growForAppend: Bool
    ) -> _ArrayBuffer<AnyObject> {
        return self._consumeAndCreateNew(
            bufferIsUnique: bufferIsUnique,
            minimumCapacity: minimumCapacity,
            growForAppend: growForAppend)
    }
}

// MARK: - ContiguousArray (specialized for Element == AnyObject)

extension ContiguousArray where Element == AnyObject {
    @_silgen_name("$ss15ContiguousArrayV034_makeUniqueAndReserveCapacityIfNotD0yyFyXl_Ts5")
    internal mutating func _ok_makeUniqueAndReserveCapacityIfNotUniqueAnyObject() {
        if _slowPath(!self._buffer.beginCOWMutation()) {
            self._ok_createNewBufferAnyObjectContiguous(
                bufferIsUnique: false,
                minimumCapacity: self.count &+ 1,
                growForAppend: true)
        }
    }

    @_silgen_name("$ss15ContiguousArrayV12_endMutationyyFyXl_Ts5")
    internal mutating func _ok_endMutationAnyObject() {
        self._buffer.endCOWMutation()
    }

    @_silgen_name("$ss15ContiguousArrayV15reserveCapacityyySiFyXl_Ts5")
    internal mutating func _ok_reserveCapacityAnyObject(_ minimumCapacity: Int) {
        self._ok_reserveCapacityImplAnyObject(minimumCapacity: minimumCapacity, growForAppend: false)
        self._ok_endMutationAnyObject()
    }

    @_silgen_name("$ss15ContiguousArrayV36_reserveCapacityAssumingUniqueBuffer8oldCountySi_tFyXl_Ts5")
    internal mutating func _ok_reserveCapacityAssumingUniqueBufferAnyObject(oldCount: Int) {
        let capacity = self._buffer.mutableCapacity
        _internalInvariant(capacity == 0 || self._buffer.isMutableAndUniquelyReferenced())

        if _slowPath(oldCount &+ 1 > capacity) {
            self._ok_createNewBufferAnyObjectContiguous(
                bufferIsUnique: capacity > 0,
                minimumCapacity: oldCount &+ 1,
                growForAppend: true)
        }
    }

    @_silgen_name("$ss15ContiguousArrayV37_appendElementAssumeUniqueAndCapacity_03newD0ySi_xntFyXl_Ts5")
    internal mutating func _ok_appendElementAssumeUniqueAndCapacityAnyObject(
        _ oldCount: Int,
        newElement: __owned AnyObject
    ) {
        _internalInvariant(self._buffer.isMutableAndUniquelyReferenced())
        _internalInvariant(self._buffer.mutableCapacity >= self._buffer.mutableCount &+ 1)

        self._buffer.mutableCount = oldCount &+ 1
        (self._buffer.mutableFirstElementAddress + oldCount).initialize(to: newElement)
    }

    @inline(never)
    internal mutating func _ok_createNewBufferAnyObjectContiguous(
        bufferIsUnique: Bool,
        minimumCapacity: Int,
        growForAppend: Bool
    ) {
        _internalInvariant(!bufferIsUnique || self._buffer.isUniquelyReferenced())
        self._buffer = self._buffer._consumeAndCreateNew(
            bufferIsUnique: bufferIsUnique,
            minimumCapacity: minimumCapacity,
            growForAppend: growForAppend)
    }

    internal mutating func _ok_reserveCapacityImplAnyObject(
        minimumCapacity: Int,
        growForAppend: Bool
    ) {
        let isUnique = self._buffer.beginCOWMutation()
        if _slowPath(!isUnique || self._buffer.mutableCapacity < minimumCapacity) {
            self._ok_createNewBufferAnyObjectContiguous(
                bufferIsUnique: isUnique,
                minimumCapacity: Swift.max(minimumCapacity, self._buffer.count),
                growForAppend: growForAppend)
        }
        _internalInvariant(self._buffer.mutableCapacity >= minimumCapacity)
        _internalInvariant(self._buffer.mutableCapacity == 0 ||
                           self._buffer.isUniquelyReferenced())
    }
}

// MARK: - _ContiguousArrayBuffer (specialized for Element == AnyObject)

extension _ContiguousArrayBuffer where Element == AnyObject {
    @_silgen_name("$ss22_ContiguousArrayBufferV20_consumeAndCreateNew14bufferIsUnique15minimumCapacity13growForAppendAByxGSb_SiSbtFyXl_Ts5")
    internal __consuming func _ok_consumeAndCreateNewAnyObject(
        bufferIsUnique: Bool,
        minimumCapacity: Int,
        growForAppend: Bool
    ) -> _ContiguousArrayBuffer<AnyObject> {
        return self._consumeAndCreateNew(
            bufferIsUnique: bufferIsUnique,
            minimumCapacity: minimumCapacity,
            growForAppend: growForAppend)
    }
}
