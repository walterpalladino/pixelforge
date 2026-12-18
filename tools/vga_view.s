// VGAVIEW.COM: shows a raw VGA screen dump written by PixelForge (M7-25,
// VgaRawFormat) for the DOSBox check (M7-26, tools/check_vga_dosbox.gd).
//
//   VGAVIEW m      m: 1 mode 13h, x Mode X, 4 320×400, 6 360×480, 2 mode 12h
//
// Reads CASE.PAL (768 bytes of DAC values, 0-63) and CASE.RAW from the current
// directory, sets the mode, loads the DAC and copies the dump into video memory
// as a program would (13h in one go; the unchained modes and 12h a plane at a
// time through the sequencer's map mask), then waits forever: the check
// captures the window and stops DOSBox. Nothing of PixelForge's decoding runs
// here, only the layout VgaRawFormat documents.
//
// The tweaked modes are set as in Michael Abrash's Graphics Programming Black
// Book (chapters 47-49): mode 13h, chain-4 off, CRTC byte mode; Mode X and
// 360×480 also reprogram the clock and the vertical timing (480 lines).
//
// Built with GNU as (mingw-w64's i686 assembler: no DOS toolchain needed):
//   i686-w64-mingw32-as -o vga_view.o vga_view.s
//   i686-w64-mingw32-objcopy -O binary -j .text vga_view.o VGAVIEW.COM
// Every address is written as label - start + 0x100 (a .COM loads at 0x100), so
// the assembler resolves it and no linker is needed.

.code16
.intel_syntax noprefix
.text

.set BASE, 0x100
.set SEQ, 0x3C4
.set MISC, 0x3C2
.set CRTC, 0x3D4
.set DAC_INDEX, 0x3C8
.set DAC_DATA, 0x3C9

start:
	// The mode letter: the first character of the command tail.
	mov si, 0x81
skip_space:
	lodsb
	cmp al, ' '
	je skip_space
	mov [mode_letter - start + BASE], al

	cmp al, '2'
	jne not_12h
	mov ax, 0x0012
	int 0x10
	mov word ptr [plane_size - start + BASE], 38400
	jmp load_palette
not_12h:
	mov ax, 0x0013
	int 0x10
	mov al, [mode_letter - start + BASE]
	cmp al, '1'
	jne unchained
	jmp load_palette

unchained:
	// Chain-4 off (sequencer memory mode 06h), CRTC underline 0, byte mode.
	mov dx, SEQ
	mov ax, 0x0604
	out dx, ax
	mov dx, CRTC
	mov ax, 0x0014
	out dx, ax
	mov ax, 0xE317
	out dx, ax
	mov al, [mode_letter - start + BASE]
	cmp al, '4'
	jne timing
	// 320×400: each line shown once (maximum scan line 0).
	mov ax, 0x4009
	out dx, ax
	mov word ptr [plane_size - start + BASE], 32000
	jmp load_palette

timing:
	// The 480-line modes: new clock and polarity, then the CRTC table.
	mov dx, SEQ
	mov ax, 0x0100
	out dx, ax
	mov dx, MISC
	mov al, 0xE3
	cmp byte ptr [mode_letter - start + BASE], '6'
	jne set_misc
	mov al, 0xE7
set_misc:
	out dx, al
	mov dx, SEQ
	mov ax, 0x0300
	out dx, ax
	// Unprotect CRTC 0-7 (bit 7 of register 11h).
	mov dx, CRTC
	mov al, 0x11
	out dx, al
	inc dx
	in al, dx
	and al, 0x7F
	out dx, al
	dec dx
	mov si, mode_x_table - start + BASE
	mov cx, (mode_x_end - mode_x_table) / 2
	mov word ptr [plane_size - start + BASE], 19200
	cmp byte ptr [mode_letter - start + BASE], '6'
	jne crtc_loop
	mov si, w360_table - start + BASE
	mov cx, (w360_end - w360_table) / 2
	mov word ptr [plane_size - start + BASE], 43200
crtc_loop:
	lodsw
	out dx, ax
	loop crtc_loop

load_palette:
	mov dx, pal_name - start + BASE
	mov ax, 0x3D00
	int 0x21
	jc missing
	mov bx, ax
	mov dx, buffer - start + BASE
	mov cx, 768
	mov ah, 0x3F
	int 0x21
	mov ah, 0x3E
	int 0x21
	mov dx, DAC_INDEX
	xor al, al
	out dx, al
	mov dx, DAC_DATA
	mov si, buffer - start + BASE
	mov cx, 768
dac_loop:
	lodsb
	out dx, al
	loop dac_loop

	mov dx, raw_name - start + BASE
	mov ax, 0x3D00
	int 0x21
	jc missing
	mov bx, ax
	cmp byte ptr [mode_letter - start + BASE], '1'
	jne by_plane
	mov cx, 64000
	call read_screen
	jmp wait

by_plane:
	// Plane p alone (map mask 1 << p), plane_size bytes from offset 0.
	mov byte ptr [mask_bit - start + BASE], 1
next_plane:
	mov dx, SEQ
	mov al, 0x02
	mov ah, [mask_bit - start + BASE]
	out dx, ax
	mov cx, [plane_size - start + BASE]
	call read_screen
	shl byte ptr [mask_bit - start + BASE], 1
	cmp byte ptr [mask_bit - start + BASE], 0x10
	jne next_plane

wait:
	sti
hang:
	hlt
	jmp hang

// cx bytes of the file (handle bx) into A000:0000.
read_screen:
	push ds
	mov ax, 0xA000
	mov ds, ax
	xor dx, dx
	mov ah, 0x3F
	int 0x21
	pop ds
	ret

missing:
	mov ax, 0x0003
	int 0x10
	mov dx, missing_text - start + BASE
	mov ah, 0x09
	int 0x21
	mov ax, 0x4C01
	int 0x21

// Mode X (320×240): Abrash's CRTC values (index in the low byte).
mode_x_table:
	.word 0x0D06, 0x3E07, 0x4109, 0xEA10, 0xAC11, 0xDF12, 0x0014, 0xE715, 0x0616, 0xE317
mode_x_end:
// 360×480: the horizontal timing for the 28 MHz clock, 480 lines, 90-byte rows.
w360_table:
	.word 0x6B00, 0x5901, 0x5A02, 0x8E03, 0x5E04, 0x8A05, 0x0D06, 0x3E07, 0x4009, 0xEA10
	.word 0xAC11, 0xDF12, 0x2D13, 0x0014, 0xE715, 0x0616, 0xE317
w360_end:

pal_name: .asciz "CASE.PAL"
raw_name: .asciz "CASE.RAW"
missing_text: .ascii "VGAVIEW: CASE.PAL or CASE.RAW is missing.$"
mode_letter: .byte 0
mask_bit: .byte 0
plane_size: .word 0
buffer:
