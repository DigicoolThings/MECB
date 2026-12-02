;******************************************************************************
; CompactFlashUtility09.asm
;
; A 6809 CPU based Utility for the MECB CompactFlash Interface Card.
;
; RAM loadable code (eg. $0100 Entry).
;
; Utilises a MECB 6809 CPU Card with ASSIST09 Monitor. 
;
; CompactFlash defaults to base address $E018
; e.g. If IORQ based address allocation, then CPU card IORQ is allocated
;      to page $E0xx and CompactFlash address decode is IORQ range $18..$1F
;
; Author: Greg@DigicoolThings.com
; Date: Nov 2026
;
;******************************************************************************
;
; CompactFlash Interface I/O Allocation Equates
;
IOCF	EQU	$E0		; CompactFlash Interface Card I/O Bank (Default $E0xx) 
CFBASE	EQU	$18		; Default CompactFlash Registers base I/O address
;
; CompactFlash "True IDE Mode" Registers Equates
;
CFDTA	EQU	CFBASE		; CompactFlash PIO Data Register
CFERR	EQU	CFBASE+1	; CompactFlash Error Register (Read)
CFFEA	EQU	CFBASE+1	; CompactFlash Features (Write)
CFSCTCT	EQU	CFBASE+2	; CompactFlash Sector Count
CFSCTA0	EQU	CFBASE+3	; CompactFlash Sector Address Register 0 (LBA 0-7)
CFSCTA1	EQU	CFBASE+4	; CompactFlash Sector Address Register 1 (LBA 8-15)
CFSCTA2	EQU	CFBASE+5	; CompactFlash Sector Address Register 2 (LBA 16-23)
CFSCTA3	EQU	CFBASE+6	; CompactFlash Sector Address Register 3 (LBA 24-27)
CFSTS	EQU	CFBASE+7	; CompactFlash Status Register (Read)
CFCMD	EQU	CFBASE+7	; CompactFlash Command Register (Write)
;
; ASSIST09 Service Equates
;
INCHNP	EQU	$00		; Obtain Input Character from input handler
OUTCH	EQU	$01		; Send character in A to output handler
PDATA1	EQU	$02		; Send character string
PDATA	EQU	$03		; Send CR/LF followed by character string
OUT2HS	EQU	$04		; Display byte pointed to by X in hex
OUT4HS	EQU	$05		; Display word pointed to by X in hex
PCRLF	EQU	$06		; Send CR/LF to output handler
SPACE	EQU	$07		; Send a blank to the output handler
MONITR	EQU	$08		; Enter the ASSIST09 monitor
VCTRSW	EQU	$09		; Examine or change a Vector Table Entry
AVTBL	EQU	0		; Vector Table Address Vector Table Entry
HSDTA	EQU	32		; High Speed Display Handler routine Vector Table Entry
EOT	EQU	$04		; End of Text character
;
; CompactFlash Card Command Equates (commands that we use)
;
IDDEV	EQU	$EC		; Identify Device Command
SETFEAT	EQU	$EF		; Set Features Command
READSCT	EQU	$20		; Read Sector(s) Command
WRITSCT	EQU	$30		; Write Sector(s) Command
;
; Other Equates
;
DRQBIT	EQU	$08		; CompactFlash Status DRQ bit (Data Request)
LBADRV	EQU	$E0		; CompactFlash LBA Mode and Drive 0 (b1x1x0000)
TSTBUF1	EQU	$0C00		; Test Sector Buffer 1 Start Address (512 bytes)
TSTBUF2	EQU	$0E00		; Test Sector Buffer 2 Start Address (512 bytes)
USRBUF	EQU	$1000		; User Sector Buffer Start Address (512 bytes)
;
	SETDP	IOCF		; Notify Assembler of DP use
;------------------------------------------------------------------------------
; Entry point
;------------------------------------------------------------------------------
	ORG	$0100
;
; Obtain and store needed ASSIST09 Addresses
;
	LDX	#0		; Initialise X as zero (no update)
	LDA	#AVTBL		; Vector Table Address code
	SWI
	FCB	VCTRSW		; Obtain Address of Vector Table 
	TFR	X,D
	STA	DPSV		; Save ASSIST09 Direct Page allocation
	LDX	#0		; Initialise X as zero (no update)
	LDA	#HSDTA		; HSDTA routine address code
	SWI
	FCB	VCTRSW		; Obtain Address of HSDTA routine 
	STX	HSDTASV
