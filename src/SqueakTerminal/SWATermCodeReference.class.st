"
A Smalltalk class, method or selector named in terminal text. Resolved against the image, so text that only looks like code does not activate.
"
Class {
	#name : #SWATermCodeReference,
	#superclass : #Object,
	#instVars : [
		'kind',
		'className',
		'isMeta',
		'selector',
		'text',
		'first',
		'last'
	],
	#category : #SqueakTerminal,
	#'squeak_changestamp' : '<historical>'
}

{
	#category : #parsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReference class >> in: aString at: anIndex inCode: aBlock [
	"aBlock answers whether the character at an index was drawn as inline code. A token never crosses a change of styling, so in SROpenCode: the prose colon after a backticked class stays outside."
	| string style first last |
	(anIndex between: 1 and: aString size) ifFalse: [^ nil].
	string := aString copyReplaceAll: ' class>>' with: '_class>>'.
	(self isTokenCharacter: (string at: anIndex)) ifFalse: [^ nil].
	style := aBlock value: anIndex.
	first := anIndex.
	[first > 1 and: [(self isTokenCharacter: (string at: first - 1)) and: [(aBlock value: first - 1) = style]]]
		whileTrue: [first := first - 1].
	last := anIndex.
	[last < string size and: [(self isTokenCharacter: (string at: last + 1)) and: [(aBlock value: last + 1) = style]]]
		whileTrue: [last := last + 1].
	[first <= last and: ['#:>' includes: (string at: first)]] whileTrue: [first := first + 1].
	[first <= last and: [(string at: last) = $>]] whileTrue: [last := last - 1].
	^ (self resolve: string from: first to: last inCode: style) ifNil: [
		"A colon of prose punctuation: 'SRGrabAction: grabs ...'."
		[last >= first and: [(string at: last) = $:]] whileTrue: [last := last - 1].
		(last < string size and: [(string at: last + 1) = $:])
			ifTrue: [self resolve: string from: first to: last inCode: style]]
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:21'
}
SWATermCodeReference class >> inlineCodeColor [
	"The OpenCode theme draws backticked Markdown in 127/216/143."
	^ Color r: 127 g: 216 b: 143 range: 255
]

{
	#category : #testing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:21'
}
SWATermCodeReference class >> isInlineCode: aColor [
	"Color keeps 10 bits per channel, so the same 8-bit colour can arrive slightly off."
	^ aColor notNil and: [(aColor diff: self inlineCodeColor) < 0.01]
]

{
	#category : #parsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference class >> isTokenCharacter: aCharacter [
	^ aCharacter isLetter or: [aCharacter isDigit or: ['#:>_' includes: aCharacter]]
]

{
	#category : #parsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReference class >> looksLikeSelector: aString [
	"Outside inline code, prose like 'note:' must not activate."
	aString first isLowercase ifFalse: [^ false].
	(aString includes: $:) ifFalse: [^ false].
	^ (aString occurrencesOf: $:) >= 2 or: [aString anySatisfy: [:c | c isUppercase]]
]

{
	#category : #parsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:20'
}
SWATermCodeReference class >> resolve: aString from: first to: last inCode: aBoolean [
	last - first < 2 ifTrue: [^ nil].
	^ (self
		resolve: ((aString copyFrom: first to: last) copyReplaceAll: '_class>>' with: ' class>>')
		inCode: aBoolean)
			ifNotNil: [:reference | reference from: first to: last]
]

{
	#category : #parsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:08'
}
SWATermCodeReference class >> resolve: aString inCode: aBoolean [
	"A bare selector stays active when several classes implement it; the click lists them all."
	| class isMeta selector |
	(aString includesSubstring: '>>') ifTrue: [
		isMeta := aString includesSubstring: ' class>>'.
		class := Smalltalk classNamed: ((aString copyUpTo: $>) copyReplaceAll: ' class' with: '').
		class isBehavior ifFalse: [^ nil].
		selector := Symbol lookup: (aString copyAfterLast: $>).
		^ (selector notNil and: [(isMeta ifTrue: [class class] ifFalse: [class]) canUnderstand: selector])
			ifTrue: [self new setKind: #method className: class name isMeta: isMeta selector: selector text: aString]
			ifFalse: [self new setKind: #class className: class name isMeta: isMeta selector: nil text: aString]].
	(aString first isUppercase and: [(aString includes: $:) not]) ifTrue: [
		class := Smalltalk classNamed: aString.
		^ (class isBehavior and: [aBoolean or: [(aString count: [:c | c isUppercase]) >= 2]])
			ifTrue: [self new setKind: #class className: class name isMeta: false selector: nil text: aString]].
	(aBoolean or: [self looksLikeSelector: aString]) ifFalse: [^ nil].
	selector := Symbol lookup: aString.
	selector ifNil: [^ nil].
	^ (SystemNavigation default allImplementorsOf: selector) isEmpty
		ifFalse: [self new setKind: #selector className: nil isMeta: false selector: selector text: aString]
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference >> behavior [
	| class |
	class := Smalltalk classNamed: className.
	^ isMeta ifTrue: [class class] ifFalse: [class]
]

{
	#category : #browsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference >> browse [
	kind == #class ifTrue: [^ ToolSet browseClass: self behavior].
	kind == #method ifTrue: [^ ToolSet browse: (self behavior lookupSelector: selector) methodClass selector: selector].
	^ SystemNavigation default browseAllImplementorsOf: selector
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReference >> first [
	"Index of the first character of the token in the scanned string."
	^ first
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReference >> from: aFirstIndex to: aLastIndex [
	first := aFirstIndex.
	last := aLastIndex.
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference >> kind [
	^ kind
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermCodeReference >> last [
	^ last
]

{
	#category : #printing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference >> printOn: aStream [
	super printOn: aStream.
	aStream nextPut: $(; nextPutAll: kind; space; nextPutAll: text; nextPut: $)
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference >> selector [
	^ selector
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference >> setKind: aSymbol className: aClassName isMeta: aBoolean selector: aSelector text: aString [
	kind := aSymbol.
	className := aClassName.
	isMeta := aBoolean.
	selector := aSelector.
	text := aString.
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermCodeReference >> text [
	^ text
]
