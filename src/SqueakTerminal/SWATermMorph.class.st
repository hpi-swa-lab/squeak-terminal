Class {
	#name : #SWATermMorph,
	#superclass : #Morph,
	#instVars : [
		'terminal',
		'font',
		'cellWidth',
		'cellHeight',
		'defaultFg',
		'defaultBg',
		'pty',
		'pumpProcess',
		'blinkState',
		'selectionStart',
		'selectionEnd',
		'selecting',
		'rowSignatures',
		'lastCursorPos',
		'gridForm',
		'gridValid',
		'refreshPending',
		'cursorChar',
		'lastInputTime',
		'scrollOffset',
		'seenPushedLines',
		'reportedButton'
	],
	#classVars : [
		'DebugEvents'
	],
	#category : #SqueakTerminal
}

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:51'
}
SWATermMorph class >> availableFontFamilies [
	"Sorted names of TrueType (TTCFont) families currently loaded in the image.
	 These are the fixed-width-capable families the chooser offers. Names are the
	 registered TextStyle keys (spaces stripped), accepted by TTCFont familyName:."
	^ (TextStyle actualTextStyles associations
		select: [ :a |
			a value fontArray notNil
				and: [ a value fontArray notEmpty ]
				and: [ (a value fontArray first class name beginsWith: 'TTC') ] ]
		thenCollect: [ :a | a key asString ])
		asSortedCollection asArray
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:33'
}
SWATermMorph class >> checkFontOnInstall [
	"Run at package-install time (from #initialize). Do NOT block the load with a
	 modal dialog or a 26 MB download here -- headless loads must succeed. Just
	 report status. The actual download-if-missing (with a user confirm) happens
	 lazily the first time a terminal is opened, via #defaultFont."
	| dir |
	(TextStyle named: self fontFamilyName) ifNotNil: [ ^ self ].
	dir := self fontDirectory.
	(self fontFileNames allSatisfy: [ :f | dir fileExists: f ])
		ifTrue: [ self logLine: 'faces present, will install on first terminal open' ]
		ifFalse: [ self logLine: 'font "', self fontFamilyName,
			'" not installed; you will be asked to download it when you open a terminal' ]
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:50'
}
SWATermMorph class >> confirmAndDownloadFontInto: dir [
	"The terminal font faces are missing. Ask the user for permission to download
	 them from the Nerd Fonts GitHub release, then fetch + extract.
	 Answer true on success, false if the user declines or it fails."
	(self confirm: ('The terminal font "{1}" is not installed.
Download it now from the Nerd Fonts release?
({2})' format: { self fontFamilyName. self fontDownloadUrl }))
		ifFalse: [ self logLine: 'download declined by user'. ^ false ].
	^ [ self downloadAndExtractFontInto: dir ]
		on: Error
		do: [ :e | self logLine: 'download failed: ', e messageText. false ]
]

{
	#category : #preferences,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 15:35'
}
SWATermMorph class >> debugEvents [
	"When on, SWATermMorph prints keyboard/mouse event routing to the
	 Transcript. Toggleable from the Preferences panel (category SqueakTerminal)."
	<preference: 'Debug terminal input events to Transcript' category: 'SqueakTerminal' description: 'Print keyboard and mouse event routing for SWATermMorph to the Transcript (for diagnosing input handling)' type: #Boolean>
	^ DebugEvents ifNil: [false]
]

{
	#category : #preferences,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 13:06'
}
SWATermMorph class >> debugEvents: aBoolean [
	DebugEvents := aBoolean
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 16:10'
}
SWATermMorph class >> defaultFont [
	"The preferred terminal font: Cascadia Mono Nerd Font (braille spinners,
	 box-drawing/block progress bars, Nerd icons/powerline), downloaded on first
	 use if absent. Falls back to the system fixed font if it can't be installed."
	| name |
	name := self ensureDefaultFontInstalled.
	name ifNil: [ ^ TextStyle defaultFixedFont ].
	^ TTCFont familyName: name pointSize: self defaultFontSize
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 16:10'
}
SWATermMorph class >> defaultFontSize [
	"Point size a new terminal opens at (and the target of Ctrl+0 / reset font)."
	^ 14
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:32'
}
SWATermMorph class >> downloadAndExtractFontInto: dir [
	"Download the Nerd Font release zip with curl and extract just the faces in
	 #fontFileNames into dir. Answer true if all wanted faces end up present.
	 Uses curl (handles the GitHub release redirect + HTTPS) rather than the
	 image's HTTP stack. Raises on hard failure; caller decides how to report."
	| zipPath want archive |
	dir assureExistence.
	zipPath := (dir fullNameFor: 'nerdfont-download.zip').
	self logLine: 'Downloading ', self fontDownloadUrl, ' ...'.
	UnixProcess waitForCommand:
		'curl -fsSL ', self fontDownloadUrl, ' -o ', zipPath.
	(FileDirectory default fileExists: zipPath) ifFalse: [
		^ self error: 'curl produced no file' ].
	want := self fontFileNames asSet.
	archive := ZipArchive new readFrom: zipPath.
	[ archive members do: [ :m |
		| base |
		base := m fileName copyAfterLast: $/.
		base isEmpty ifTrue: [ base := m fileName ].
		(want includes: base) ifTrue: [
			| out |
			out := dir fullNameFor: base.
			self logLine: 'Extracting ', base.
			(FileStream forceNewFileNamed: out) binary
				nextPutAll: m contents; close ] ]
	] ensure: [ archive close ].
	FileDirectory default deleteFileNamed: zipPath ifAbsent: [].
	^ self fontFileNames allSatisfy: [ :n | dir fileExists: n ]
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:32'
}
SWATermMorph class >> ensureDefaultFontInstalled [
	"Make the terminal font (#fontFamilyName) available, downloading it first if
	 the .ttf files are missing. Idempotent. Returns the family name on success,
	 or nil so #defaultFont can fall back to the system fixed font.

	 1. Already installed in the image?      -> done.
	 2. Face files present in fontDirectory? -> install them.
	 3. Missing?                             -> ask the user, download, install."
	| name dir |
	name := self fontFamilyName.
	(TextStyle named: name) ifNotNil: [ ^ name ].
	dir := self fontDirectory.
	^ [
		(self fontFileNames allSatisfy: [ :f | dir fileExists: f ])
			ifFalse: [ (self confirmAndDownloadFontInto: dir) ifFalse: [ ^ nil ] ].
		self installFontFilesFrom: dir
	] on: Error do: [ :e |
		self logLine: 'install failed: ', e messageText. nil ]
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:10'
}
SWATermMorph class >> fontDirectory [
	"Directory holding the bundled terminal .ttf files (ships with the repo).
	 Resolved relative to the running image's directory so it works wherever
	 the repo lives -- no hardcoded absolute path."
	^ (FileDirectory on: Smalltalk imagePath) / 'fonts'
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:50'
}
SWATermMorph class >> fontDownloadUrl [
	"The Nerd Fonts release zip that contains our faces. Latest release."
	^ 'https://github.com/ryanoasis/nerd-fonts/releases/latest/download/CascadiaMono.zip'
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:50'
}
SWATermMorph class >> fontFamilyName [
	"The family name libvterm cells are rendered with. Cascadia Mono (the
	 Windows Terminal font, Nerd-Font-patched) has full braille (spinners),
	 block/box-drawing (progress bars) and Nerd icon/powerline glyphs, with a
	 comfortable width -- the combination DejaVu Sans Mono lacked.
	 Note: this is the name Squeak registers the TTF under (spaces stripped),
	 which is what TTCFont familyName: and TextStyle named: expect."
	^ 'CaskaydiaMonoNFM'
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:50'
}
SWATermMorph class >> fontFileNames [
	"The .ttf faces we need present in fontDirectory (Regular + Bold)."
	^ #('CaskaydiaMonoNerdFontMono-Regular.ttf' 'CaskaydiaMonoNerdFontMono-Bold.ttf')
]