;
; Initialise relevant scratchpad storage values
;	
	CLR	RPTLVL		; Initialise Reporting Level to Summary
	CLR	SCTNBR0		; Initialise to Sector 0
	CLR	SCTNBR1		;
	CLR	SCTNBR2		;
	CLR	SCTNBR3		;
;
; Check for and Initialise detected CF Card
;
	LDU	#TSTBUF1	; Point U to Test Buffer 1 for initial checks & tests
	JSR	CHKCF		; Check if CF Card Detected, else message and Quit
	JSR	INITCF		; Initialise detected CompactFlash Card
;
; Identify and report Card Information
;
	JSR	IDENTCF		; Display CompactFlash Card Information
;
; Perform Initial Single Sector CF Card storage check
;
	LDX	#INTCK1		; Print Initial Single Sector check header
	SWI
	FCB	PDATA
	JSR	READCF		; Read a Sector
	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRMPTLP		; Zero return indicates an Error condition
	JSR	COMBFR		; Complement the Sector Data
	JSR	WRITECF		; Write the complemented Sector back to the CF Card
	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRMPTLP		; Zero return indicates an Error condition
	JSR	VFYCF		; Verify the written Sector
	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRMPTLP		; Zero return indicates an Error condition
;
; Perform Secondary Multi-Sector CF Card storage check
;
	LDX	#INTCK2		; Print Secondary Multi-Sector check header
	SWI
	FCB	PDATA
	INC	SCTNBR0		; Increment Sector pointer
	LDU	#TSTBUF2	; Point U to Test Buffer 2
	JSR	READCF		; Read a Sector
	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRMPTLP		; Zero return indicates an Error condition
	JSR	COMBFR		; Complement the Sector Data
	JSR	WRITECF		; Write the complemented Sector back to the CF Card
	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRMPTLP		; Zero return indicates an Error condition
	JSR	VFYCF		; Verify the written Sector
	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRMPTLP		; Zero return indicates an Error condition
	CLR	SCTNBR0		; Initialise back to Sector 0
	LDU	#TSTBUF1	; Point U back to Test Buffer 1
	JSR	VFYCF		; Verify the Sector is still what we originally wrote!
	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRMPTLP		; Zero return indicates an Error condition
;
; If all tests were Successful restore original CF Sector Data
;
	LDX	#INTCK3		; Print Checks Successful header
	SWI
	FCB	PDATA
	JSR	COMBFR		; Complement the Test Buffer 1 Data (Return to original Sector content)
	JSR	WRITECF		; Write the original Sector Data back to the CF Card
	INC	SCTNBR0		; Increment Sector pointer
	LDU	#TSTBUF2	; Point U to Test Buffer 2
	JSR	COMBFR		; Complement the Test Buffer 2 Data (Return to original Sector content)
	JSR	WRITECF		; Write the original Sector Data back to the CF Card
;
; Initialise U to point to the User Sector Buffer (for interactive use)
;
	CLR	SCTNBR0		; Initialise back to Sector 0
	LDU	#USRBUF		; Point U to the User Buffer for User requests

;------------------------------------------------------------------------------
; Main Loop - Command Prompt
;------------------------------------------------------------------------------
PRMPTLP	LDX	#PRMPT 		; Display the Prompt
	SWI
	FCB	PDATA
	SWI			; Obtain input character
	FCB	INCHNP
	LDX	#CMDTBL		; X points to Command Table
CMDSCH	TST	,X		; Is this the End of Table
	BNE	CMDCNT		; No, so continue with search
	LDX	#INPERR		; Yes, so Input Error response
	SWI
	FCB	PDATA1
	BRA	PRMPTLP		; and then try again
CMDCNT	CMPA	,X+		; Compare to input character
	BEQ	CMDFND		; Yes, Command found!
	LEAX	2,X		; Otherwise skip this command
	BRA	CMDSCH		; and keep searching!
CMDFND	JSR	[,X]		; Command was found, so call it!
	BRA	PRMPTLP		; On return from command get next command

