
INCLUDE Irvine32.inc
INCLUDELIB Irvine32.lib
INCLUDELIB kernel32.lib
INCLUDELIB user32.lib

IFNDEF GetAsyncKeyState
    GetAsyncKeyState PROTO, virtualKey:DWORD
ENDIF

; Constants, macro, structures and procedure prototypes.
MAX_WORD = 16
MAX_LINE = 128
SENT_LEN = 64
SENT_COUNT = 10
WORDS_PER_LEVEL = 5
LEVELS = 3
TOP_COUNT = 5
DEMO_MODE = 0                 ; set to 1 for a fixed word in each level

SAY MACRO message
    mov edx, OFFSET message
    call WriteString
ENDM

ScoreValue UNION
    number DWORD ?
    rawBytes BYTE 4 DUP(?)
ScoreValue ENDS
ScoreEntry STRUCT
    points ScoreValue <>
ScoreEntry ENDS

; Procedure declarations for the single-file build.
InitWord PROTO, levelNum:DWORD
InitCustomWord PROTO
ExtractWordFromSentence PROTO
RevealLetter PROTO, letterCode:DWORD
CountHidden PROTO, lowIndex:DWORD, highIndex:DWORD
NearestHidden PROTO
HiddenGroups PROTO
FindPair PROTO
NormalizeLetter PROTO
LoadScores PROTO
SaveScores PROTO
InsertScore PROTO, newScore:DWORD
ShowScores PROTO

.data

; Game state
secretWord BYTE MAX_WORD DUP(0)
wordMask   BYTE MAX_WORD DUP(0)
wordLen    DWORD 0
usedBits   DWORD 0           ; bit 0 = A, bit 25 = Z

; Game mode: 0 = bank word, 1 = custom word, 2 = word in a sentence
gameMode       DWORD 0
customLine     BYTE MAX_LINE DUP(0)
bestWord       BYTE MAX_WORD DUP(0)
tempWord       BYTE MAX_WORD DUP(0)
activeSentence BYTE SENT_LEN DUP(0)

; 10 pre-made sentences (64 bytes each, blanks at start, middle, and end).
sentenceBank   BYTE "____ translates mnemonics into machine code.", 20 DUP(0)
               BYTE "A ____ loop repeats until ECX reaches zero.", 21 DUP(0)
               BYTE "A ____ searches a sorted array in O(log n).", 21 DUP(0)
               BYTE "The ____ stores return addresses and locals.", 20 DUP(0)
               BYTE "A ____ connects two nodes in a graph.", 27 DUP(0)
               BYTE "____ memory is cleared when the PC turns off.", 19 DUP(0)
               BYTE "A CPU ____ holds small fast data inside it.", 21 DUP(0)
               BYTE "Every recursive function needs a base ____.", 21 DUP(0)
               BYTE "Two instructions can share the same ____.", 23 DUP(0)
               BYTE "____ sorts adjacent items by swapping them.", 21 DUP(0)

sentenceAnswers BYTE "ASSEMBLER",7 DUP(0)
                BYTE "WHILE",11 DUP(0)
                BYTE "BINARY",10 DUP(0)
                BYTE "STACK",11 DUP(0)
                BYTE "EDGE",12 DUP(0)
                BYTE "RAM",13 DUP(0)
                BYTE "REGISTER",8 DUP(0)
                BYTE "CASE",12 DUP(0)
                BYTE "OPCODE",10 DUP(0)
                BYTE "BUBBLE",10 DUP(0)

; 2D numeric array: row = difficulty, column = lives / time in ms.
levelSettings DWORD 6,0, 5,60000, 4,35000
levelFactors REAL4 1.0, 1.5, 2.0
levelIndex DWORD 0
lives      DWORD 0
maxLives   DWORD 0
timeLimit  DWORD 0
startTick  DWORD 0
lastSecond DWORD 0FFFFFFFFh
remaining  DWORD 0
score      DWORD 0
keyCode    DWORD 0
inputHandle DWORD 0
outputHandle DWORD 0
keyRecord INPUT_RECORD <>
recordsRead DWORD 0
cursorOrigin COORD <0,0>

menuText BYTE "===== HANGMAN CHALLENGE =====",13,10
    BYTE "1. Play",13,10
    BYTE "2. High scores",13,10
    BYTE "3. Instructions",13,10
    BYTE "4. Exit",13,10
    BYTE "5. Custom word",13,10
    BYTE "6. Word in a sentence",13,10
    BYTE "Choice: ",0
