Class {
	#name : #SWATermCodeReferenceTest,
	#superclass : #TestCase,
	#category : #'SqueakTerminal-Tests'
}

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> codeReferenceIn: aString at: anIndex [
	^ SWATermCodeReference in: aString at: anIndex inCode: [:i | true]
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReferenceTest >> codeReferenceIn: aString at: anIndex codeFrom: aFirstIndex to: aLastIndex [
	^ SWATermCodeReference in: aString at: anIndex inCode: [:i | i between: aFirstIndex and: aLastIndex]
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> referenceIn: aString at: anIndex [
	^ SWATermCodeReference in: aString at: anIndex inCode: [:i | false]
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> testAmbiguousSelectorStaysActive [
	| reference |
	reference := self codeReferenceIn: 'uses printOn: here' at: 7.
	self assert: #selector equals: reference kind.
	self assert: #printOn: equals: reference selector.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> testCamelCaseKeywordInProse [
	self assert: #selector equals: (self referenceIn: 'uses printOn: here' at: 7) kind.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReferenceTest >> testClassInCodeBeforeProseColon [
	| reference |
	reference := self codeReferenceIn: 'SWATermCodeReference: new methods' at: 3 codeFrom: 1 to: 20.
	self assert: #class equals: reference kind.
	self assert: 1 equals: reference first.
	self assert: 20 equals: reference last.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReferenceTest >> testClassInProseBeforeColon [
	| reference |
	reference := self referenceIn: 'see SWATermCodeReference: it parses' at: 6.
	self assert: #class equals: reference kind.
	self assert: 'SWATermCodeReference' equals: reference text.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> testClassName [
	| reference |
	reference := self referenceIn: 'see SWATermCodeReference, here' at: 8.
	self assert: #class equals: reference kind.
	self assert: SWATermCodeReference equals: reference behavior.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> testClassSideMethod [
	| reference |
	reference := self referenceIn: 'SWATermCodeReference class>>inlineCodeColor' at: 3.
	self assert: #method equals: reference kind.
	self assert: SWATermCodeReference class equals: reference behavior.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> testInlineCodeActivatesShortNames [
	self assert: #class equals: (self codeReferenceIn: 'a Set of' at: 3) kind.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:21'
}
SWATermCodeReferenceTest >> testInlineCodeColourToleratesRounding [
	self assert: (SWATermCodeReference isInlineCode: (Color r: 0.498 g: 0.848 b: 0.561)).
	self deny: (SWATermCodeReference isInlineCode: Color white).
	self deny: (SWATermCodeReference isInlineCode: nil).
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReferenceTest >> testKeywordSelectorInCodeKeepsColon [
	| reference |
	reference := self codeReferenceIn: 'in printOn: here' at: 5 codeFrom: 4 to: 11.
	self assert: #selector equals: reference kind.
	self assert: #printOn: equals: reference selector.
	self assert: 4 equals: reference first.
	self assert: 11 equals: reference last.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> testMethodFromAnyPartOfTheToken [
	| reference |
	reference := self referenceIn: 'call SWATermCodeReference>>browse now' at: 33.
	self assert: #method equals: reference kind.
	self assert: #browse equals: reference selector.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReferenceTest >> testMethodKeepsColon [
	| reference |
	reference := self referenceIn: 'see SWATermCodeReference class>>in:at:inCode: there' at: 6.
	self assert: #method equals: reference kind.
	self assert: #in:at:inCode: equals: reference selector.
	self assert: 5 equals: reference first.
	self assert: 45 equals: reference last.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReferenceTest >> testProseIsInactive [
	self assert: (self referenceIn: 'a Set of things' at: 3) isNil.
	self assert: (self referenceIn: 'side channel: here' at: 7) isNil.
	self assert: (self referenceIn: 'Note: plain' at: 2) isNil.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReferenceTest >> testTokenStopsAtStyleChange [
	| reference |
	reference := self codeReferenceIn: 'xSWATermCodeReference' at: 5 codeFrom: 2 to: 21.
	self assert: 'SWATermCodeReference' equals: reference text.
]