;------------------------------------------------------------------------------
; Command Routines
;------------------------------------------------------------------------------
;
; DSPSCT
; Function: Display Contents of Sector Buffer & Sector Address
; Entry: U points to Sector Buffer
; Return: nil
; Volatile: A,B,X,Y,DP
;
DSPSCT	LDB	DPSV		; Restore ASSIST09 DP register
	TFR	B,DP
	TFR	U,X		; Setup Sector Buffer Start address
	PSHS	X
	LEAX	512,X		; Setup Sector Buffer End address 
	PSHS	X
	JSR	[HSDTASV]	; Call ASSIST09 HSDTA routine
	PULS	X		; Clean-up stack
	PULS	X
	JSR	DSCTADR		; Display current Sector Address
	RTS

;
; SCTADR
; Function: Set the Sector (LBA) Address
; Entry: nil
; Return: nil
; Volatile: A,B,X,Y
;
SCTADR	LDX	#SCTADRP
	SWI
	FCB	PDATA
	LDY	#SCTNBR0-1
	LDB	#4		; Number of bytes to process
SCTADLP	JSR	INPHEX2		; Get our Byte value
	BEQ	SCTADC		; Valid Byte entered
	LDX	#INPERR		; Input Error response
	SWI
	FCB	PDATA1
	BRA	SCTRTS		; Input error so we're done
SCTADC	CMPB	#4		; If MSB then Mask bits 24 - 27
	BNE	SCTADC2
	ANDA	#$0F
SCTADC2	STA	B,Y		; Note: Last byte first (MSB)
	SWI
	FCB	SPACE
	DECB
	BNE	SCTADLP
SCTRTS	JSR	DSCTADR		; Display current Sector Address
	RTS

;
; IDENTCF
; Function: Read & Display CompactFlash Card Information
; Entry: U - points to Sector Buffer
; Return: nil
; Volatile: A,B,X,Y
;
IDENTCF	LDB	#IOCF		; Setup DP Register for I/O Bank
	TFR	B,DP		; Use DP for direct mode addressing
	JSR	CFWAIT
	LDB	#LBADRV		; LBA mode and Drive number
	STB	<CFSCTA3
	JSR	CFWAIT
	LDB	#IDDEV		; Send Identify Device Command
	STB	<CFCMD
	TFR	U,Y		; Point Y at our Sector Buffer
INFOCF	JSR	CFWAIT
	LDB	<CFSTS		; Check the DRQ bit for available data
	BITB	#DRQBIT
	BEQ	INFNEXT		; All Identity Data retrieved!
	LDB	<CFDTA		; Read the data byte
	STB	,Y+		; Write it the Sector Buffer
	BRA	INFOCF		; Loop until all data retrieved
INFNEXT	LDX	#MDLNUM		; Model Number of Card
	SWI
	FCB	PDATA
	LEAY	54,U		; Model Number ASCII string Buffer offset
	LDB	#20		; Number of words to process
MODNO	LDA	1,Y
	SWI
	FCB	OUTCH
	LDA	,Y++
	SWI
	FCB	OUTCH
	DECB
	BNE	MODNO
	LDX	#SERNUM		; Serial Number of Card
	SWI
	FCB	PDATA
	LEAY	20,U		; Serial Number ASCII string buffer offset
	LDB	#10		; Number of words to process
SERIAL	LDA	1,Y
	SWI
	FCB	OUTCH
	LDA	,Y++
	SWI
	FCB	OUTCH
	DECB	
	BNE	SERIAL
	LDX	#FRMREV		; Firmware Revision of Card
	SWI
	FCB	PDATA
	LEAY	46,U		; Firmware Revision ASCII string buffer offset
	LDB	#4		; Number of words to process
FIRM	LDA	1,Y
	SWI
	FCB	OUTCH
	LDA	,Y++
	SWI
	FCB	OUTCH
	DECB
	BNE	FIRM
	LDX	#TTLSCT		; Total LBA Sectors
	SWI
	FCB	PDATA
	LEAY	119,U		; Total LBA Sector count buffer offset (-1)
	LDB	#4		; Number of bytes to process
LBACNT	LEAX	B,Y		; Last byte first (Word 61 = MSW)
	SWI
	FCB	OUT2HS
	DECB	
	BNE 	LBACNT
	SWI			; Print CR/LF after Card Information
	FCB	PCRLF
	JSR	CFERRCK		; Check and report any CF Card flagged errors
	RTS

;
; TGLLVL
; Function: Toggle Reporting Level (Summary <-> Detailed)
; Entry: nil
; Return: nil
; Volatile: X
;
TGLLVL	TST	RPTLVL		; Test if Reporting Level is Summary
	BEQ	LVLSUM		; Reporting Level is currently Summary
	CLR	RPTLVL		; Toggle to Summary ($00)
	LDX	#LVLSUMT	; Summary Reporting Level text
	BRA	TGLACK