customWordPrompt BYTE "Enter a custom word (A-Z, max 15): ",0
customBadText BYTE "No valid A-Z word found. Try again.",13,10,0
customReadyText BYTE "Word locked and hidden. Choose difficulty...",13,10,0
sentenceLabel BYTE "Sentence: ",0
levelText BYTE "Choose difficulty:",13,10
    BYTE "1. Easy (6 lives, no timer)",13,10
    BYTE "2. Medium (5 lives, 60 seconds)",13,10
    BYTE "3. Hard (4 lives, 35 seconds)",13,10
    BYTE "ESC. Back",13,10,0
rulesText BYTE "Guess A-Z, one letter at a time. No Enter required.",13,10
    BYTE "Correct guesses reveal every occurrence of a letter.",13,10
    BYTE "A wrong guess costs one life; repeats cost nothing.",13,10
    BYTE "? = one-letter hint (1 life; needs at least 2).",13,10
    BYTE "! = two-letter hint (2 lives; needs at least 3).",13,10
    BYTE "A two-letter hint needs distinct letters at least 2 positions apart.",13,10
    BYTE "ESC = abandon the round. Scores are saved only on wins.",13,10,0
pauseText BYTE 13,10,"Press ENTER to return...",0
wordText BYTE "Word: ",0
livesText BYTE "Lives: ",0
usedText BYTE "Guessed: ",0
groupsText BYTE "Hidden groups: ",0
timeText BYTE "Time left (s): ",0
noTimeText BYTE "Unlimited",0
promptText BYTE 13,10,"A-Z = guess | ? = hint | ! = double hint | ESC = quit",13,10,0
okText BYTE "Correct!",0
wrongText BYTE "Wrong letter!",0
repeatText BYTE "Already guessed.",0
invalidText BYTE "Use A-Z, ?, ! or ESC.",0
hintText BYTE "Hint revealed!",0
noHintText BYTE "Not enough lives or no suitable hint.",0
winText BYTE "You won! Score: ",0
loseText BYTE "You lost. The word was: ",0
quitText BYTE "Round abandoned.",0
saveErrorText BYTE 13,10,"Warning: leaderboard could not be saved.",0
blankText BYTE 0
statusPtr DWORD OFFSET blankText

; Seven art rows, each exactly 32 bytes; row index = drawing stage.
artRows BYTE "[     ]",0,24 DUP(0)
        BYTE "[  O  ]",0,24 DUP(0)
        BYTE "[  O  |  | ]",0,19 DUP(0)
        BYTE "[  O /|  | ]",0,19 DUP(0)
        BYTE "[  O /|\ | ]",0,19 DUP(0)
        BYTE "[  O /|\ / ]",0,19 DUP(0)
        BYTE "[  O /|\ /\]",0,19 DUP(0)

baseReal REAL4 ?
bonusReal REAL4 ?
finalReal REAL4 ?
ten DWORD 10
fifteen DWORD 15
pairFirst DWORD ?
pairSecond DWORD ?

; Leaderboard data
scoreTable ScoreEntry TOP_COUNT DUP(<>)
fileBuffer BYTE (4+TOP_COUNT*4) DUP(0)
fileMagic BYTE "HGM1"
fileName BYTE "hangman_scores.dat",0
fileHandle DWORD ?
byteCount DWORD ?
ioOK DWORD ?
heading BYTE "===== TOP FIVE SCORES =====",13,10,0
emptySlot BYTE "--",0
rankDot BYTE ". ",0
noScores BYTE "No winning scores yet.",13,10,0
filledText BYTE "Occupied slots: ",0

; Word bank and algorithm data
wordBank BYTE "APPLE",11 DUP(0)
         BYTE "TIGER",11 DUP(0)
         BYTE "HOUSE",11 DUP(0)
         BYTE "ROBOT",11 DUP(0)
         BYTE "MANGO",11 DUP(0)
         BYTE "POINTER",9 DUP(0)
         BYTE "NETWORK",9 DUP(0)
         BYTE "SCIENCE",9 DUP(0)
         BYTE "DISPLAY",9 DUP(0)
         BYTE "KEYBOARD",8 DUP(0)
         BYTE "ALGORITHM",7 DUP(0)
         BYTE "ASSEMBLER",7 DUP(0)
         BYTE "RECURSION",7 DUP(0)
         BYTE "PROCESSOR",7 DUP(0)
         BYTE "ENCRYPTION",6 DUP(0)
