// KEYFEED.COM: types a script of keys into DOS programs, for emulator checks
// that must drive a program (DOSBox 0.74 has no way to type into one).
//
//   KEYFEED script      # Enter, @ Esc, ~ a pause (no key), others as typed
//
// Stays resident on the timer's user hook (INT 1Ch, 18.2 times a second). Every
// DELAY ticks, when the BIOS keyboard buffer is empty, it puts the script's next
// key there, so any program reading the keyboard through the BIOS or DOS gets it.
// Waiting for an empty buffer keeps a program that flushes the keyboard before a
// prompt from losing keys that came early.
//
//   i686-w64-mingw32-as -o key_feed.o key_feed.s
//   i686-w64-mingw32-objcopy -O binary -j .text key_feed.o KEYFEED.COM

.code16
.intel_syntax noprefix
.text

.set BASE, 0x100
.set DELAY, 36
.set BIOS, 0x40
.set KB_HEAD, 0x1A
.set KB_TAIL, 0x1C
.set KB_START, 0x80
.set KB_END, 0x82

start:
	jmp install

old_vector:
	.word 0, 0
ticks:
	.word DELAY
position:
	.word 0
script:
	.space 128, 0

timer:
	pushf
	call dword ptr cs:[old_vector - start + BASE]
	push ax
	push bx
	push si
	push ds
	dec word ptr cs:[ticks - start + BASE]
	jnz timer_done
	mov word ptr cs:[ticks - start + BASE], DELAY
	mov si, cs:[position - start + BASE]
	mov al, cs:[script - start + BASE + si]
	or al, al
	jz timer_done
	cmp al, '~'
	je advance
	mov bx, BIOS
	mov ds, bx
	mov bx, [KB_TAIL]
	cmp bx, [KB_HEAD]
	jne timer_done
	mov ah, 0
	cmp al, '#'
	jne not_enter
	mov ax, 0x1C0D
not_enter:
	cmp al, '@'
	jne store
	mov ax, 0x011B
store:
	mov [bx], ax
	add bx, 2
	cmp bx, [KB_END]
	jb tail_set
	mov bx, [KB_START]
tail_set:
	mov [KB_TAIL], bx
advance:
	inc word ptr cs:[position - start + BASE]
timer_done:
	pop ds
	pop si
	pop bx
	pop ax
	iret

// Everything from here is dropped when the program stays resident.
install:
	// The script: the command tail after its leading spaces, up to the CR.
	mov si, 0x81
	mov di, script - start + BASE
	mov cx, 127
skip_space:
	lodsb
	cmp al, ' '
	je skip_space
copy:
	cmp al, 0x0D
	je copied
	stosb
	lodsb
	loop copy
copied:
	mov byte ptr [di], 0

	mov ax, 0x351C
	int 0x21
	mov [old_vector - start + BASE], bx
	mov [old_vector - start + BASE + 2], es
	mov dx, timer - start + BASE
	mov ax, 0x251C
	int 0x21

	mov dx, (install - start + BASE + 15) / 16
	mov ax, 0x3100
	int 0x21