LVLSUM	INC	RPTLVL		; Toggle to Detailed ($01)
	LDX	#LVLDTLT	; Detailed Reporting Level text
TGLACK	SWI			; Print acknowledgement
	FCB	PDATA
	RTS

;
; READCF
; Function: Read CompactFlash into Sector Buffer
; Entry: U - points to Sector Buffer
; Return: nil
; Volatile: A,B,X,Y,DP
;
READCF	JSR	REGSTUP		; Perform common Register setup
	JSR	CFWAIT
	LDB	#READSCT	; Issue Read Sector Command
	STB	<CFCMD
RDLP	JSR	CFWAIT		; Wait for CompactFlash to be ready
	LDA	<CFSTS		; Load A with CompactFlash status
	BITA	#DRQBIT		; Check if Data Request (DRQ) is set
	BEQ	READEXT		; No more bytes, so we're done!
	LDA	<CFDTA		; Read CompactFlash byte
	STA	,Y+		; Write it into Sector Buffer
	LDX	TFRCNT		; Increment Read Transfer Count
	LEAX	1,X
	STX	TFRCNT
	BRA	RDLP
READEXT	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PRDERR		; Zero return indicates an Error condition
	LDX	#RDSUC		; Print Read Successful
	SWI
	FCB	PDATA
	BRA	RDEXT2		; and exit.
PRDERR	LDX	#RDERR		; Print Read Failed
	SWI
	FCB	PDATA
RDEXT2	JSR	CFERRCK		; Check and report any CF Card flagged errors
	RTS

;
; WRITECF
; Function: Write CompactFlash from Sector Buffer
; Entry: U - points to Sector Buffer
; Return: nil
; Volatile: A,B,X,Y,DP
;
WRITECF	JSR	REGSTUP		; Perform common Register setup
	JSR	CFWAIT
	LDB	#WRITSCT	; Issue Write Sector Command
	STB	<CFCMD
WRLP	JSR	CFWAIT		; Wait for CompactFlash to be ready
	LDA	<CFSTS		; Load A with CompactFlash status
	BITA	#DRQBIT		; Check if Data Request (DRQ) is set
	BEQ	WRITEXT		; No more bytes, so we're done!
	LDA	,Y+		; Read byte from Sector Buffer
	STA	<CFDTA		; Write it into CompactFlash
	LDX	TFRCNT		; Increment Read Transfer Count
	LEAX	1,X
	STX	TFRCNT
	BRA	WRLP
WRITEXT	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	PWRERR		; Zero return indicates an Error condition
	LDX	#WRSUC		; Print Write Successful
	SWI
	FCB	PDATA
	BRA	WREXT2		; and exit.
PWRERR	LDX	#WRERR		; Print Write Failed
	SWI
	FCB	PDATA
WREXT2	JSR	CFERRCK		; Check and report any CF Card flagged errors
	RTS

;
; FLLBFR
; Function: Fill Sector Buffer with byte
; Entry: U points to Sector Buffer
; Return: nil
; Volatile: A,X,Y
;
FLLBFR	LDX	#FLLBFRP	; Fill Buffer with byte text prompt
	SWI
	FCB	PDATA
	JSR	INPHEX2		; Get our Byte value
	BEQ	FLLCNT		; Valid Byte entered
	LDX	#INPERR		; Input Error response
	SWI
	FCB	PDATA1
	BRA	FLLRTS
FLLCNT	LDX	#512		; Initialise loop counter for Sector Buffer size
	TFR	U,Y		; Point Y to start of Sector Buffer
FLLLP	STA	,Y+		; Store byte and post increment pointer
	LEAX	-1,X		; Decrement the loop counter
	BNE	FLLLP		; Repeat until done
	LDX	#FLLBFRT	; Print acknowledgement
	SWI
	FCB	PDATA
	STA	WRKBYT
	LDX	#WRKBYT
	SWI
	FCB	OUT2HS
	SWI
	FCB	PCRLF
FLLRTS	RTS

;
; COMBFR
; Function: Complement (Invert) the Sector Buffer
; Entry: U points to Sector Buffer
; Return: nil
; Volatile: X,Y
;
COMBFR	LDX	#512		; Initialise loop counter for Sector Buffer size
	TFR	U,Y		; Point Y to start of Sector Buffer