seedValue DWORD 0
queueNodes DWORD MAX_WORD DUP(0)
stackNodes DWORD MAX_WORD DUP(0)
pairNodes DWORD 2 DUP(0)

.code

; ===== MAIN PROCEDURES =====
MenuKey PROC
readEvent:
    INVOKE ReadConsoleInput, inputHandle, ADDR keyRecord, 1, ADDR recordsRead
    test eax,eax
    jz inputError
    cmp recordsRead,1
    jne readEvent
    cmp WORD PTR keyRecord,1
    jne readEvent
    cmp DWORD PTR [keyRecord+4],0
    je readEvent
    movzx eax,BYTE PTR [keyRecord+14]
    test eax,eax
    jz readEvent
    ret
inputError:
    mov eax,27
    ret
MenuKey ENDP

WaitEscapeRelease PROC
releaseLoop:
    INVOKE GetAsyncKeyState,27
    test ax,8000h
    jz releaseDone
    INVOKE Sleep,20
    jmp releaseLoop
releaseDone:
    INVOKE FlushConsoleInputBuffer,inputHandle
    ret
WaitEscapeRelease ENDP

PauseMenu PROC
    SAY pauseText
waitEnter:
    call MenuKey
    cmp eax,13
    je pauseDone
    cmp eax,27
    jne waitEnter
    call WaitEscapeRelease
pauseDone:
    ret
PauseMenu ENDP

GetRemaining PROC
    INVOKE GetTickCount
    sub eax,startTick
    cmp eax,timeLimit
    jae expired
    mov edx,timeLimit
    sub edx,eax
    lea eax,[edx+999]
    xor edx,edx
    mov ecx,1000
    div ecx
    ret
expired:
    xor eax,eax
    ret
GetRemaining ENDP

DrawGame PROC USES ebx esi edi
    call Clrscr
    INVOKE SetConsoleCursorPosition,outputHandle,cursorOrigin
    mov eax,maxLives
    sub eax,lives
    mov ebx,6
    mul ebx
    div maxLives
    shl eax,5
    lea edx,artRows[eax]
    call WriteString
    call Crlf
    cmp gameMode,2
    jne skipSentence
    SAY sentenceLabel
    mov edx,OFFSET activeSentence
    call WriteString
    call Crlf
skipSentence:
    SAY wordText
    mov edx,OFFSET wordMask
    call WriteString
    call Crlf
    SAY livesText
    mov eax,lives
    call WriteDec
    call Crlf
    SAY usedText
    xor esi,esi
    mov ecx,26
letterLoop:
    bt usedBits,esi
    jnc skipPrint
    mov eax,esi
    add al,'A'
    push ecx
    call WriteChar
    mov al,' '
    call WriteChar
    pop ecx
skipPrint:
    inc esi
    loop letterLoop
    call Crlf
    SAY groupsText
    call HiddenGroups
    call WriteDec
    call Crlf
    SAY timeText
    cmp timeLimit,0
    je unlimited
    mov eax,remaining
    call WriteDec
    jmp showPrompt
unlimited:
    SAY noTimeText
showPrompt:
    SAY promptText
    mov edx,statusPtr
    call WriteString
    call Crlf
    ret
DrawGame ENDP

MarkLetter PROC USES ecx edx
    mov ecx,eax
    sub ecx,'A'
    mov edx,1
    shl edx,cl
    or usedBits,edx
    ret
MarkLetter ENDP

CalculateScore PROC
    finit
    fild wordLen
    fimul ten
    fstp baseReal
    fild lives
    fimul fifteen
    fstp bonusReal
    mov eax,levelIndex
    fld baseReal
    fadd bonusReal
    fmul levelFactors[eax*4]
    fstp finalReal
    fld finalReal
    fistp score
    ret
CalculateScore ENDP

; Safe scanner: uses EDI as index into customLine (0..MAX_LINE-1).
ExtractWordFromSentence PROC USES ebx esi edi
    LOCAL curLen:DWORD, bestLen:DWORD
    mov curLen,0
    mov bestLen,0

    lea edi,tempWord
    mov ecx,MAX_WORD
    xor eax,eax
    rep stosb
    lea edi,bestWord
    mov ecx,MAX_WORD
    xor eax,eax
    rep stosb

    xor edi,edi
scanLoop:
    cmp edi,MAX_LINE-1
    jae endToken
    movzx eax,BYTE PTR customLine[edi]
    test al,al
    jz endToken
    call NormalizeLetter
    test eax,eax
    jz endToken

    mov ebx,curLen
    cmp ebx,MAX_WORD-1
    jae nextChar
    mov tempWord[ebx],al
    inc curLen
    jmp nextChar

