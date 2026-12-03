"
Caches the code reference under the XR pointer. The XR world asks every frame, but resolving a selector scans every class, so that runs in the UI process and only when the hovered cell or its row changes.
"
Class {
	#name : #SWATermCodeReferenceHover,
	#superclass : #Object,
	#instVars : [
		'morph',
		'row',
		'rowBytes',
		'first',
		'last',
		'missCell',
		'missBytes',
		'isPending'
	],
	#classInstVars : [
		'Order'
	],
	#category : #SqueakTerminal,
	#'squeak_changestamp' : '<historical>'
}

{
	#category : #'instance creation',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReferenceHover class >> on: aTerminalMorph [
	^ self new setMorph: aTerminalMorph
]

{
	#category : #private,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReferenceHover class >> order [
	^ Order ifNil: [Order := (0 to: 255) asByteArray]
]

{
	#category : #private,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReferenceHover >> resolveAt: aCell bytes: aByteArray [
	| reference |
	isPending := false.
	reference := [morph codeReferenceIn: aByteArray at: aCell x] on: Error do: [:error | nil].
	row := nil.
	reference ifNil: [
		missBytes := aByteArray.
		^ missCell := aCell].
	rowBytes := aByteArray.
	first := reference first.
	last := reference last.
	row := aCell y.
]

{
	#category : #private,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReferenceHover >> same: aByteArray as: anotherByteArray [
	"The comparison primitive; ByteArray>>= compares in Smalltalk."
	aByteArray == anotherByteArray ifTrue: [^ true].
	(aByteArray isNil or: [anotherByteArray isNil]) ifTrue: [^ false].
	^ (ByteString compare: aByteArray with: anotherByteArray collated: self class order) = 2
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReferenceHover >> setMorph: aTerminalMorph [
	morph := aTerminalMorph.
	isPending := false.
]

{
	#category : #querying,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReferenceHover >> spanAt: aPointOrNil [
	"Runs every frame in the XR world process. Answers {row. firstColumn. lastColumn} from the cache, or nil while a lookup is pending."
	| cell bytes |
	aPointOrNil ifNil: [^ nil].
	cell := morph cellAtPoint: aPointOrNil.
	bytes := morph displayedRowBytes: cell y.
	bytes ifNil: [^ nil].
	(row = cell y and: [(cell x + 1 between: first and: last) and: [self same: rowBytes as: bytes]])
		ifTrue: [^ {row. first. last}].
	(missCell = cell and: [self same: missBytes as: bytes]) ifTrue: [^ nil].
	isPending ifFalse: [
		isPending := true.
		Project current addDeferredUIMessage: [self resolveAt: cell bytes: bytes]].
	^ nil
]