COMLP	COM	,Y+		; Complement (Invert) Buffer byte and post increment pointer
	LEAX	-1,X		; Decrement X
	BNE	COMLP		; Repeat until whole Buffer is inverted
	LDX	#BFRINVT	; Print acknowledgement
	SWI
	FCB	PDATA
	RTS

;
; VFYCF
; Function: Verify CompactFlash Sector against the Sector Buffer
; Entry: U - points to Sector Buffer
; Return: nil
; Volatile: A,B,X,Y,DP
;
VFYCF	JSR	REGSTUP		; Perform common Register setup
	JSR	CFWAIT
	LDB	#READSCT	; Issue Read Sector Command
	STB	<CFCMD
VFYLP	JSR	CFWAIT		; Wait for CompactFlash to be ready
	LDA	<CFSTS		; Load A with CompactFlash status
	BITA	#DRQBIT		; Check if Data Request (DRQ) is set
	BEQ	VFYEXT		; No more bytes, so we're done!
	LDA	<CFDTA		; Read the next byte
	CMPA	,Y		; Compare Sector byte with Buffer byte
	BEQ	VCONT		; Bytes match! So we can continue
	LDX	ERRCNT		; We have an Error,
	LEAX	1,X		; so Increment Error Count
	STX	ERRCNT
	TST	RPTLVL		; Test if we want to report errors in detail
	BEQ	VCONT		; No detailed error report, so skip! 
	PSHS	Y,A		; Save Y and A registers 
	LDX	#BFRADR		; Print Error's Buffer Address
	SWI
	FCB	PDATA
	LEAX	1,S		; Point X to Buffer Address (on stack)
	SWI
	FCB	OUT4HS
	LDX	#BFRBYT		; Print byte from Buffer
	SWI
	FCB	PDATA
	TFR	Y,X		; Point X to Buffer byte
	SWI
	FCB	OUT2HS
	LDX	#SCTBYT		; Print byte from Sector
	SWI
	FCB	PDATA
	TFR	S,X		; Point X to Sector Byte (on stack)
	SWI
	FCB	OUT2HS
	PULS	Y,A		; Restore stack
VCONT	LEAY	1,Y		; Increment Sector Buffer pointer
	LDX	TFRCNT
	LEAX	1,X		; Increment Read Transfer Count
	STX	TFRCNT
	BRA	VFYLP
VFYEXT	JSR	CNTCK		; Check Error and Transfer Counts
	BNE	RPTERR		; Zero return indicates an Error condition
	LDX	#VFYSUC		; Print Verify Successful
	SWI
	FCB	PDATA
	BRA	VFYEXT2		; and exit.
RPTERR	LDX	#VFYERR		; Print Verify Failed
	SWI
	FCB	PDATA
VFYEXT2	JSR	CFERRCK		; Check and report any CF Card flagged errors
	RTS

;
; HELP
; Function: Display the Help text (list of commands)
; Entry: nil
; Return: nil
; Volatile: X
;
HELP	LDX	#HLPT1		; Print first section of Help
	SWI
	FCB	PDATA
	TST	RPTLVL		; Test if Reporting Level is Summary
	BEQ	HLPS		; Reporting Level is currently Summary
	LDX	#HLPT2D		; Summary Reporting Level is Detailed
	BRA	HLP2
HLPS	LDX	#HLPT2S		; Summary Reporting Level is Summary
HLP2	SWI			; Print Second section of Help
	FCB	PDATA
	LDX	#HLPT3		; Print Final section of Help
	SWI
	FCB	PDATA
	RTS

;
; QUIT
; Function: Quit back to ASSIST09
;
QUIT	SWI
	FCB	MONITR

;------------------------------------------------------------------------------
; Subroutines
;------------------------------------------------------------------------------
;
; CHKCF
; Function: Check for CompactFlash Card to be RDY, else exit with message
; Entry: nil
; Return: nil
; Volatile: B,X,DP
;
CHKCF	LDB	#IOCF		; Setup DP Register for I/O Bank
	TFR	B,DP		; Use DP for direct mode addressing
	LDB	<CFSTS
	BITB	#$40		; Check RDY status bit
	BNE	CHKCFE
	LDX	#NOCF		; No CF Card detected!
	SWI
	FCB	PDATA
	BRA	QUIT		; Quit back to ASSIS09
CHKCFE	RTS