endToken:
    mov ebx,curLen
    test ebx,ebx
    jz checkNull
    cmp ebx,bestLen
    jbe resetCur
    mov bestLen,ebx
    push edi
    lea esi,tempWord
    lea edi,bestWord
    mov ecx,MAX_WORD
    cld
    rep movsb
    pop edi
resetCur:
    push edi
    lea edi,tempWord
    mov ecx,MAX_WORD
    xor eax,eax
    rep stosb
    pop edi
    mov curLen,0
checkNull:
    cmp edi,MAX_LINE-1
    jae doneScan
    cmp BYTE PTR customLine[edi],0
    je doneScan
nextChar:
    inc edi
    jmp scanLoop

doneScan:
    cmp bestLen,0
    je noWord
    mov eax,1
    ret
noWord:
    xor eax,eax
    ret
ExtractWordFromSentence ENDP

InitCustomWord PROC USES esi edi
    lea esi,bestWord
    lea edi,secretWord
    mov ecx,MAX_WORD
    cld
    rep movsb

    mov edi,OFFSET secretWord
    xor eax,eax
    mov ecx,MAX_WORD
    repne scasb
    mov eax,MAX_WORD-1
    sub eax,ecx
    mov wordLen,eax

    lea edi,wordMask
    mov ecx,MAX_WORD
    xor eax,eax
    rep stosb
    lea edi,wordMask
    mov ecx,wordLen
    mov al,'_'
    rep stosb
    ret
InitCustomWord ENDP

InitSentenceRound PROC USES esi edi
    mov eax,SENT_COUNT
    call RandomRange
    mov ebx,eax

    shl eax,6                   ; index * SENT_LEN (64)
    lea esi,sentenceBank[eax]
    lea edi,activeSentence
    mov ecx,SENT_LEN
    cld
    rep movsb

    mov eax,ebx
    shl eax,4                   ; index * MAX_WORD (16)
    lea esi,sentenceAnswers[eax]
    lea edi,secretWord
    mov ecx,MAX_WORD
    cld
    rep movsb

    mov edi,OFFSET secretWord
    xor eax,eax
    mov ecx,MAX_WORD
    repne scasb
    mov eax,MAX_WORD-1
    sub eax,ecx
    mov wordLen,eax

    lea edi,wordMask
    mov ecx,MAX_WORD
    xor eax,eax
    rep stosb
    lea edi,wordMask
    mov ecx,wordLen
    mov al,'_'
    rep stosb
    ret
InitSentenceRound ENDP

SetupCustomWord PROC
retryWord:
    call Clrscr
    SAY customWordPrompt
    lea edi,customLine
    mov ecx,MAX_LINE
    xor eax,eax
    rep stosb
    mov edx,OFFSET customLine
    mov ecx,MAX_LINE-1
    call ReadString
    call ExtractWordFromSentence
    test eax,eax
    jnz lockWord
    SAY customBadText
    call PauseMenu
    jmp retryWord
lockWord:
    mov gameMode,1
    call Clrscr
    SAY customReadyText
    mov eax,800
    call Delay
    ret
SetupCustomWord ENDP

PlayRound PROC USES ebx esi edi
    call Clrscr
    SAY levelText
chooseLevel:
    call MenuKey
    cmp eax,27
    je cancelLevel
    cmp eax,'1'
    jl chooseLevel
    cmp eax,'3'
    jg chooseLevel
    sub eax,'1'
    mov levelIndex,eax
    mov esi,eax
    mov eax,levelSettings[esi*8]
    mov lives,eax
    mov maxLives,eax
    mov eax,levelSettings[esi*8+4]
    mov timeLimit,eax

    cmp gameMode,1
    je initCustom
    cmp gameMode,2
    je initSent
    INVOKE InitWord,levelIndex
    jmp afterWordInit
initCustom:
    call InitCustomWord
    jmp afterWordInit
initSent:
    call InitSentenceRound
afterWordInit:
    mov usedBits,0
    mov statusPtr,OFFSET blankText
    mov lastSecond,0FFFFFFFFh
    INVOKE FlushConsoleInputBuffer,inputHandle
    INVOKE GetTickCount
    mov startTick,eax
redraw:
    cmp timeLimit,0
    je render
    call GetRemaining
    mov remaining,eax
    mov lastSecond,eax
    test eax,eax
    jz lost
render:
    call DrawGame
