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
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference class >> exists: aFullName [
	^ (FileDirectory default fileExists: aFullName) or: [FileDirectory default directoryExists: aFullName]
]

{
	#category : #parsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReference class >> fileIn: aString at: anIndex inCode: aBlock [
	"The whole run of inline code around anIndex, up to a space, when it names a file."
	| first last |
	(aBlock value: anIndex) ifFalse: [^ nil].
	(aString at: anIndex) isSeparator ifTrue: [^ nil].
	first := anIndex.
	[first > 1 and: [(aBlock value: first - 1) and: [(aString at: first - 1) isSeparator not]]] whileTrue: [first := first - 1].
	last := anIndex.
	[last < aString size and: [(aBlock value: last + 1) and: [(aString at: last + 1) isSeparator not]]] whileTrue: [last := last + 1].
	[first < last and: ['("''' includes: (aString at: first)]] whileTrue: [first := first + 1].
	[last > first and: [',;:)"''' includes: (aString at: last)]] whileTrue: [last := last - 1].
	(self looksLikeFile: (aString copyFrom: first to: last)) ifFalse: [^ nil].
	^ (self new setKind: #file className: nil isMeta: false selector: nil text: (aString copyFrom: first to: last))
		from: first to: last
]

{
	#category : #parsing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReference class >> in: aString at: anIndex inCode: aBlock [
	"aBlock answers whether the character at an index was drawn as inline code. A token never crosses a change of styling, so in SROpenCode: the prose colon after a backticked class stays outside. Inline code that names a file is one reference."
	| string style first last |
	(anIndex between: 1 and: aString size) ifFalse: [^ nil].
	(self fileIn: aString at: anIndex inCode: aBlock) ifNotNil: [:file | ^ file].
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
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference class >> isTextFile: aFullName [
	"No NUL byte in the first 4 kB, the test git uses."
	| file |
	file := (FileStream readOnlyFileNamed: aFullName) binary.
	^ [((file next: 4096) includes: 0) not] ensure: [file close]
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
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReference class >> looksLikeFile: aString [
	"A name with an extension, or a path. Not a URL, not Class>>selector, not a number."
	| extension |
	aString size < 3 ifTrue: [^ false].
	((aString includesSubstring: '://') or: [aString includesSubstring: '>>']) ifTrue: [^ false].
	(aString includesAnyOf: '/\') ifTrue: [^ true].
	(aString includes: $.) ifFalse: [^ false].
	extension := aString copyAfterLast: $..
	^ (aString copyUpToLast: $.) notEmpty
		and: [(extension size between: 1 and: 10)
		and: [(extension allSatisfy: [:c | c isAlphaNumeric])
		and: [extension anySatisfy: [:c | c isLetter]]]]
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
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 15:52'
}
SWATermCodeReference class >> open: aFullName [
	^ self open: aFullName reporting: [:message | Transcript showln: message]
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 15:52'
}
SWATermCodeReference class >> open: aFullName reporting: aBlock [
	"aBlock takes one line saying what happened."
	| selector name |
	name := FileDirectory localNameFor: aFullName.
	selector := self openerFor: aFullName.
	selector ifNil: [^ aBlock value: ((self exists: aFullName) ifTrue: ['No viewer for '] ifFalse: ['No file ']), name].
	[self perform: selector with: aFullName]
		on: Error
		do: [:error | ^ aBlock value: 'Cannot open ', name, ': ', error messageText].
	aBlock value: 'Opened ', name.
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference class >> openArchive: aFullName [
	^ ArchiveViewer openOn: aFullName
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference class >> openDirectory: aFullName [
	^ ToolBuilder open: (FileList newOn: (FileDirectory on: aFullName))
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 15:52'
}
SWATermCodeReference class >> openImageFile: aFullName [
	"In XR only windows get a panel of their own; a bare image morph stays invisible in the desktop world."
	^ (SketchMorph withForm: (Form fromFileNamed: aFullName)) openInWindowLabeled: (FileDirectory localNameFor: aFullName)
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference class >> openTextFile: aFullName [
	^ FileList openEditorOn: (FileStream readOnlyFileNamed: aFullName) editString: nil
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference class >> openerFor: aFullName [
	"The class-side selector that shows aFullName, nil when it is missing or nothing here shows it. The file list is for directories only."
	| extension |
	(FileDirectory default directoryExists: aFullName) ifTrue: [^ #openDirectory:].
	(FileDirectory default fileExists: aFullName) ifFalse: [^ nil].
	extension := (FileDirectory extensionFor: aFullName) asLowercase.
	(ImageReadWriter allTypicalFileExtensions includes: extension) ifTrue: [^ #openImageFile:].
	(#('zip' 'mcz') includes: extension) ifTrue: [^ #openArchive:].
	(self isTextFile: aFullName) ifTrue: [^ #openTextFile:].
	^ nil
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
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:47'
}
SWATermCodeReference >> browse [
	kind == #file ifTrue: [^ self browseFileIn: FileDirectory default].
	kind == #class ifTrue: [^ ToolSet browseClass: self behavior].
	kind == #method ifTrue: [^ ToolSet browse: (self behavior lookupSelector: selector) methodClass selector: selector].
	^ SystemNavigation default browseAllImplementorsOf: selector
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 15:52'
}
SWATermCodeReference >> browseFileIn: aDirectory [
	^ self browseFileIn: aDirectory reporting: [:message | Transcript showln: message, ' (in ', aDirectory fullName, ')']
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 15:52'
}
SWATermCodeReference >> browseFileIn: aDirectory reporting: aBlock [
	"Searching may walk a large tree, so it runs below the MCP evaluations; the viewer opens in the UI process. aBlock takes one line saying what happened."
	[| path |
	path := self findFileIn: aDirectory.
	Project current addDeferredUIMessage: [
		path
			ifNil: [aBlock value: 'No file ', text]
			ifNotNil: [self class open: path reporting: aBlock]]]
		forkAt: Processor systemBackgroundPriority
		named: 'find ', text
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:25'
}
SWATermCodeReference >> crossRefKey [
	"SWA's spelling: 'Class', 'Class>>selector' or 'Class class>>selector' for the class that implements it; nil for a bare selector."
	kind == #class ifTrue: [^ self behavior name].
	kind == #method ifTrue: [^ (self behavior lookupSelector: selector) methodClass name, '>>', selector].
	^ nil
]

{
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference >> findFileIn: aDirectory [
	"Full name of the file or directory text names as a path from aDirectory or absolute, else the first file of that name below it, else the first whose name ends with it (replies shorten '2026-12-03-terminal.png' to 'terminal.png'). Hidden directories and node_modules are skipped."
	| relative name queue visited suffixMatch |
	relative := self pathText.
	(self class exists: (FileDirectory default fullNameFor: relative)) ifTrue: [^ FileDirectory default fullNameFor: relative].
	(self class exists: (aDirectory fullNameFor: relative)) ifTrue: [^ aDirectory fullNameFor: relative].
	name := FileDirectory localNameFor: relative.
	queue := OrderedCollection with: aDirectory -> 0.
	visited := 0.
	[queue notEmpty and: [visited < 5000]] whileTrue: [ | next |
		next := queue removeFirst.
		visited := visited + 1.
		[next key entries do: [:entry |
			entry isDirectory
				ifTrue: [(next value < 8 and: [(entry name beginsWith: '.') not and: [entry name ~= 'node_modules']])
					ifTrue: [queue add: (next key directoryNamed: entry name) -> (next value + 1)]]
				ifFalse: [((next key fullNameFor: entry name) endsWith: relative) ifTrue: [
					entry name = name ifTrue: [^ next key fullNameFor: entry name].
					suffixMatch ifNil: [suffixMatch := next key fullNameFor: entry name]]]]]
			on: Error do: [:error | ]].
	^ suffixMatch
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
	#category : #files,
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 14:14'
}
SWATermCodeReference >> pathText [
	"Replies name places as path:line or path:line:column, and directories with a trailing slash."
	| path |
	path := (text copyReplaceAll: '/' with: FileDirectory slash) copyReplaceAll: '\' with: FileDirectory slash.
	2 timesRepeat: [| colon |
		colon := path lastIndexOf: $:.
		(colon > 1 and: [colon < path size and: [(path allButFirst: colon) allSatisfy: [:c | c isDigit]]])
			ifTrue: [path := path first: colon - 1]].
	[path size > 1 and: [path last = FileDirectory pathNameDelimiter]] whileTrue: [path := path allButLast].
	^ path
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