;
; INITCF
; Function: Initialise the CompactFlash Card
; Entry: nil
; Return: nil
; Volatile: B,X,Y,DP
;
INITCF	LDB	#IOCF		; Setup DP Register for I/O Bank
	TFR	B,DP		; Use DP for direct mode addressing

	JSR	CFWAIT
	LDB	#LBADRV		; LBA mode and Drive number (LBA bits 24 - 27 cleared)
	STB	<CFSCTA3

	JSR	CFWAIT
	LDB	#$01		; Enable 8 bit Data transfers Feature Code
	STB	<CFFEA
	JSR	CFWAIT
	LDB	#SETFEAT	; Set Features (for 8 bit Data transfers)
	STB	<CFCMD

	JSR	CFWAIT
	LDB	#$03		; Set transfer mode
	STB	<CFFEA
	JSR	CFWAIT
	LDB	#$01		; Specify PIO default mode, disable IORDY
	STB	<CFSCTCT
	JSR	CFWAIT
	LDB	#SETFEAT	; Set Features (for disable IORDY)
	STB	<CFCMD

	JSR	CFERRCK		; Check and report any CF Card flagged errors
	RTS

;
; REGSTUP
; Function: Setup common Registers for CompactFlash Read or Write operations
; Entry: U points to Sector Buffer
; Return: Y points to Sector Buffer
; Volatile: A,B,X,Y,DP
;
REGSTUP	LDB	#IOCF		; Setup DP Register for I/O Bank
	TFR	B,DP		; Use DP for direct mode addressing
	JSR	CFWAIT
	LDB	SCTNBR0		; Setup the Sector number
	STB	<CFSCTA0	
	JSR	CFWAIT
	LDB	SCTNBR1
	STB	<CFSCTA1
	JSR	CFWAIT
	LDB	SCTNBR2
	STB	<CFSCTA2
	JSR	CFWAIT
	LDB	SCTNBR3		
	ORB	#LBADRV		; Set LBA mode and Drive number
	STB	<CFSCTA3
	JSR	CFWAIT
	LDB	#$01		; Read one Sector only
	STB	<CFSCTCT
	LDX	#0		; Clear X
	STX	ERRCNT		; Initialise Error Count
	STX	TFRCNT		; Initilise Transfer Count
	TFR	U,Y		; Y initialised to start of Buffer
	RTS

;
; DSCTADR
; Function: Display current Sector Address
; Entry: nil
; Return: nil
; Volatile: B,X,Y
;
DSCTADR	LDX	#SCTADRT	; Current Sector Address text
	SWI
	FCB	PDATA
	LDY	#SCTNBR0-1
	LDB	#4		; Number of bytes to process
SCTCNT	LEAX	B,Y		; Last byte first (MSB)
	SWI
	FCB	OUT2HS
	DECB	
	BNE 	SCTCNT
	SWI			; Print CR/LF after Sector Address
	FCB	PCRLF
	RTS

;
; CFWAIT
; Function: Wait for CompactFlash Card to be BUSY low (not busy) and RDY high (ready)
; Entry: DP set for CompactFlash I/O Bank
; Return: nil
; Volatile: B
;
CFWAIT	LDB	<CFSTS		; Read the Status Register
	ANDB	#$C0		; Isolate the BUSY & RDY bits
	CMPB	#$40		; BUSY low, RDY high?
	BNE	CFWAIT		; No, then loop and wait
	RTS

;
; CNTCK
; Function: Check Error & Transfer Counts - Zero = Normal otherwise Error
; Entry: nil
; Return: CC - Zero = Normal, Not Zero = Error 
; Volatile: X
;
CNTCK	LDX	ERRCNT		; Test Error Count
	BNE	CNTCKR		; Errors were found (return non-zero)
	LDX	TFRCNT		; Test Transfer Count
	CMPX	#512		; If not 512 return will be non-zero
CNTCKR	RTS

;
; CFERRCK
; Function: Check for CompactFlash Error (and report) 
; Entry: DP set for CompactFlash I/O Bank
; Return: nil
; Volatile: B,X
;
CFERRCK	LDB	<CFSTS		; Load CF Status Register
	BITB	#$01		; Check Error Status flag
	BEQ	CFEREXT		; No Errors!
	JSR	CFWAIT
	LDB	<CFERR
	BITB	#$01		; Check AMNF Error flag
	BEQ	CFERR2
	LDX	#ERR0		; AMNF Error flag set
	SWI
	FCB	PDATA