pollKey:
    cmp timeLimit,0
    je readGameKey
    call GetRemaining
    test eax,eax
    jz lost
    cmp eax,lastSecond
    jne redraw
readGameKey:
    call ReadKey
    jz waitBriefly
    movzx eax,al
    cmp eax,27
    je abandoned
    cmp eax,'?'
    je singleHint
    cmp eax,'!'
    je doubleHint
    call NormalizeLetter
    test eax,eax
    jz badKey
    mov keyCode,eax
    mov ecx,eax
    sub ecx,'A'
    bt usedBits,ecx
    jc repeated
    call MarkLetter
    INVOKE RevealLetter,keyCode
    test eax,eax
    jz wrongGuess
    mov statusPtr,OFFSET okText
    jmp checkRound
wrongGuess:
    dec lives
    mov statusPtr,OFFSET wrongText
    jmp checkRound
repeated:
    mov statusPtr,OFFSET repeatText
    jmp redraw
badKey:
    mov statusPtr,OFFSET invalidText
    jmp redraw
waitBriefly:
    mov eax,25
    call Delay
    jmp pollKey
singleHint:
    cmp lives,2
    jb hintUnavailable
    call NearestHidden
    cmp eax,0FFFFFFFFh
    je hintUnavailable
    movzx eax,secretWord[eax]
    mov keyCode,eax
    call MarkLetter
    INVOKE RevealLetter,keyCode
    dec lives
    jmp hintUsed
doubleHint:
    cmp lives,3
    jb hintUnavailable
    call FindPair
    test eax,eax
    jz hintUnavailable
    mov pairFirst,eax
    mov pairSecond,edx
    call MarkLetter
    INVOKE RevealLetter,pairFirst
    mov eax,pairSecond
    call MarkLetter
    INVOKE RevealLetter,pairSecond
    sub lives,2
hintUsed:
    mov statusPtr,OFFSET hintText
    jmp checkRound
hintUnavailable:
    mov statusPtr,OFFSET noHintText
    jmp redraw
checkRound:
    cmp lives,0
    je lost
    INVOKE CountHidden,0,wordLen
    test eax,eax
    jz won
    jmp redraw
won:
    call DrawGame
    call CalculateScore
    SAY winText
    mov eax,score
    call WriteDec
    INVOKE InsertScore,score
    call SaveScores
    test eax,eax
    jnz endRound
    SAY saveErrorText
    jmp endRound
lost:
    mov remaining,0
    call DrawGame
    SAY loseText
    mov edx,OFFSET secretWord
    call WriteString
    jmp endRound
abandoned:
    call WaitEscapeRelease
    SAY quitText
endRound:
    mov gameMode,0
    call Crlf
    INVOKE FlushConsoleInputBuffer,inputHandle
    call PauseMenu
    ret
cancelLevel:
    mov gameMode,0
    call WaitEscapeRelease
    ret
PlayRound ENDP

main PROC
    INVOKE GetStdHandle,STD_INPUT_HANDLE
    mov inputHandle,eax
    INVOKE GetStdHandle,STD_OUTPUT_HANDLE
    mov outputHandle,eax
    call Randomize
    call LoadScores
mainMenu:
    call Clrscr
    SAY menuText
    call MenuKey
    cmp eax,'1'
    je playOption
    cmp eax,'2'
    je scoreOption
    cmp eax,'3'
    je rulesOption
    cmp eax,'4'
    je exitProgram
    cmp eax,'5'
    je customWordOption
    cmp eax,'6'
    je sentenceOption
    cmp eax,27
    je exitProgram
    jmp mainMenu
playOption:
    mov gameMode,0
    call PlayRound
    jmp mainMenu
customWordOption:
    call SetupCustomWord
    call PlayRound
    jmp mainMenu
sentenceOption:
    mov gameMode,2
    call PlayRound
    jmp mainMenu
scoreOption:
    call Clrscr
    call ShowScores
    call PauseMenu
    jmp mainMenu
rulesOption:
    call Clrscr
    SAY rulesText
    call PauseMenu
    jmp mainMenu
exitProgram:
    INVOKE ExitProcess,0
main ENDP

; ===== SCORES PROCEDURES =====
EncodeScore PROC
    clc
    rcl eax,1
    rol eax,5
    xor eax,05A17C3D2h
    ret
EncodeScore ENDP

DecodeScore PROC
    xor eax,05A17C3D2h
    ror eax,5
    clc
    rcr eax,1
    ret
DecodeScore ENDP

