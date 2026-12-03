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
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:25'
}
SWATermCodeReferenceTest >> testCrossRefKeyNamesTheImplementingClass [
	self assert: 'SWATermCodeReference' equals: (self referenceIn: 'SWATermCodeReference' at: 1) crossRefKey.
	self assert: 'SWATermCodeReference>>browse' equals: (self referenceIn: 'SWATermCodeReference>>browse' at: 1) crossRefKey.
	self assert: 'SWATermCodeReference class>>inlineCodeColor' equals: (self referenceIn: 'SWATermCodeReference class>>inlineCodeColor' at: 1) crossRefKey.
	self assert: 'Object>>printString' equals: (self referenceIn: 'SWATermCodeReference>>printString' at: 1) crossRefKey.
	self assert: (self codeReferenceIn: 'printOn:' at: 1) crossRefKey isNil.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReferenceTest >> testFileInProseIsNotAReference [
	self assert: (self referenceIn: 'see notes.md here' at: 6) isNil.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReferenceTest >> testFileNameInCodeIsOneReference [
	| line reference |
	line := 'see linear-changes-only.png here'.
	reference := SWATermCodeReference in: line at: 10 inCode: [:i | i between: 5 and: 27].
	self assert: #file equals: reference kind.
	self assert: 'linear-changes-only.png' equals: reference text.
	self assert: 5 equals: reference first.
	self assert: 27 equals: reference last.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReferenceTest >> testFindsAFileByNameBelowADirectory [
	| name reference |
	name := FileDirectory localNameFor: Smalltalk imageName.
	reference := self codeReferenceIn: name at: 1.
	self assert: #file equals: reference kind.
	self assert: Smalltalk imageName equals: (reference findFileIn: (FileDirectory on: (FileDirectory dirPathFor: Smalltalk imageName))).
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:48'
}
SWATermCodeReferenceTest >> testFindsAFileByTheEndOfItsName [
	| name reference |
	name := FileDirectory localNameFor: Smalltalk imageName.
	reference := self codeReferenceIn: (name allButFirst: 3) at: 1.
	self assert: Smalltalk imageName equals: (reference findFileIn: (FileDirectory on: (FileDirectory dirPathFor: Smalltalk imageName))).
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
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReferenceTest >> testNotFiles [
	self deny: (SWATermCodeReference looksLikeFile: 'SRGrabAction>>run:').
	self deny: (SWATermCodeReference looksLikeFile: '0.01').
	self deny: (SWATermCodeReference looksLikeFile: 'https://opencode.ai/docs').
	self deny: (SWATermCodeReference looksLikeFile: 'SROpenCode').
	self assert: #method equals: (self codeReferenceIn: 'SWATermCodeReference>>browse' at: 3) kind.
]

{
	#category : #tests,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReferenceTest >> testPathInCodeIsOneReference [
	| reference |
	reference := self codeReferenceIn: 'journal/2026-12-03-terminal.png' at: 12.
	self assert: #file equals: reference kind.
	self assert: 'journal/2026-12-03-terminal.png' equals: reference text.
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