CFERR2	BITB	#$04		; Check ABRT Error flag
	BEQ	CFERR4
	LDX	#ERR2		; ABRT Error flag set
	SWI
	FCB	PDATA
CFERR4	BITB	#$10		; Check IDNF Error flag
	BEQ	CFERR6
	LDX	#ERR4		; IDNF Error flag set
	SWI
	FCB	PDATA
CFERR6	BITB	#$40		; Check UNC Error flag
	BEQ	CFERR7
	LDX	#ERR6		; UNC Error flag set
	SWI
	FCB	PDATA
CFERR7	BITB	#$80		; Check BBK/ICRC Error flag
	BEQ	CFEREXT
	LDX	#ERR7		; BBK/ICRC Error flag set
	SWI
	FCB	PDATA
CFEREXT	RTS

;
; INPHEX2
; Function: Input Two Hex Digit number (A) - Zero flag indicates success
; Entry: nil
; Return: A, CC - Zero = Success, Not Zero = Not Valid
; Volatile: A
;
INPHEX2	JSR	INPHEX		; Get first Hex number
	BNE	HEX2RTS		; Not Valid (and not zero)
	LSLA			; Move first Hex number to upper nibble
	LSLA
	LSLA
	LSLA
	STA	WRKBYT		; Save first Hex Number (upper nibble)
INP2ND	JSR	INPHEX		; Get second Hex number
	BNE	HEX2RTS		; Not Valid
	ADDA	WRKBYT		; Build full 2 Hex byte
	ORCC	#4		; Force Zero flag to signify Valid!
HEX2RTS	RTS

;
; INPHEX
; Function: Input a single Hex number (A)
; Entry: nil
; Return: A, CC - Zero = Success, Not Zero = Not Valid
; Volatile: A
;
INPHEX	SWI
	FCB	INCHNP		; Obtain input Character in A
	CMPA	#"0"
	BLO	HEXRTS		; Not valid (and not zero)
	CMPA	#"9"
	BLE	HEXVLD		; Valid! 0 - 9
	CMPA	#"A"
	BLO	HEXRTS		; Not Valid
	CMPA	#"F"
	BHI	HEXRTS		; Not Valid
	SUBA	#7
HEXVLD	ANDA	#$0F		; Mask off Hex value
	ORCC	#4		; Force Zero flag to signify Valid!
HEXRTS	RTS

;------------------------------------------------------------------------------
; Scratchpad Storage Allocations
;------------------------------------------------------------------------------
WRKBYT	FCB	0		; Temporary work byte storage
SCTNBR0	FCB	0		; Sector number (LBA) bits 0 - 7
SCTNBR1	FCB	0		; Sector number (LBA) bits 8 - 15
SCTNBR2	FCB	0		; Sector number (LBA) bits 16 - 23
SCTNBR3	FCB	0		; Sector number (LBA) bits 24 - 27
DPSV	FCB	0		; Save of DP state on entry (from ASSIST09)
HSDTASV	FDB	0		; Save of HSDTA routine address (from ASSIST09)
RPTLVL	FCB	0		; Reporting Level (0 = Summary, 1 = Detailed)
ERRCNT	FDB	0		; Error Count
TFRCNT	FDB	0		; Transfer Count

;
; Card Information text
;
MDLNUM	FCC	"CompactFlash Card\r\n"
	FCC	"-----------------\r\n"
	FCC	"Model Number: "
	FCB	$04
SERNUM	FCC	"Serial Number: "
	FCB	$04
FRMREV	FCC	"Firmware Revision: "
	FCB	$04
TTLSCT	FCC	"Total Sectors Addressable: "		
	FCB	$04
;
; Start-up Check text
;

INTCK1	FCC	"Initial Single Sector CF Card storage check\r\n"
	FCC	"-------------------------------------------"
	FCB	$04
INTCK2	FCC	"Secondary Multi-Sector CF Card storage check\r\n"
	FCC	"--------------------------------------------"
	FCB	$04
INTCK3	FCC	"Checks Successful - Restoring original CF Sector Data\r\n"
	FCC	"-----------------------------------------------------"
	FCB	$04
;
; Toggle Reporting Level text
;
LVLSUMT	FCC	"Summary Reporting Level selected.\r\n"
	FCB	EOT
LVLDTLT	FCC	"Detailed Reporting Level selected.\r\n"
	FCB	EOT