SortScores PROC USES ebx esi edi
    mov edi,TOP_COUNT-1
outerPass:
    xor esi,esi
    mov ecx,edi
innerPass:
    mov eax,DWORD PTR scoreTable[esi*4]
    mov ebx,DWORD PTR scoreTable[esi*4+4]
    cmp eax,ebx
    jae inOrder
    xchg eax,DWORD PTR scoreTable[esi*4+4]
    mov DWORD PTR scoreTable[esi*4],eax
inOrder:
    inc esi
    loop innerPass
    dec edi
    jnz outerPass
    ret
SortScores ENDP

FindScore PROC USES ebx esi edi, targetScore:DWORD
    xor esi,esi
    mov edi,TOP_COUNT-1
    mov edx,0FFFFFFFFh
searchLoop:
    cmp esi,edi
    jg searchDone
    lea ebx,[esi+edi]
    shr ebx,1
    mov eax,DWORD PTR scoreTable[ebx*4]
    cmp eax,targetScore
    je present
    ja searchRight
    lea edi,[ebx-1]
    jmp searchLoop
searchRight:
    lea esi,[ebx+1]
    jmp searchLoop
present:
    mov edx,ebx
    lea edi,[ebx-1]
    jmp searchLoop
searchDone:
    mov eax,edx
    ret
FindScore ENDP

InsertScore PROC, newScore:DWORD
    mov eax,DWORD PTR scoreTable[(TOP_COUNT-1)*4]
    cmp eax,newScore
    cmovb eax,newScore
    mov DWORD PTR scoreTable[(TOP_COUNT-1)*4],eax
    call SortScores
    ret
InsertScore ENDP

ClearScores PROC USES edi
    lea edi,scoreTable
    mov ecx,TOP_COUNT*4
    xor eax,eax
    cld
    rep stosb
    ret
ClearScores ENDP

LoadScores PROC USES esi edi ebx
    call ClearScores
    INVOKE CreateFile,ADDR fileName,GENERIC_READ,FILE_SHARE_READ,0,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,0
    cmp eax,0FFFFFFFFh
    je loadDone
    mov fileHandle,eax
    INVOKE ReadFile,fileHandle,ADDR fileBuffer,SIZEOF fileBuffer,ADDR byteCount,0
    mov ioOK,eax
    INVOKE CloseHandle,fileHandle
    cmp ioOK,0
    je loadDone
    cmp byteCount,SIZEOF fileBuffer
    jne loadDone
    mov esi,OFFSET fileBuffer
    mov edi,OFFSET fileMagic
    mov ecx,4
    cld
    repe cmpsb
    jne loadDone
    xor ebx,ebx
readScores:
    lea esi,fileBuffer[ebx*4+4]
    lodsb
    and al,3Fh
    cmp al,12h
    jne corruptFile
    dec esi
    mov eax,DWORD PTR [esi]
    xor eax,05A17C3D2h
    ror eax,5
    test eax,1
    jnz corruptFile
    mov eax,DWORD PTR [esi]
    call DecodeScore
    cmp eax,9999
    ja corruptFile
    mov DWORD PTR scoreTable[ebx*4],eax
    inc ebx
    cmp ebx,TOP_COUNT
    jb readScores
    call SortScores
    jmp loadDone
corruptFile:
    call ClearScores
loadDone:
    ret
LoadScores ENDP

SaveScores PROC USES esi edi ebx
    mov esi,OFFSET fileMagic
    mov edi,OFFSET fileBuffer
    mov ecx,4
    cld
    rep movsb
    xor ebx,ebx
encodeLoop:
    mov eax,DWORD PTR scoreTable[ebx*4]
    call EncodeScore
    mov DWORD PTR fileBuffer[ebx*4+4],eax
    inc ebx
    cmp ebx,TOP_COUNT
    jb encodeLoop
    INVOKE CreateFile,ADDR fileName,GENERIC_WRITE,0,0,CREATE_ALWAYS,FILE_ATTRIBUTE_NORMAL,0
    cmp eax,0FFFFFFFFh
    je saveFailed
    mov fileHandle,eax
    INVOKE WriteFile,fileHandle,ADDR fileBuffer,SIZEOF fileBuffer,ADDR byteCount,0
    mov ioOK,eax
    INVOKE CloseHandle,fileHandle
    test eax,eax
    jz saveFailed
    cmp ioOK,0
    je saveFailed
    cmp byteCount,SIZEOF fileBuffer
    jne saveFailed
    mov eax,1
    ret
saveFailed:
    xor eax,eax
    ret
SaveScores ENDP

ShowScores PROC USES esi
    SAY heading
    SAY filledText
    INVOKE FindScore,0
    cmp eax,0FFFFFFFFh
    jne printFilled
    mov eax,TOP_COUNT
printFilled:
    call WriteDec
    call Crlf
    cmp DWORD PTR scoreTable[0],0
    jne displayRanks
    SAY noScores
displayRanks:
    xor esi,esi
rankLoop:
    mov eax,esi
    inc eax
    call WriteDec
    SAY rankDot
    mov eax,DWORD PTR scoreTable[esi*4]
    test eax,eax
    jz showEmpty
    call WriteDec
    jmp nextRank
showEmpty:
    SAY emptySlot
nextRank:
    call Crlf
    inc esi
    cmp esi,TOP_COUNT
    jb rankLoop
    ret
ShowScores ENDP

; ===== ALGORITHMS PROCEDURES =====
NextRandom PROC
    mov eax,seedValue
    imul eax,1664525
    add eax,1013904223
    mov seedValue,eax
    ret
NextRandom ENDP

InitWord PROC USES esi edi, levelNum:DWORD
IF DEMO_MODE EQ 1
    xor eax,eax
ELSE
    mov eax,1000000
    call RandomRange
    push eax
    INVOKE GetTickCount
    pop edx
    xor eax,edx
    mov seedValue,eax
    call NextRandom
    xor edx,edx
    mov ecx,WORDS_PER_LEVEL
    div ecx
    mov eax,edx
ENDIF
    mov ecx,levelNum
    imul ecx,WORDS_PER_LEVEL
    add eax,ecx
    shl eax,4
    lea esi,wordBank[eax]
    mov edi,OFFSET secretWord
    mov ecx,MAX_WORD
    cld
    rep movsb

    mov edi,OFFSET secretWord
    xor eax,eax
    mov ecx,MAX_WORD
    repne scasb
    mov eax,MAX_WORD-1
    sub eax,ecx
    mov wordLen,eax

    mov edi,OFFSET wordMask
    xor eax,eax
    mov ecx,MAX_WORD
    rep stosb
    mov edi,OFFSET wordMask
    mov ecx,wordLen
    mov al,'_'
    rep stosb
    ret
InitWord ENDP

FloodReveal PROC USES ebx esi, startPos:SDWORD, letterCode:DWORD
    mov esi,startPos
    cmp esi,0
    jl floodStop
    cmp esi,wordLen
    jae floodStop
    cmp wordMask[esi],'_'
    jne floodStop
    mov ebx,letterCode
    cmp secretWord[esi],bl
    jne floodStop
    mov wordMask[esi],bl
    lea eax,[esi-1]
    INVOKE FloodReveal,eax,letterCode
    lea eax,[esi+1]
    INVOKE FloodReveal,eax,letterCode
floodStop:
    ret
FloodReveal ENDP

RevealLetter PROC USES esi ebx edi, letterCode:DWORD
    xor ebx,ebx
    xor esi,esi
    mov edi,OFFSET secretWord
    mov ecx,wordLen
    jecxz revealDone
scanLetter:
    mov al,[edi+esi]
    mov edx,letterCode
    cmp al,dl
    jne nextLetter
    mov ebx,1
    push ecx
    INVOKE FloodReveal,esi,letterCode
    pop ecx
nextLetter:
    inc esi
    loop scanLetter
revealDone:
    mov eax,ebx
    ret
RevealLetter ENDP

CountHidden PROC USES ebx, lowIndex:DWORD, highIndex:DWORD
    LOCAL midpoint:DWORD
    mov eax,highIndex
    sub eax,lowIndex
    jz countZero
    cmp eax,1
    je countOne
    shr eax,1
    add eax,lowIndex
    mov midpoint,eax
    INVOKE CountHidden,lowIndex,midpoint
    mov ebx,eax
    INVOKE CountHidden,midpoint,highIndex
    add eax,ebx
    ret
countOne:
    mov edx,lowIndex
    xor eax,eax
    cmp wordMask[edx],'_'
    sete al
    ret
countZero:
    xor eax,eax
    ret
CountHidden ENDP

NearestHidden PROC USES ebx esi edi
    LOCAL headIndex:DWORD, tailIndex:DWORD, visited:DWORD
    mov eax,wordLen
    test eax,eax
    jz bfsNone
    shr eax,1
    mov queueNodes[0],eax
    mov headIndex,0
    mov tailIndex,1
    mov visited,0
    bts visited,eax