{
	#category : #'class initialization',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:33'
}
SWATermMorph class >> initialize [
	"Register the 'Terminal' entry in the world's Apps menu. Idempotent:
	 removes any prior entry for this receiver first."
	"Revive open terminals after a snapshot: re-run their remembered shell
	 instead of leaving them dead. Runs after SWATerm/SWATermPty in the list."
	Smalltalk addToStartUpList: self.
	self checkFontOnInstall.
	(TheWorldMenu respondsTo: #registerOpenCommand:) ifFalse: [ ^ self ].
	TheWorldMenu unregisterOpenCommandWithReceiver: self.
	TheWorldMenu registerOpenCommand: {
		'Terminal'.
		{ self. #open } }
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:32'
}
SWATermMorph class >> installFontFilesFrom: dir [
	"Install our #fontFileNames from dir into the image as TTCFonts.
	 Answer the family name, or nil if nothing installed."
	| files |
	files := self fontFileNames
		select: [ :f | dir fileExists: f ]
		thenCollect: [ :f | dir fullNameFor: f ].
	files isEmpty ifTrue: [ ^ nil ].
	^ (TTCFont installFromFileNames: files)
		ifEmpty: [ nil ]
		ifNotEmpty: [ self fontFamilyName ]
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:32'
}
SWATermMorph class >> logLine: aString [
	"Progress line to the Transcript during font install/download."
	Transcript showln: 'SWATerm font: ', aString
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'jl-MCPServer 12/4/2026 13:48'
}
SWATermMorph class >> minimumPaneColumns [

	^ 8
]

{
	#category : #'instance creation',
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 15:27'
}
SWATermMorph class >> open [
	"Open a terminal in a SystemWindow and start this platform's shell."
	| m |
	"Check before instantiating anything: SWATermMorph>>initialize already builds
	 a SWATerm, which calls into libvterm."
	SWATermLibrary ensureInstalled ifFalse: [ ^ nil ].
	m := SWATermMorph new.
	m openInWindow.
	m startShell.
	^ m
]

{
	#category : #'instance creation',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 15:17'
}
SWATermMorph class >> openOpenCode [
	"The pty buffers the typed line until the shell is ready to read it."
	| m |
	m := self open ifNil: [^ nil].
	m writeInput: 'opencode', String cr.
	^ m
]

{
	#category : #'class initialization',
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 15:15'
}
SWATermMorph class >> startUp: resuming [
	"On a fresh image load (resuming = true) every terminal's libvterm handles and
	 PTY belong to the dead process, so close the windows rather than rebuild
	 them: calling libvterm this early crashed the VM in vterm_new, the external
	 addresses not having been relinked yet. Open a new terminal by hand.
	 resuming = false is a same-process continue -- live terminals are fine."
	resuming ifFalse: [ ^ self ].
	self allInstancesDo: [ :m |
		[ m detachAfterSnapshot ] on: Error do: [ :e |
			Transcript showln: 'SWATermMorph detach failed: ', e messageText ] ]
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermMorph >> activatesCodeReferences [
	^ self valueOfProperty: #activatesCodeReferences ifAbsent: [false]
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermMorph >> activatesCodeReferences: aBoolean [
	self setProperty: #activatesCodeReferences toValue: aBoolean.
	aBoolean
		ifTrue: [self setProperty: #codeReferenceHover toValue: (SWATermCodeReferenceHover on: self)]
		ifFalse: [self removeProperty: #codeReferenceHover].
]

{
	#category : #menu,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:56'
}
SWATermMorph >> addModelItemsToWindowMenu: aMenu [
	"Extend the SystemWindow title-bar menu with terminal options."
	aMenu addLine.
	self addTerminalItemsToMenu: aMenu.
	aMenu addLine.
	aMenu add: 'restart shell' translated target: self selector: #restartShell.
	aMenu add: 'stop shell' translated target: self selector: #stopShell.
	aMenu addLine.
	aMenu addUpdating: #debugEventsMenuLabel target: self selector: #toggleDebugEvents argumentList: #().
]

{
	#category : #menu,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:51'
}
SWATermMorph >> addTerminalItemsToMenu: aMenu [
	"Shared copy/paste/select items used by both the right-click menu and the
	 SystemWindow title-bar menu."
	aMenu add: 'copy' translated target: self selector: #copySelection.
	aMenu add: 'paste' translated target: self selector: #paste.
	aMenu addLine.
	aMenu add: 'select all' translated target: self selector: #selectAll.
	aMenu add: 'clear selection' translated target: self selector: #clearSelection.
	aMenu addLine.
	aMenu add: 'choose font...' translated target: self selector: #chooseFont.
	aMenu add: 'grow font (Ctrl+)' translated target: self selector: #growFont.
	aMenu add: 'shrink font (Ctrl-)' translated target: self selector: #shrinkFont.
	aMenu add: 'reset font (Ctrl0)' translated target: self selector: #resetFont.
	"disable copy when nothing is selected"
	self hasSelection ifFalse: [
		(aMenu items detect: [ :it | it contents asString = 'copy' ] ifNone: [ nil ])
			ifNotNil: [ :it | it isEnabled: false ] ].
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:55'
}
SWATermMorph >> cellAtPoint: aPoint [
	"Map a world pixel position to a grid cell as col@row (0-based), clamped to the grid."
	| local col row |
	local := aPoint - self topLeft.
	col := (local x // cellWidth) max: 0.
	row := (local y // cellHeight) max: 0.
	col := col min: terminal cols - 1.
	row := row min: terminal rows - 1.
	^ col @ row
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:15'
}
SWATermMorph >> cellExtent [
	^ cellWidth @ cellHeight
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:53'
}
SWATermMorph >> chooseFont [
	"Pop up a font chooser: every TrueType family loaded in the image (the
	 current one check-marked), plus -- when the preferred Cascadia Mono is not
	 installed -- an entry to download it from the Nerd Fonts release."
	| menu current |
	menu := MenuMorph new.
	menu addTitle: 'Terminal font'.
	current := font familyName asString.
	self class availableFontFamilies do: [ :fam |
		| item |
		item := MenuItemMorph new
			target: self;
			selector: #chooseFontFamily:;
			arguments: { fam }.
		item contents: ((fam = current ifTrue: [ '<yes>' ] ifFalse: [ '<no>' ]), fam)
			withMarkers: true.
		menu addMorphBack: item ].
	(self class availableFontFamilies includes: self class fontFamilyName) ifFalse: [
		menu addLine.
		menu add: 'Download Cascadia Mono...' translated
			target: self selector: #downloadAndUsePreferredFont ].
	menu popUpInWorld: self world
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:51'
}
SWATermMorph >> chooseFontFamily: familyName [
	"Switch this terminal to familyName, keeping the current point size. Warn (but
	 still switch) if the family lacks braille/block glyphs the terminal relies on."
	| newFont |
	newFont := TTCFont familyName: familyName pointSize: font pointSize.
	self font: newFont.
	((newFont hasGlyphOf: (Character value: 16r280B))
		and: [ newFont hasGlyphOf: (Character value: 16r2580) ])
		ifFalse: [ self class logLine: familyName,
			' lacks braille/block glyphs; spinners or progress bars may show as "?"' ]
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 15:17'
}
SWATermMorph >> clampSelection [
	"Keep selection endpoints inside the (possibly shrunk) grid, or drop them."
	| clamp |
	self hasSelection ifFalse: [ ^ self ].
	clamp := [ :p | ((p x max: 0) min: terminal cols - 1) @ ((p y max: 0) min: terminal rows - 1) ].
	selectionStart := clamp value: selectionStart.
	selectionEnd := clamp value: selectionEnd.
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> clearSelection [
	selectionStart := selectionEnd := nil.
	self gridChanged.
]

{
	#category : #clipboard,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:43'
}
SWATermMorph >> clipboardHasOnlyPicture [
	"Raw Windows formats: 1, 7, 13 are text; 2, 8, 17 are bitmaps."
	| raw mimes |
	[ raw := ExtendedClipboardInterface current readAvailableRawFormats.
	  mimes := ExtendedClipboardInterface current readAvailableFormats ]
		on: Error do: [ :e | ^ false ].
	(raw includesAnyOf: #(1 7 13)) ifTrue: [ ^ false ].
	^ (raw includesAnyOf: #(2 8 17))
		or: [ mimes anySatisfy: [ :m | m asString beginsWith: 'image/' ] ]
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 15:04'
}
SWATermMorph >> codeReferenceAt: aCell [
	^ ((self valueOfProperty: #codeReferenceFinder) ifNotNil: [:finder | finder value: self value: aCell])
		ifNil: [self codeReferenceIn: (self displayRowBytes: aCell y) at: aCell x]
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/11/2026 15:04'
}
SWATermMorph >> codeReferenceFinder: aBlockOrNil [
	"A block taking this morph and a cell, answering a reference the text alone does not show, or nil."
	self setProperty: #codeReferenceFinder toValue: aBlockOrNil.
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:25'
}
SWATermMorph >> codeReferenceHandler: aBlockOrNil [
	"A block taking the clicked SWATermCodeReference, instead of opening a browser on it."
	self setProperty: #codeReferenceHandler toValue: aBlockOrNil.
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:21'
}
SWATermMorph >> codeReferenceIn: rowBytes at: aColumn [
	| cells string |
	cells := terminal cellsIn: rowBytes.
	string := String new: cells size withAll: $ .
	cells doWithIndex: [:cell :i | cell character ifNotNil: [:c | c asInteger > 0 ifTrue: [string at: i put: c]]].
	^ SWATermCodeReference
		in: string
		at: aColumn + 1
		inCode: [:i | SWATermCodeReference isInlineCode: (cells at: i) fgColor]
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/8/2026 10:32'
}
SWATermMorph >> codeReferenceSpanAt: aPointOrNil [
	"Answer {row. firstColumn. lastColumn}, 1-based columns, or nil."
	terminal ifNil: [^ nil].
	^ (self valueOfProperty: #codeReferenceHover) ifNotNil: [:hover | hover spanAt: aPointOrNil]
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:11'
}
SWATermMorph >> coloursOf: cell row: row col: col [
	"Answer foreground -> background as drawn, after reverse video and selection."
	| fg bg |
	fg := cell fgColor ifNil: [ defaultFg ].
	bg := cell bgColor ifNil: [ defaultBg ].
	cell reverse ifTrue: [ | t | t := fg. fg := bg. bg := t ].
	(self isCellSelectedRow: row col: col) ifTrue: [ | t | t := fg. fg := bg. bg := t ].
	^ fg -> bg
]

{
	#category : #clipboard,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:56'
}
SWATermMorph >> copySelection [
	"Copy the selected text to the system clipboard."
	| text |
	self hasSelection ifFalse: [ ^ self ].
	text := self selectedText.
	Clipboard clipboardText: text.
	self logEvent: [ 'copy ', text size printString, ' chars' ].
]

{
	#category : #menu,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 13:11'
}
SWATermMorph >> debugEventsMenuLabel [
	"Checkmark toggle label: '<on>'/'<off>' prefix renders a check in the menu."
	^ (self class debugEvents ifTrue: [ '<on>' ] ifFalse: [ '<off>' ]),
		'log events to Transcript' translated
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 14:21'
}
SWATermMorph >> defaultShellCommand [
	"Answer the interactive shell and its arguments for this platform."
	^ Smalltalk platformName = 'Win32'
		ifTrue: [ 'powershell.exe' -> #('-NoLogo') ]
		ifFalse: [ '/bin/bash' -> #('-i') ]
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:05'
}
SWATermMorph >> delete [
	"Note: SystemWindow>>collapseOrExpand sends #delete to pane morphs on
	 *collapse* (minimize), not just on window close. So delete must NOT tear
	 down the terminal/shell -- otherwise expanding the window redraws a morph
	 whose terminal is nil (doesNotUnderstand: #rows). Real teardown happens in
	 #windowIsClosing, which is only invoked on actual window close."
	super delete.
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> detachAfterSnapshot [
	"Give up the session after an image load, keeping the window exactly where it
	 is. Touches no FFI: every libvterm and pseudo console pointer here belongs to
	 the dead process, and on a freshly loaded image even vterm_new crashes the
	 VM, the external addresses not having been relinked yet.
	 The pty is kept, dead, because it remembers the command to reattach to."
	pumpProcess ifNotNil: [ pumpProcess terminate. pumpProcess := nil ].
	terminal := nil.
	pty ifNotNil: [ pty beDead ].
	self gridChanged
]

{
	#category : #scrollback,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> displayRowBytes: row [
	| offset index |
	offset := scrollOffset ifNil: [ 0 ].
	offset = 0 ifTrue: [ ^ terminal rowBytes: row ].
	index := terminal scrollbackSize - offset + row + 1.
	index < 1 ifTrue: [ ^ ByteArray new ].
	^ index <= terminal scrollbackSize
		ifTrue: [ terminal historyRowBytes: index ]
		ifFalse: [ terminal rowBytes: index - terminal scrollbackSize - 1 ]
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:14'
}
SWATermMorph >> displayedRowBytes: row [
	"The bytes last drawn for a row; readable from the XR world process without touching libvterm."
	^ rowSignatures ifNotNil: [:signatures |
		(row between: 0 and: signatures size - 1) ifTrue: [signatures at: row + 1]]
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:51'
}
SWATermMorph >> downloadAndUsePreferredFont [
	"Download (with confirm) + install the preferred Cascadia Mono font, then
	 switch this terminal to it. No-op if the user declines or it fails."
	| dir installed |
	dir := self class fontDirectory.
	(self class fontFileNames allSatisfy: [ :f | dir fileExists: f ])
		ifFalse: [ (self class confirmAndDownloadFontInto: dir) ifFalse: [ ^ self ] ].
	installed := self class installFontFilesFrom: dir.
	installed ifNil: [ ^ self class logLine: 'install produced no font' ].
	self chooseFontFamily: installed
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:11'
}
SWATermMorph >> drawCell: cell row: row col: col origin: origin on: aCanvas [
	| colours topLeft |
	cell ifNil: [ ^ self ].
	colours := self coloursOf: cell row: row col: col.
	topLeft := origin + ((col * cellWidth) @ (row * cellHeight)).
	colours value = defaultBg ifFalse: [
		aCanvas fillRectangle: (topLeft extent: cellWidth @ cellHeight) color: colours value ].
	self drawGlyphOf: cell color: colours key at: topLeft on: aCanvas.
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 18:36'
}
SWATermMorph >> drawCursorOn: aCanvas origin: origin [
	| x y cursorBounds |
	lastCursorPos ifNil: [ ^ self ].
	x := origin x + (lastCursorPos x * cellWidth).
	y := origin y + (lastCursorPos y * cellHeight).
	cursorBounds := (x @ y) extent: (cellWidth @ cellHeight).
	self hasFocus
		ifTrue: [
			"Off phase of the blink: the cached cell shows through."
			blinkState ifTrue: [
				aCanvas fillRectangle: cursorBounds color: defaultFg.
				(cursorChar notNil and: [ cursorChar ~= $  ]) ifTrue: [
					self drawGlyph: cursorChar at: x @ y color: defaultBg on: aCanvas ] ] ]
		ifFalse: [
			aCanvas frameRectangle: cursorBounds width: 1 color: defaultFg ].
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 15:15'
}
SWATermMorph >> drawDetachedOn: aCanvas [
	"Say that the session is gone and that a keystroke brings the command back.
	 Drawn instead of the grid, which no longer exists."
	aCanvas
		drawString: '[session ended - press a key or click to run ', pty command, ' again]'
		at: self topLeft + (cellWidth @ cellHeight)
		font: font
		color: defaultFg
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 18:53'
}
SWATermMorph >> drawGlyph: aCharacter at: aPoint color: aColor on: aCanvas [
	aCanvas drawString: (String with: aCharacter) at: aPoint font: font color: aColor.
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:11'
}
SWATermMorph >> drawGlyphOf: cell color: fg at: aPoint on: aCanvas [
	| ch |
	cell underline > 0 ifTrue: [
		aCanvas
			line: aPoint x @ (aPoint y + cellHeight - 2)
			to: (aPoint x + cellWidth) @ (aPoint y + cellHeight - 2)
			width: 1 color: fg ].
	"16rFFFFFFFF marks the right half of a wide character."
	cell codepoint = 16rFFFFFFFF ifTrue: [ ^ self ].
	ch := cell character.
	ch = $  ifTrue: [ ^ self ].
	aCanvas drawString: (String with: ch) at: aPoint font: font color: fg.
	cell bold ifTrue: [
		aCanvas drawString: (String with: ch) at: aPoint + (1 @ 0) font: font color: fg ].
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> drawOn: aCanvas [
	"Blit the grid cached in gridForm. Reading the cells costs one FFI call each,
	 so it happens when the terminal reports a change, not on every draw."
	self ensureThisProcess ifFalse: [
		aCanvas fillRectangle: self bounds color: defaultBg.
		self isDetached ifTrue: [ self drawDetachedOn: aCanvas ].
		^ self ].
	(cellWidth isNil or: [ cellHeight isNil or: [ cellWidth = 0 or: [ cellHeight = 0 ] ] ])
		ifTrue: [ ^ self ].
	self extent area = 0 ifTrue: [ ^ self ].
	self gridIsValid ifFalse: [ self repaintGrid ].
	aCanvas drawImage: gridForm at: self topLeft.
	self isScrolledBack ifFalse: [ self drawCursorOn: aCanvas origin: self topLeft ].
	self drawScrollIndicatorOn: aCanvas.
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> drawScrollIndicatorOn: aCanvas [
	| label extent |
	self isScrolledBack ifFalse: [ ^ self ].
	label := '-', scrollOffset printString, ' / ', terminal scrollbackSize printString.
	extent := (font widthOfString: label) @ font height + (8 @ 2).
	aCanvas fillRectangle: (self topRight - (extent x @ 0) extent: extent) color: defaultFg.
	aCanvas drawString: label at: self topRight - (extent x - 4 @ -1) font: font color: defaultBg.
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 15:15'
}
SWATermMorph >> ensureThisProcess [
	"Answer whether this terminal belongs to the running VM, dropping its dead
	 handles if it does not. Checked on every draw and pump iteration because the
	 startUp: hooks cannot be trusted: they sit at the end of a 59-entry startup
	 list and are skipped entirely if an earlier entry raises, and the saved
	 ExternalAddresses come back non-null, so isDead alone answers false."
	terminal ifNil: [ ^ false ].
	terminal validateProcess ifTrue: [
		self detachAfterSnapshot.
		^ false ].
	^ true
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 15:17'
}
SWATermMorph >> extent: aPoint [
	"When the morph is resized (e.g. by dragging the window edge), recompute the
	 grid dimensions from the new pixel size and resize the emulator + PTY."
	super extent: aPoint.
	self updateGridForExtent
]

{
	#category : #emulation,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 17:19'
}
SWATermMorph >> feed: bytesOrString [
	"Feed emulator output and request a redraw."
	terminal feed: bytesOrString.
	self terminalChanged.
]

{
	#category : #scrollback,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> followScrollback [
	"Keeps a scrolled-back view on the same lines while new output pushes more into the history."
	| pushed |
	pushed := terminal pushedLines.
	(self isScrolledBack and: [ seenPushedLines notNil and: [ pushed ~= seenPushedLines ] ]) ifTrue: [
		scrollOffset := (scrollOffset + pushed - seenPushedLines) min: terminal scrollbackSize.
		self invalidRect: (self topLeft extent: self width @ cellHeight) ].
	seenPushedLines := pushed.
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 13:31'
}
SWATermMorph >> font [
	^ font
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 18:53'
}
SWATermMorph >> font: aFont [
	"Set the rendering font and recompute the cell metrics. The font should be
	 fixed-width; cell size is taken from the width of $m and the font height.
	 Keep the character grid (rows x cols) constant across a size change: resize
	 the enclosing window to fit the new cell size rather than reflowing the grid
	 to the old pixel extent."
	font := aFont.
	cellWidth := font widthOf: $m.
	cellHeight := font height.
	self resizeWindowToGrid.
	self gridChanged.
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:10'
}
SWATermMorph >> fontFamily: familyName [
	"Switch to a different font family, keeping the current point size."
	self font: (TTCFont familyName: familyName pointSize: font pointSize)
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:10'
}
SWATermMorph >> fontSize: points [
	"Switch to the same family at a new point size."
	| family |
	family := font familyName.
	self font: (TTCFont familyName: family pointSize: points)
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:16'
}
SWATermMorph >> forwardInput [
	"Drain libvterm's encoded keyboard output and write it to the PTY."
	| reply |
	reply := terminal drainOutput.
	reply isEmpty ifFalse: [ self writeInput: reply ].
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> gridChanged [
	gridValid := false.
	self changed.
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> gridIsValid [
	^ gridValid == true and: [ gridForm notNil and: [ gridForm extent = self extent ] ]
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:10'
}
SWATermMorph >> growFont [
	self fontSize: (font pointSize + 1 min: 48)
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 15:04'
}
SWATermMorph >> handleClipboardShortcut: evt [
	"Intercept Ctrl+C / Ctrl+V for clipboard, following the common terminal convention:
	  - Ctrl+V always pastes.
	  - Ctrl+C copies when there is a selection, otherwise falls through so the shell
	    receives the interrupt (SIGINT).
	 Returns true if the event was consumed (caller should stop), false to continue
	 normal keystroke processing.
	 Ctrl-letter may arrive EITHER as a raw control code (Ctrl+C = 3, Ctrl+V = 22)
	 OR as the plain letter (c = 99, v = 118) with the control bit set -- depends on
	 the VM/keymap (on X11/WSL it is the plain letter). Normalize to the base letter."
	| code letter |
	evt controlKeyPressed ifFalse: [ ^ false ].
	code := evt keyCharacter asInteger.
	"Recover the base letter: raw control codes 1-26 -> a..z, else the char as-is."
	letter := (code between: 1 and: 26)
		ifTrue: [ Character value: code + 96 ]
		ifFalse: [ evt keyCharacter asLowercase ].
	"Ctrl+V: always paste."
	letter = $v ifTrue: [ self paste. ^ true ].
	"Ctrl+C: copy only if something is selected; else let SIGINT through."
	letter = $c ifTrue: [
		self hasSelection ifTrue: [
			self copySelection.
			self clearSelection.
			^ true ] ].
	^ false
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:02'
}
SWATermMorph >> handleFontShortcut: evt [
	"Intercept Ctrl++ / Ctrl+- (and Ctrl+0) to change the terminal font size,
	 following the common convention used by browsers and terminals:
	  - Ctrl++ (or Ctrl+=) grows the font.
	  - Ctrl+- shrinks the font.
	  - Ctrl+0 resets to the default size.
	 Returns true if the event was consumed, false to continue normal processing.
	 The '+' and '=' share a key; Squeak may deliver either depending on shift."
	| code letter |
	evt controlKeyPressed ifFalse: [ ^ false ].
	code := evt keyCharacter asInteger.
	letter := (code between: 1 and: 26)
		ifTrue: [ Character value: code + 96 ]
		ifFalse: [ evt keyCharacter ].
	(letter = $+ or: [ letter = $= ]) ifTrue: [ self growFont. ^ true ].
	letter = $- ifTrue: [ self shrinkFont. ^ true ].
	letter = $0 ifTrue: [ self resetFont. ^ true ].
	^ false
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 12:54'
}
SWATermMorph >> handlesKeyboard: evt [
	^ true
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 12:54'
}
SWATermMorph >> handlesMouseDown: evt [
	^ true
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:25'
}
SWATermMorph >> handlesMouseMove: evt [
	"Track drags while selecting."
	^ selecting == true or: [ reportedButton notNil ]
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 13:37'
}
SWATermMorph >> handlesMouseWheel: evt [
	^ true
]

{
	#category : #testing,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 12:49'
}
SWATermMorph >> hasFocus [
	^ self hasKeyboardFocus
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:55'
}
SWATermMorph >> hasSelection [
	^ selectionStart notNil and: [ selectionEnd notNil
		and: [ selectionStart ~= selectionEnd ] ]
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:16'
}
SWATermMorph >> idlePollInterval [
	"The shell echoes a key a few milliseconds after it is written; a 16 ms sleep
	 made that echo wait 25 ms on average before it was even read."
	^ (lastInputTime notNil and: [ (Time millisecondsSince: lastInputTime) < 500 ])
		ifTrue: [ 1 ]
		ifFalse: [ 16 ]
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 15:40'
}
SWATermMorph >> initialize [
	super initialize.
	font := self class defaultFont.
	cellWidth := font widthOf: $m.
	cellHeight := font height.
	defaultFg := Color white.
	defaultBg := Color black.
	blinkState := true.
	terminal := SWATerm rows: 36 cols: 120.
	self hResizing: #spaceFill; vResizing: #spaceFill.
	self bounds: (0@0 extent: self preferredExtent).
	self color: defaultBg.
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:55'
}
SWATermMorph >> isCellSelectedRow: row col: col [
	"True if the cell (0-based) falls within the current selection, using
	 linear (stream) selection semantics like a normal terminal: everything
	 from the start cell to the end cell in reading order."
	| sel first last cellPos startPos endPos |
	sel := self orderedSelection.
	sel ifNil: [ ^ false ].
	first := sel first.
	last := sel second.
	"linear index = row * cols + col"
	cellPos := row * terminal cols + col.
	startPos := first y * terminal cols + first x.
	endPos := last y * terminal cols + last x.
	^ cellPos >= startPos and: [ cellPos <= endPos ]
]

{
	#category : #testing,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 15:15'
}
SWATermMorph >> isDetached [
	"The window outlived its session: no emulator, but a pty that still knows
	 which command it was running. Distinct from closed, where both are nil and
	 the terminal must stay closed."
	^ terminal isNil and: [ pty notNil ]
]

{
	#category : #scrollback,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> isScrolledBack [
	^ (scrollOffset ifNil: [ 0 ]) > 0
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> keyStroke: evt [
	"Translate a Squeak keystroke into libvterm keyboard input, then forward the
	 encoded bytes to the PTY. VTermModifier: shift=1, alt=2, ctrl=4."
	| char code mod special |
	pty ifNil: [ ^ self ].
	self isDetached ifTrue: [ ^ self reattach ].
	"Clipboard shortcuts take priority (Ctrl+V paste; Ctrl+C copy when selected)."
	(self handleClipboardShortcut: evt) ifTrue: [ ^ evt wasHandled: true ].
	(self handleFontShortcut: evt) ifTrue: [ ^ evt wasHandled: true ].
	self scrollToBottom.
	char := evt keyCharacter.
	code := char asInteger.
	mod := 0.
	evt shiftPressed ifTrue: [ mod := mod bitOr: 1 ].
	"VTermModifier: shift=1, alt=2, ctrl=4.
	 On X11/WSL the VM reports Ctrl in BOTH the ctrl and command bits (Ctrl doubles
	 as the command key). So only treat command as Alt/Meta when Ctrl is NOT down,
	 otherwise Ctrl-X would wrongly become Ctrl-Alt-X."
	(evt commandKeyPressed and: [ evt controlKeyPressed not ])
		ifTrue: [ mod := mod bitOr: 2 ].
	evt controlKeyPressed ifTrue: [ mod := mod bitOr: 4 ].
	self logEvent: [ 'keyStroke: ', evt keyString, ' code=', code printString, ' mod=', mod printString ].
	special := (self navigationKeyFor: evt) ifNil: [ self specialKeyFor: code ].
	special notNil
		ifTrue: [ terminal keyCode: special mod: mod ]
		ifFalse: [
			"Ctrl combos: Squeak may deliver the raw control code (1-26); libvterm
			 wants the base letter + ctrl modifier. Recover it when ctrl is down."
			(evt controlKeyPressed and: [ code between: 1 and: 26 ])
				ifTrue: [ terminal keyChar: (Character value: code + 96) mod: mod ]
				ifFalse: [ terminal keyChar: char mod: mod ] ].
	self forwardInput.
	evt wasHandled: true.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:13'
}
SWATermMorph >> keyboardFocusChange: aBoolean [
	"Redraw so the cursor style (solid vs outline) updates."
	self logEvent: [ 'keyboardFocusChange: ', aBoolean printString ].
	blinkState := true.
	self changed.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 13:06'
}
SWATermMorph >> logEvent: aStringBlock [
	"Print an event-routing diagnostic to the Transcript, but only when the
	 'Debug terminal input events' preference is on. Takes a block so the
	 (possibly costly) string is not built when logging is off."
	self class debugEvents ifTrue: [ Transcript showln: 'SWATerm ', aStringBlock value ]
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 11:07'
}
SWATermMorph >> mouseDown: evt [
	"Grab keyboard focus so typing goes to the shell."
	self logEvent: [ 'mouseDown: at ', evt position printString,
		' yellow=', evt yellowButtonChanged printString ].
	evt hand newKeyboardFocus: self.
	self isDetached ifTrue: [ ^ self reattach ].
	(self openCodeReferenceFor: evt) ifTrue: [ ^ self ].
	(self reportPress: evt) ifTrue: [ ^ self ].
	evt yellowButtonChanged
		ifTrue: [ ^ self yellowButtonActivity: evt shiftPressed ].
	"Left button: begin a text selection."
	selecting := true.
	selectionStart := self cellAtPoint: evt position.
	selectionEnd := selectionStart.
	self gridChanged.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:25'
}
SWATermMorph >> mouseMove: evt [
	"Extend the selection to the current cell while dragging."
	reportedButton ifNotNil: [ | cell |
		cell := self cellAtPoint: evt position.
		terminal mouseMoveRow: cell y col: cell x mod: (self vtermModifiersOf: evt).
		^ self forwardInput ].
	selecting == true ifFalse: [ ^ self ].
	selectionEnd := self cellAtPoint: evt position.
	self gridChanged.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:25'
}
SWATermMorph >> mouseUp: evt [
	"Finish a selection drag. A click without movement clears the selection."
	reportedButton ifNotNil: [ ^ self reportRelease: evt ].
	selecting == true ifFalse: [ ^ self ].
	selecting := false.
	selectionEnd := self cellAtPoint: evt position.
	self hasSelection ifFalse: [ selectionStart := selectionEnd := nil ].
	self gridChanged.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> mouseWheel: evt [
	| cell mod reply |
	pty ifNil: [ ^ self ].
	self isDetached ifTrue: [ ^ self ].
	(evt isWheelUp or: [ evt isWheelDown ]) ifFalse: [ ^ self ].
	cell := self cellAtPoint: evt position.
	mod := 0.
	evt shiftPressed ifTrue: [ mod := mod bitOr: 1 ].
	evt controlKeyPressed ifTrue: [ mod := mod bitOr: 4 ].
	self logEvent: [ 'mouseWheel: ', (evt isWheelUp ifTrue: [ 'up' ] ifFalse: [ 'down' ]), ' at ', cell printString ].
	terminal wheelUp: evt isWheelUp row: cell y col: cell x mod: mod.
	reply := terminal drainOutput.
	reply isEmpty
		ifTrue: [ self scrollHistoryBy: (evt isWheelUp ifTrue: [ 3 ] ifFalse: [ -3 ]) ]
		ifFalse: [ self writeInput: reply ].
	evt wasHandled: true.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 16:14'
}
SWATermMorph >> navigationKeyFor: evt [
	"Map Home/End/PageUp/PageDown/Insert to VTermKey values. Squeak delivers
	 these as low codes that collide with control characters (Home=1 == Ctrl+A,
	 End=4 == Ctrl+D, pageUp=11 == Ctrl+K, pageDown=12 == Ctrl+L, insert=5 ==
	 Ctrl+E), so only treat them as navigation keys when no control key is held --
	 that way a genuine Ctrl+A etc. still passes through to the shell. Answer the
	 VTermKey enum value, or nil if this is not a (bare) navigation key."
	evt controlKeyPressed ifTrue: [ ^ nil ].
	evt commandKeyPressed ifTrue: [ ^ nil ].
	^ evt keyCharacter asInteger caseOf: {
		[ 1 ] -> [ terminal keyHome ].
		[ 4 ] -> [ terminal keyEnd ].
		[ 11 ] -> [ terminal keyPageUp ].
		[ 12 ] -> [ terminal keyPageDown ].
		[ 5 ] -> [ terminal keyInsert ]
	} otherwise: [ nil ]
]

{
	#category : #'code references',
	#'squeak_changestamp' : 'jl-MCPServer 12/3/2026 16:25'
}
SWATermMorph >> openCodeReferenceFor: evt [
	"Answer whether the press was taken by a code reference. Shift still starts a selection."
	| reference |
	self activatesCodeReferences ifFalse: [^ false].
	(evt redButtonChanged and: [evt shiftPressed not]) ifFalse: [^ false].
	reference := self codeReferenceAt: (self cellAtPoint: evt position).
	reference ifNil: [^ false].
	(self valueOfProperty: #codeReferenceHandler)
		ifNil: [reference browse]
		ifNotNil: [:handler | handler value: reference].
	^ true
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 15:07'
}
SWATermMorph >> openInWindow [
	"Open this terminal in a SystemWindow labeled 'Terminal', wired as the window's
	 model so the title-bar menu shows the terminal options. Returns the window."
	^ self openInWindowLabeled: 'Terminal' inWorld: self currentWorld
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 15:18'
}
SWATermMorph >> openInWindowLabeled: aString inWorld: aWorld [
	"Open in a SystemWindow and register myself as its model so the title-bar
	 menu can be extended (see addModelItemsToWindowMenu:)."
	| window |
	window := super openInWindowLabeled: aString inWorld: aWorld.
	window model: self.
	"Size the window so the grid fits exactly, accounting for the title bar/borders."
	window extent: self preferredExtent + (window extent - window layoutBounds extent).
	"Prevent collapsing to an unusable size (roughly a 20x4 grid)."
	window minimumExtent: (20 * cellWidth) @ (4 * cellHeight + 24).
	^ window
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:55'
}
SWATermMorph >> orderedSelection [
	"Return {topLeftCell. bottomRightCell} in reading order (row-major),
	 or nil if there is no selection. Cells are col@row (0-based)."
	| a b |
	self hasSelection ifFalse: [ ^ nil ].
	a := selectionStart.
	b := selectionEnd.
	"reading order: earlier row first; same row -> earlier col first"
	(a y < b y or: [ a y = b y and: [ a x <= b x ] ])
		ifTrue: [ ^ { a. b } ]
		ifFalse: [ ^ { b. a } ]
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'jl-MCPServer 12/7/2026 10:42'
}
SWATermMorph >> paneBounds [
	"Left to right, in the morph's coordinates. Without an emulator, e.g. detached after a restart, there are no cells to tell panes apart."

	terminal ifNil: [^ {self bounds}].
	^ self paneColumnRanges collect: [:range |
		(self left + (range first * cellWidth)) @ self top
			corner: (self left + ((range last + 1) * cellWidth min: self width)) @ self bottom]
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'jl-MCPServer 12/4/2026 13:48'
}
SWATermMorph >> paneColumnRanges [
	"Strips narrower than a pane, a scrollbar or a border, join the pane before them."

	| starts ranges |
	starts := OrderedCollection with: 0.
	self paneEdgeColumns do: [:column | starts add: column].
	ranges := OrderedCollection new.
	starts withIndexDo: [:start :index | | stop |
		stop := index < starts size ifTrue: [(starts at: index + 1) - 1] ifFalse: [terminal cols - 1].
		(ranges notEmpty and: [stop - start + 1 < self class minimumPaneColumns])
			ifTrue: [ranges addLast: (ranges removeLast first to: stop)]
			ifFalse: [ranges addLast: (start to: stop)]].
	(ranges size > 1 and: [ranges first size < self class minimumPaneColumns]) ifTrue: [
		ranges addFirst: (ranges removeFirst first to: ranges removeFirst last)].
	^ ranges asArray
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'jl-MCPServer 12/4/2026 15:55'
}
SWATermMorph >> paneEdgeColumns [
	"Columns where the background changes on at least three of four sampled rows. Nine rows are enough for panes that span the screen, and reading every cell is too slow for the frame loop."

	| counts rows |
	rows := 0 to: terminal rows - 1 by: (terminal rows // 9 max: 1).
	counts := Array new: terminal cols withAll: 0.
	rows do: [:row | | cells previous |
		cells := terminal cellsIn: (self displayRowBytes: row).
		previous := nil.
		(cells first: (cells size min: terminal cols)) doWithIndex: [:cell :index | | background |
			background := (self coloursOf: cell row: row col: index - 1) value.
			(previous notNil and: [background ~= previous]) ifTrue: [
				counts at: index put: (counts at: index) + 1].
			previous := background]].
	^ (1 to: terminal cols) select: [:index | (counts at: index) * 4 >= (rows size * 3)] thenCollect: [:index | index - 1]
]

{
	#category : #clipboard,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:42'
}
SWATermMorph >> paste [
	"Text goes in as typed, framed by ESC[200~ ... ESC[201~ when the application asked for
	 bracketed paste. #clipboardText falls back to the image's own clipboard when the system one
	 holds no text, so a picture is checked first."
	| text |
	pty ifNil: [ ^ self ].
	self clipboardHasOnlyPicture ifTrue: [ ^ self pastePictureSignal ].
	text := Clipboard clipboardText.
	text isEmptyOrNil ifTrue: [ ^ self ].
	self logEvent: [ 'paste ', text size printString, ' chars' ].
	text := text asString copyReplaceAll: (String with: Character lf) with: (String with: Character cr).
	terminal startPaste.
	self forwardInput.
	self writeInput: text utf8Encoded.
	terminal endPaste.
	self forwardInput.
]

{
	#category : #clipboard,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:42'
}
SWATermMorph >> pastePictureSignal [
	"opencode and Claude Code read a picture from the system clipboard themselves; they
	 only need to see a paste: an empty bracketed paste, or Ctrl+V when that mode is off."
	| reply |
	terminal startPaste.
	reply := terminal drainOutput.
	reply isEmpty ifTrue: [
		terminal keyChar: $v mod: 4.
		^ self forwardInput ].
	terminal endPaste.
	self writeInput: reply, terminal drainOutput.
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 12:49'
}
SWATermMorph >> preferredExtent [
	"Size that exactly fits the terminal grid."
	^ (terminal cols * cellWidth) @ (terminal rows * cellHeight)
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 12:55'
}
SWATermMorph >> pty [
	^ pty
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 14:21'
}
SWATermMorph >> ptyClass [
	"Windows has no forkpty; there the shell runs under a pseudo console."
	^ Smalltalk platformName = 'Win32'
		ifTrue: [ SWATermConPty ]
		ifFalse: [ SWATermPty ]
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> pumpOnce [
	"One iteration of the pump: drain PTY -> emulator, and emulator replies -> PTY.
	 Answer true if any data was moved this iteration (so the pump loop can keep
	 going without sleeping while output is still flowing), false when idle."
	| input reply moved |
	self ensureThisProcess ifFalse: [
		"dead after image load: stop the pump WITHOUT touching stale fd/pid via FFI"
		pumpProcess ifNotNil: [ pumpProcess terminate. pumpProcess := nil ].
		^ false ].
	pty ifNil: [ ^ false ].
	input := pty readAvailable.
	input isNil ifTrue: [ self shellEnded. ^ false ].	"EOF: child exited"
	moved := false.
	input isEmpty ifFalse: [
		self logEvent: [ 'pty->emu ', input size printString, ' bytes: ',
			(input asString copyReplaceAll: (String with: (Character value: 27)) with: '<ESC>') ].
		terminal feed: input.
		self scheduleTerminalRefresh.
		moved := true ].
	reply := terminal drainOutput.
	reply isEmpty ifFalse: [
		self logEvent: [ 'emu->pty ', reply size printString, ' bytes' ].
		pty write: reply.
		moved := true ].
	^ moved
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> reattach [
	"Run the remembered command again in this window: a new emulator and a new
	 shell, like reattaching to a multiplexer. The old session's contents are
	 gone and are not recoverable."
	self isDetached ifFalse: [ ^ self ].
	self rebuildTerminal.
	pty respawn: terminal rows cols: terminal cols.
	self startPump.
	self gridChanged
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:35'
}
SWATermMorph >> rebuildTerminal [
	"Give this morph a usable emulator at its current pixel size, whether the old
	 one is gone (detached) or merely dead.
	 Unbinds the external primitives and drops the cached library instances first:
	 after an image load both were built by the dead process, and calling
	 libvterm through them crashed the VM inside vterm_new."
	Smalltalk unbindExternalPrimitives.
	SWATermLibrary resetDefault.
	SWATermKernel32 resetDefault.
	SWATermLibc resetDefault.
	terminal
		ifNil: [ terminal := SWATerm
			rows: ((self height // cellHeight) max: 1)
			cols: ((self width // cellWidth) max: 1) ]
		ifNotNil: [ terminal reinit ]
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:11'
}
SWATermMorph >> repaintCells: cellsByRow [
	| canvas |
	canvas := gridForm getCanvas.
	cellsByRow keysAndValuesDo: [ :row :cells | self repaintRow: row cells: cells on: canvas ].
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> repaintGrid [
	"repaintRow:cells:on: fills whole rows, so only the strip below the last row needs clearing."
	| cellsByRow |
	(gridForm notNil and: [ gridForm extent = self extent ])
		ifFalse: [ gridForm := Form extent: self extent depth: 32 ].
	gridForm getCanvas
		fillRectangle: (0 @ (terminal rows * cellHeight) corner: gridForm extent)
		color: defaultBg.
	self updateCursorCache.
	cellsByRow := Dictionary new.
	0 to: terminal rows - 1 do: [ :row |
		cellsByRow at: row put: (terminal cellsIn: (self displayRowBytes: row)) ].
	self repaintCells: cellsByRow.
	gridValid := true.
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:11'
}
SWATermMorph >> repaintRow: row cells: cells on: aCanvas [
	"Backgrounds are filled in runs: a coloured bar is one fill, not one per cell.
	 All backgrounds go first, so none paints over the right half of a wide glyph."
	| y colours runStart |
	y := row * cellHeight.
	colours := (1 to: cells size) collect: [ :i | self coloursOf: (cells at: i) row: row col: i - 1 ].
	cells isEmpty ifTrue: [
		^ aCanvas fillRectangle: (0 @ y extent: gridForm width @ cellHeight) color: defaultBg ].
	runStart := 1.
	2 to: colours size + 1 do: [ :i |
		(i > colours size or: [ (colours at: i) value ~= (colours at: runStart) value ]) ifTrue: [
			aCanvas
				fillRectangle: ((runStart - 1 * cellWidth) @ y
					corner: (i > colours size ifTrue: [ gridForm width ] ifFalse: [ i - 1 * cellWidth ]) @ (y + cellHeight))
				color: (colours at: runStart) value.
			runStart := i ] ].
	cells doWithIndex: [ :cell :i |
		self drawGlyphOf: cell color: (colours at: i) key at: (i - 1 * cellWidth) @ y on: aCanvas ].
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:25'
}
SWATermMorph >> reportPress: evt [
	"Answer whether the application took the press. libvterm encodes nothing unless it
	 turned on mouse reporting; then the press is withdrawn so libvterm does not keep the
	 button down."
	| button cell reply |
	(pty isNil or: [ evt shiftPressed or: [ self isScrolledBack ] ]) ifTrue: [ ^ false ].
	button := self vtermButtonOf: evt.
	cell := self cellAtPoint: evt position.
	terminal mouseButton: button pressed: true row: cell y col: cell x mod: (self vtermModifiersOf: evt).
	reply := terminal drainOutput.
	reply isEmpty ifTrue: [
		terminal mouseButton: button pressed: false row: cell y col: cell x mod: 0.
		terminal drainOutput.
		^ false ].
	self writeInput: reply.
	reportedButton := button.
	^ true
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:25'
}
SWATermMorph >> reportRelease: evt [
	| cell |
	cell := self cellAtPoint: evt position.
	terminal mouseButton: reportedButton pressed: false row: cell y col: cell x mod: (self vtermModifiersOf: evt).
	reportedButton := nil.
	self forwardInput.
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:02'
}
SWATermMorph >> resetFont [
	"Restore the terminal font to the default point size."
	self fontSize: self class defaultFont pointSize
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'MCPServer 7/27/2026 16:01'
}
SWATermMorph >> resizeWindowToGrid [
	"Resize the enclosing SystemWindow so the current grid (terminal cols x rows)
	 fits exactly at the current cell size, keeping the character dimensions
	 constant when the font size changes. Also refresh the collapse floor. If we
	 are not in a window (bare morph), just size the morph to the grid."
	| window |
	terminal ifNil: [ ^ self ].
	(cellWidth isNil or: [ cellHeight isNil ]) ifTrue: [ ^ self ].
	window := self ownerThatIsA: SystemWindow.
	window isNil ifTrue: [ ^ self extent: self preferredExtent ].
	window minimumExtent: (20 * cellWidth) @ (4 * cellHeight + 24).
	window extent: self preferredExtent + (window extent - window layoutBounds extent)
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 14:53'
}
SWATermMorph >> restartShell [
	"Stop any running shell and start a fresh one for this platform."
	self startShell
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> reviveAfterSnapshot [
	"Called on image startUp (fresh load): the previous process's libvterm
	 handles and PTY are dead (beDead nulled them), so instead of leaving the
	 terminal a corpse, rebuild it and re-run the shell/command it remembered.

	 Order matters:
	  1. terminal reinit -- fresh libvterm emulator at the same grid, so isDead
	     becomes false and drawing/feeding work again.
	  2. pty respawn -- re-fork the remembered command (default bash if none),
	     resized to the current grid.
	  3. startPump -- resume the read/feed/write loop.
	 Idempotent-ish: safe to call on a terminal whose window was already closed
	 (terminal nil -> nothing to do)."
	terminal ifNil: [ ^ self ].
	terminal reinit.
	pty
		ifNil: [ self startShell ]
		ifNotNil: [
			pty respawn: terminal rows cols: terminal cols.
			self startPump ].
	self gridChanged
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:55'
}
SWATermMorph >> rightTrim: aString [
	"Remove trailing spaces from aString."
	| i |
	i := aString size.
	[ i > 0 and: [ (aString at: i) = $  ] ] whileTrue: [ i := i - 1 ].
	^ aString copyFrom: 1 to: i
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> scheduleTerminalRefresh [
	"Sent from the pump process. However many feeds arrive, the UI process runs
	 terminalChanged once per cycle."
	refreshPending == true ifTrue: [ ^ self ].
	refreshPending := true.
	Project current addDeferredUIMessage: [
		refreshPending := false.
		self terminalChanged ].
]

{
	#category : #scrollback,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> scrollHistoryBy: lines [
	"Positive lines scroll back into the history."
	| new |
	terminal ifNil: [ ^ self ].
	new := ((scrollOffset ifNil: [ 0 ]) + lines) max: 0.
	new := new min: terminal scrollbackSize.
	new = (scrollOffset ifNil: [ 0 ]) ifTrue: [ ^ self ].
	scrollOffset := new.
	seenPushedLines := terminal pushedLines.
	self clearSelection.
	self gridChanged.
]

{
	#category : #scrollback,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> scrollToBottom [
	self isScrolledBack ifTrue: [ self scrollHistoryBy: scrollOffset negated ].
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> selectAll [
	"Select the entire visible grid."
	selectionStart := 0 @ 0.
	selectionEnd := (terminal cols - 1) @ (terminal rows - 1).
	self gridChanged.
]

{
	#category : #selection,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> selectedText [
	"Extract the selected text as a String. Linear (stream) selection: from the
	 start cell through the end cell in reading order. Trailing blanks on each
	 spanned row are trimmed and a newline is inserted at row boundaries."
	| sel first last |
	sel := self orderedSelection.
	sel ifNil: [ ^ '' ].
	first := sel first.
	last := sel second.
	^ String streamContents: [ :s |
		first y to: last y do: [ :row |
			| startCol endCol lineStream line cells |
			startCol := row = first y ifTrue: [ first x ] ifFalse: [ 0 ].
			endCol := row = last y ifTrue: [ last x ] ifFalse: [ terminal cols - 1 ].
			lineStream := WriteStream on: (WideString new: 0).
			cells := terminal cellsIn: (self displayRowBytes: row).
			startCol to: endCol do: [ :col |
				lineStream nextPut: (cells at: col + 1) character ].
			line := lineStream contents.
			"trim trailing spaces on full-width row spans (typical terminal copy behavior)"
			row < last y ifTrue: [ line := line withBlanksTrimmed = '' 
				ifTrue: [ '' ] ifFalse: [ self rightTrim: line ] ].
			s nextPutAll: line.
			row < last y ifTrue: [ s nextPut: Character lf ] ] ]
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> shellEnded [
	"The child process closed the PTY. Tear down the pump."
	pty ifNotNil: [ pty close. pty := nil ].
	pumpProcess := nil.
	self gridChanged.
]

{
	#category : #fonts,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:10'
}
SWATermMorph >> shrinkFont [
	self fontSize: (font pointSize - 1 max: 6)
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 16:14'
}
SWATermMorph >> specialKeyFor: code [
	"Map a Squeak key code to a VTermKey enum value, or nil if it is an ordinary char.
	 Squeak: 28=left 29=right 30=up 31=down 8=bs 9=tab 13=cr 27=esc.
	 Note: navigation keys whose codes collide with control characters (Home=1,
	 End=4, pageUp=11, pageDown=12, insert=5) are NOT handled here -- they are
	 resolved in #navigationKeyFor: which also inspects the modifier state, so a
	 real Ctrl+A/Ctrl+D still reaches the shell."
	code = 30 ifTrue: [ ^ terminal keyUp ].
	code = 31 ifTrue: [ ^ terminal keyDown ].
	code = 28 ifTrue: [ ^ terminal keyLeft ].
	code = 29 ifTrue: [ ^ terminal keyRight ].
	code = 13 ifTrue: [ ^ terminal keyEnter ].
	code = 10 ifTrue: [ ^ terminal keyEnter ].
	code = 8 ifTrue: [ ^ terminal keyBackspace ].
	code = 127 ifTrue: [ ^ terminal keyBackspace ].
	code = 9 ifTrue: [ ^ terminal keyTab ].
	code = 27 ifTrue: [ ^ terminal keyEscape ].
	^ nil
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 15:15'
}
SWATermMorph >> startCommand: cmd args: argArray [
	"Spawn a command over a PTY sized to the terminal grid and start pumping."
	self stopShell.
	"The emulator is gone or dead after an image load; rebuild it or the new
	 shell's output is fed to handles from the previous process and nothing
	 renders."
	(terminal isNil or: [ terminal isDead ]) ifTrue: [ self rebuildTerminal ].
	pty := self ptyClass command: cmd args: argArray.
	pty spawnRows: terminal rows cols: terminal cols.
	self startPump.
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:16'
}
SWATermMorph >> startPump [
	"Background process: read PTY output -> feed emulator -> forward emulator
	 replies -> PTY, redrawing when something changed. Runs until PTY closes."
	pumpProcess ifNotNil: [ pumpProcess terminate. pumpProcess := nil ].
	pumpProcess := [
		[ pty notNil and: [ pty masterFd >= 0 ] ] whileTrue: [
			"pumpOnce answers true when it moved data. While output keeps flowing
			 (e.g. `cat` of a big file) keep pumping with no sleep so the child
			 never blocks on a full PTY buffer; only sleep once idle. Cap the
			 burst and yield so a never-ending stream can't starve other processes."
			| burst |
			burst := 0.
			[ self pumpOnce and: [ (burst := burst + 1) < 64 ] ] whileTrue: [ ].
			burst = 0
				ifTrue: [ (Delay forMilliseconds: self idlePollInterval) wait ]
				ifFalse: [ Processor yield ] ]
	] newProcess.
	pumpProcess priority: Processor userBackgroundPriority.
	pumpProcess resume.
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 14:21'
}
SWATermMorph >> startShell [
	"Spawn the platform's interactive shell and start the pump loop."
	| shell |
	shell := self defaultShellCommand.
	^ self startCommand: shell key args: shell value
]

{
	#category : #'stepping and presenter',
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> step [
	| x y |
	blinkState := blinkState not.
	lastCursorPos ifNil: [ ^ self ].
	x := self left + (lastCursorPos x * cellWidth).
	y := self top + (lastCursorPos y * cellHeight).
	self invalidRect: ((x @ y) extent: (cellWidth @ cellHeight)).
]

{
	#category : #'stepping and presenter',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:12'
}
SWATermMorph >> stepTime [
	"Cursor blink interval in milliseconds."
	^ 500
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (SqueakXR) 11/6/2026 14:48'
}
SWATermMorph >> stopShell [
	"Stop the pump and close the PTY."
	pumpProcess ifNotNil: [ pumpProcess terminate. pumpProcess := nil ].
	pty ifNil: [ ^ self ].
	"A pty from a previous VM process holds handles that are no longer ours;
	 closing one calls ClosePseudoConsole on a dangling pointer. Drop it instead
	 and leave the orphaned shell to the OS."
	self ensureThisProcess
		ifTrue: [ pty close ]
		ifFalse: [ pty beDead ].
	pty := nil.
]

{
	#category : #accessing,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 12:49'
}
SWATermMorph >> terminal [
	^ terminal
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:17'
}
SWATermMorph >> terminalChanged [
	"Invalidate the changed rows as ONE rectangle: DamageRecorder does not merge
	 rects that only touch, and each separate rect costs a full pass over the world."
	| rows newSignatures changedCells dirty order |
	terminal ifNil: [ ^ self changed ].
	(cellWidth isNil or: [ cellHeight isNil ]) ifTrue: [ ^ self changed ].
	self followScrollback.
	rows := terminal rows.
	(rowSignatures isNil or: [ rowSignatures size ~= rows ]) ifTrue: [
		rowSignatures := Array new: rows.
		gridValid := false ].
	newSignatures := Array new: rows.
	"The comparison primitive; SequenceableCollection>>= compares in Smalltalk, 15 times slower."
	order := (0 to: 255) asByteArray.
	changedCells := Dictionary new.
	0 to: rows - 1 do: [ :row |
		| bytes |
		"Whole cells, colours included: mc moves its selection bar without changing a character."
		bytes := self displayRowBytes: row.
		newSignatures at: row + 1 put: bytes.
		((rowSignatures at: row + 1) notNil and: [
			(ByteString compare: (rowSignatures at: row + 1) with: bytes collated: order) = 2 ])
				ifFalse: [ changedCells at: row put: (terminal cellsIn: bytes) ] ].
	rowSignatures := newSignatures.
	"The cursor is drawn over gridForm: its old and new rows need invalidating only."
	dirty := changedCells keys asSet.
	lastCursorPos ifNotNil: [ dirty add: lastCursorPos y ].
	self updateCursorCache.
	dirty add: lastCursorPos y.
	dirty := dirty select: [ :row | row between: 0 and: rows - 1 ].
	dirty isEmpty ifTrue: [ ^ self ].
	self gridIsValid ifFalse: [ ^ self changed ].
	self repaintCells: changedCells.
	self invalidRect: ((self left @ (self top + (dirty min * cellHeight)))
		corner: (self right @ (self top + (dirty max + 1 * cellHeight)))).
]

{
	#category : #menu,
	#'squeak_changestamp' : 'MCPServer 7/23/2026 13:11'
}
SWATermMorph >> toggleDebugEvents [
	self class debugEvents: self class debugEvents not
]

{
	#category : #drawing,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> updateCursorCache [
	| cell |
	lastCursorPos := terminal cursorPos.
	cell := terminal cellAt: lastCursorPos y at: lastCursorPos x.
	cursorChar := cell ifNil: [ $  ] ifNotNil: [ cell character ].
]

{
	#category : #geometry,
	#'squeak_changestamp' : 'MCPServer (jl) 11/9/2026 17:43'
}
SWATermMorph >> updateGridForExtent [
	"Derive cols/rows from the current pixel extent and, if they changed, resize
	 the terminal model and the PTY (which signals the child via SIGWINCH)."
	| newCols newRows |
	terminal ifNil: [ ^ self ].
	cellWidth isNil ifTrue: [ ^ self ].
	newCols := (self width // cellWidth) max: 1.
	newRows := (self height // cellHeight) max: 1.
	(newCols = terminal cols and: [ newRows = terminal rows ]) ifTrue: [ ^ self ].
	terminal resizeRows: newRows cols: newCols.
	pty ifNotNil: [ pty resizeRows: newRows cols: newCols ].
	"Clamp any selection to the new bounds."
	self clampSelection.
	self gridChanged.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:25'
}
SWATermMorph >> vtermButtonOf: evt [
	evt yellowButtonChanged ifTrue: [ ^ 3 ].
	evt blueButtonChanged ifTrue: [ ^ 2 ].
	^ 1
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer (jl) 11/13/2026 14:25'
}
SWATermMorph >> vtermModifiersOf: evt [
	"See #keyStroke: for why command only counts as Alt without Ctrl."
	| mod |
	mod := 0.
	evt shiftPressed ifTrue: [ mod := mod bitOr: 1 ].
	(evt commandKeyPressed and: [ evt controlKeyPressed not ]) ifTrue: [ mod := mod bitOr: 2 ].
	evt controlKeyPressed ifTrue: [ mod := mod bitOr: 4 ].
	^ mod
]

{
	#category : #'stepping and presenter',
	#'squeak_changestamp' : 'MCPServer 7/27/2026 15:12'
}
SWATermMorph >> wantsSteps [
	"Blink the cursor."
	^ true
]

{
	#category : #'initialize-release',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 13:11'
}
SWATermMorph >> windowIsClosing [
	"Sent by our hosting SystemWindow when it is closed: tear down the shell
	 and release libvterm."
	self stopShell.
	terminal ifNotNil: [ terminal free. terminal := nil ].
]

{
	#category : #shell,
	#'squeak_changestamp' : 'MCPServer (jl) 11/11/2026 11:16'
}
SWATermMorph >> writeInput: bytes [
	lastInputTime := Time millisecondClockValue.
	pty write: bytes.
]

{
	#category : #'event handling',
	#'squeak_changestamp' : 'MCPServer 7/23/2026 14:56'
}
SWATermMorph >> yellowButtonActivity: shiftPressed [
	"Pop up the terminal context menu (copy/paste)."
	| menu |
	menu := MenuMorph new.
	self addTerminalItemsToMenu: menu.
	menu popUpInWorld: self world
]