;
; Set the Sector Address text
;
SCTADRP	FCC	"Set Sector Address (4 bytes): "
	FCB	EOT
;
; Display Sector Buffer and Current Address text
;
SCTADRT	FCC	"Sector Address currently set as: "
	FCB	EOT
;
; Complement Buffer text
;
BFRINVT	FCC	"Buffer Content Inverted (Ones' Complement).\r\n"
	FCB	EOT
;
; Fill Sector Buffer text
;
FLLBFRP	FCC	"Fill Sector Buffer with byte: "
	FCB	EOT
FLLBFRT	FCC	"Buffer Content now filled with "
	FCB	EOT
;
; Read CompactFlash text
;
RDSUC	FCC	"Sector Read (512 bytes) Successful!\r\n"
	FCB	EOT
RDERR	FCC	"Sector Read Failed!\r\n"
	FCB	EOT
;
; Write CompactFlash text
;
WRSUC	FCC	"Sector Write (512 bytes) Successful!\r\n"
	FCB	EOT
WRERR	FCC	"Sector Write Failed!\r\n"
	FCB	EOT
;
; Verify CompactFlash text
;
BFRADR	FCC	"Buffer Address: "
	FCB	EOT
BFRBYT	FCC	"Buffer Byte: "
	FCB	EOT
SCTBYT	FCC	"Sector Byte: "
	FCB	EOT
VFYSUC	FCC	"Sector Verification Successful!\r\n"
	FCB	EOT
VFYERR	FCC	"Sector Verification Failed!\r\n"
	FCB	EOT
;
; CompactFlash Error flag text
;
ERR7	FCC	"ERROR: Bad Block or CRC Error!\r\n"
	FCB	EOT
ERR6	FCC	"ERROR: Uncorrectable Error!\r\n"
	FCB	EOT
ERR4	FCC	"ERROR: Invalid Sector Requested!\r\n"
	FCB	EOT
ERR2	FCC	"ERROR: Operation Aborted!\r\n"
	FCB	EOT
ERR0	FCC	"ERROR: General Error Occurred!\r\n"
	FCB	EOT
;
; Other text
;
PRMPT	FCC	"#"
	FCB	EOT
INPERR	FCC	" ?"
	FCB	EOT
NOCF	FCC	"No CompactFlash Card detected!\r\n"
	FCB	EOT
;
; Help response text
;
HLPT1	FCC	"? - Help\r\n"
	FCC	"S - Set the Sector (LBA) Address\r\n"
	FCC	"R - Read CompactFlash into Sector Buffer\r\n"
	FCC	"W - Write CompactFlash from Sector Buffer\r\n"
	FCC	"V - Verify CompactFlash with Sector Buffer\r\n"
	FCC	"C - Complement (Invert) Sector Buffer\r\n"
	FCC	"F - Fill Sector Buffer with byte\r\n"
	FCC	"D - Display Sector Buffer & Sector Address\r\n"
	FCC	"I - Identify Device (Read CF Card Information)"
	FCB	EOT
HLPT2D	FCC	"T - Toggle to Summary Reporting Level"
	FCB	EOT
HLPT2S	FCC	"T - Toggle to Detailed Reporting Level"
	FCB	EOT
HLPT3	FCC	"Q - Quit back to ASSIST09\r\n"
	FCB	EOT
;
; Command Table
;
CMDTBL	FCC	"?"		; ? - Help
	FDB	HELP
	FCC	"S"		; S - Set the Sector (LBA) Address
	FDB	SCTADR
	FCC	"R"		; R - Read CompactFlash Sector
	FDB	READCF
	FCC	"W"		; W - Write CompactFlash from Sector Buffer
	FDB	WRITECF
	FCC	"V"		; V - Verify CompactFlash with Sector Buffer
	FDB	VFYCF
	FCC	"C"		; C - Complement (Invert) Sector Buffer
	FDB	COMBFR
	FCC	"F"		; F - Fill Sector Buffer with byte
	FDB	FLLBFR
	FCC	"D"		; D - Display Sector Buffer & Sector Address
	FDB	DSPSCT
	FCC	"I"		; I - Identify Device (Read CF Card Information)
	FDB	IDENTCF
	FCC	"T"		; T - Toggle Reporting Level (Summary or Detailed)
	FDB	TGLLVL
	FCC	"Q"		; Q - Quit back to ASSIST09
	FDB	QUIT
	FCB	0
END