bfsLoop:
    mov ebx,headIndex
    cmp ebx,tailIndex
    jae bfsNone
    mov esi,queueNodes[ebx*4]
    inc headIndex
    cmp wordMask[esi],'_'
    je bfsFound
    lea edi,[esi-1]
    cmp edi,0
    jl bfsRight
    bt visited,edi
    jc bfsRight
    bts visited,edi
    mov ebx,tailIndex
    mov queueNodes[ebx*4],edi
    inc tailIndex
bfsRight:
    lea edi,[esi+1]
    cmp edi,wordLen
    jae bfsLoop
    bt visited,edi
    jc bfsLoop
    bts visited,edi
    mov ebx,tailIndex
    mov queueNodes[ebx*4],edi
    inc tailIndex
    jmp bfsLoop
bfsFound:
    mov eax,esi
    ret
bfsNone:
    mov eax,0FFFFFFFFh
    ret
NearestHidden ENDP

HiddenGroups PROC USES ebx esi edi
    LOCAL visited:DWORD, stackSize:DWORD, groupCount:DWORD
    mov visited,0
    mov groupCount,0
    xor esi,esi
componentLoop:
    cmp esi,wordLen
    jae dfsDone
    cmp wordMask[esi],'_'
    jne nextVertex
    bt visited,esi
    jc nextVertex
    inc groupCount
    bts visited,esi
    mov stackNodes[0],esi
    mov stackSize,1
dfsLoop:
    cmp stackSize,0
    je nextVertex
    dec stackSize
    mov ebx,stackSize
    mov edi,stackNodes[ebx*4]
    lea eax,[edi-1]
    cmp eax,0
    jl dfsRight
    cmp wordMask[eax],'_'
    jne dfsRight
    bt visited,eax
    jc dfsRight
    bts visited,eax
    mov ebx,stackSize
    mov stackNodes[ebx*4],eax
    inc stackSize
dfsRight:
    lea eax,[edi+1]
    cmp eax,wordLen
    jae dfsLoop
    cmp wordMask[eax],'_'
    jne dfsLoop
    bt visited,eax
    jc dfsLoop
    bts visited,eax
    mov ebx,stackSize
    mov stackNodes[ebx*4],eax
    inc stackSize
    jmp dfsLoop
nextVertex:
    inc esi
    jmp componentLoop
dfsDone:
    mov eax,groupCount
    ret
HiddenGroups ENDP

PickPair PROC USES esi ebx edi, depthNum:DWORD, startPos:DWORD
    mov ebx,depthNum
    cmp ebx,2
    je pairSuccess
    mov esi,startPos
tryPosition:
    cmp esi,wordLen
    jae pairFailure
    cmp wordMask[esi],'_'
    jne advancePosition
    cmp ebx,0
    je choosePosition
    mov edi,pairNodes[0]
    lea eax,[edi+2]
    cmp esi,eax
    jb advancePosition
    mov al,secretWord[edi]
    cmp al,secretWord[esi]
    je advancePosition
choosePosition:
    mov pairNodes[ebx*4],esi
    lea eax,[ebx+1]
    lea edx,[esi+1]
    INVOKE PickPair,eax,edx
    test eax,eax
    jnz pairSuccess
    mov pairNodes[ebx*4],0FFFFFFFFh
advancePosition:
    inc esi
    jmp tryPosition
pairFailure:
    xor eax,eax
    ret
pairSuccess:
    mov eax,1
    ret
PickPair ENDP

FindPair PROC
    INVOKE PickPair,0,0
    test eax,eax
    jz noPair
    mov eax,pairNodes[0]
    mov edx,pairNodes[4]
    movzx eax,secretWord[eax]
    movzx edx,secretWord[edx]
    ret
noPair:
    xor edx,edx
    ret
FindPair ENDP

OPTION PROLOGUE:NONE
OPTION EPILOGUE:NONE
NormalizeLetter PROC
    enter 4,0
    mov [ebp-4],eax
    cmp eax,'a'
    jl checkUpper
    cmp eax,'z'
    jg invalidLetter
    and DWORD PTR [ebp-4],0DFh
    mov eax,[ebp-4]
    jmp normalDone
checkUpper:
    cmp eax,'A'
    jl invalidLetter
    cmp eax,'Z'
    jg invalidLetter
    jmp normalDone
invalidLetter:
    xor eax,eax
normalDone:
    leave
    ret
NormalizeLetter ENDP

END main
