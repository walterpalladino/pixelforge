// MOUSEKEY.COM: a scripted mouse and keyboard for DOS programs, so emulator
// checks can drive a paint program's menus (DOSBox 0.74 has no input scripting;
// input from the Mac would need control of the whole computer).
//
//   MOUSEKEY            reads MSCRIPT.BIN from the current directory
//
// Stays resident. It answers the Microsoft mouse driver's calls (INT 33h) from
// the script: position and buttons (03h), button press and release counts (05h,
// 06h), motion counters (0Bh), and calls the program's event handler (0Ch, 14h)
// when the script moves or clicks. Other calls go to the real driver, and every
// move is passed to it too (04h), so its pointer follows. On the timer's user hook
// (INT 1Ch, 18.2 ticks a second) it runs the script; keys go into the BIOS
// keyboard buffer as KEYFEED's do.
//
// MSCRIPT.BIN: records of 5 bytes, op then two little-endian words:
//   0 end    1 move x y (driver coordinates)    2 buttons mask (1 left, 2 right)
//   3 wait ticks    4 key word (scan code << 8 | character; waits for an empty buffer)
//   5 log: writes MLOG.BIN (calls per function 0-63 as words, then the last x and
//     y ranges and mickey ratio set), for finding out how a program uses the mouse
//
//   i686-w64-mingw32-as -o mouse_key.o mouse_key.s
//   i686-w64-mingw32-objcopy -O binary -j .text mouse_key.o MOUSEKEY.COM

.code16
.intel_syntax noprefix
.text

.set BASE, 0x100
.set SCRIPT_SIZE, 4096
.set BIOS, 0x40
.set KB_HEAD, 0x1A
.set KB_TAIL, 0x1C
.set KB_START, 0x80
.set KB_END, 0x82

start:
	jmp install

old33:		.word 0, 0
old1c:		.word 0, 0
handler:	.word 0, 0
hmask:		.word 0
mx:		.word 0
my:		.word 0
buttons:	.word 0
mickx:		.word 0
micky:		.word 0
press_count:	.word 0, 0
press_x:	.word 0, 0
press_y:	.word 0, 0
release_count:	.word 0, 0
release_x:	.word 0, 0
release_y:	.word 0, 0
wait_ticks:	.word 0
ip:		.word 0
busy:		.byte 0
		.byte 0
// The log (op 5 writes it to MLOG.BIN): calls per function 0-63, then the last
// ranges (07h x min, max; 08h y min, max) and mickey ratio (0Fh).
calls:		.space 128, 0
ranges:		.word 0, 0, 0, 0, 0, 0

// The mouse driver's interface -------------------------------------------------------

int33:
	cmp ax, 64
	jae counted
	push bx
	mov bx, ax
	shl bx, 1
	inc word ptr cs:[calls - start + BASE + bx]
	pop bx
	cmp ax, 7
	jne not_x_range
	mov cs:[ranges - start + BASE], cx
	mov cs:[ranges - start + BASE + 2], dx
not_x_range:
	cmp ax, 8
	jne not_y_range
	mov cs:[ranges - start + BASE + 4], cx
	mov cs:[ranges - start + BASE + 6], dx
not_y_range:
	cmp ax, 0x0F
	jne counted
	mov cs:[ranges - start + BASE + 8], cx
	mov cs:[ranges - start + BASE + 10], dx
counted:
	cmp ax, 3
	je get_state
	cmp ax, 5
	je press_info
	cmp ax, 6
	je release_info
	cmp ax, 0x0B
	je motion
	cmp ax, 0x0C
	je set_handler
	cmp ax, 0x14
	je swap_handler
	cmp ax, 4
	je set_position
	cmp ax, 0
	jne chain
	mov word ptr cs:[handler - start + BASE + 2], 0
chain:
	jmp dword ptr cs:[old33 - start + BASE]

get_state:
	mov bx, cs:[buttons - start + BASE]
	mov cx, cs:[mx - start + BASE]
	mov dx, cs:[my - start + BASE]
	iret

set_position:
	mov cs:[mx - start + BASE], cx
	mov cs:[my - start + BASE], dx
	jmp chain

press_info:
	push si
	mov si, bx
	and si, 1
	shl si, 1
	mov ax, cs:[buttons - start + BASE]
	mov bx, cs:[press_count - start + BASE + si]
	mov word ptr cs:[press_count - start + BASE + si], 0
	mov cx, cs:[press_x - start + BASE + si]
	mov dx, cs:[press_y - start + BASE + si]
	pop si
	iret

release_info:
	push si
	mov si, bx
	and si, 1
	shl si, 1
	mov ax, cs:[buttons - start + BASE]
	mov bx, cs:[release_count - start + BASE + si]
	mov word ptr cs:[release_count - start + BASE + si], 0
	mov cx, cs:[release_x - start + BASE + si]
	mov dx, cs:[release_y - start + BASE + si]
	pop si
	iret

motion:
	mov cx, cs:[mickx - start + BASE]
	mov dx, cs:[micky - start + BASE]
	mov word ptr cs:[mickx - start + BASE], 0
	mov word ptr cs:[micky - start + BASE], 0
	iret

set_handler:
	mov cs:[hmask - start + BASE], cx
	mov cs:[handler - start + BASE], dx
	mov cs:[handler - start + BASE + 2], es
	iret

swap_handler:
	xchg cx, cs:[hmask - start + BASE]
	xchg dx, cs:[handler - start + BASE]
	push ax
	mov ax, es
	xchg ax, cs:[handler - start + BASE + 2]
	mov es, ax
	pop ax
	iret

// The script, on the timer -------------------------------------------------------------

timer:
	pushf
	call dword ptr cs:[old1c - start + BASE]
	cmp byte ptr cs:[busy - start + BASE], 0
	je run_timer
	iret
run_timer:
	mov byte ptr cs:[busy - start + BASE], 1
	push ax
	push bx
	push cx
	push dx
	push si
	push di
	push bp
	push ds
	push es
	push cs
	pop ds
	cmp word ptr [wait_ticks - start + BASE], 0
	je next_op
	dec word ptr [wait_ticks - start + BASE]
	jmp timer_done

next_op:
	mov si, [ip - start + BASE]
	cmp si, SCRIPT_SIZE - 5
	ja timer_done
	add si, script - start + BASE
	mov al, [si]
	mov bx, [si + 1]
	mov cx, [si + 3]
	cmp al, 1
	je op_move
	cmp al, 2
	je op_buttons
	cmp al, 3
	je op_wait
	cmp al, 4
	je op_key
	cmp al, 5
	je op_log
	jmp timer_done

op_log:
	mov dx, log_name - start + BASE
	xor cx, cx
	mov ah, 0x3C
	int 0x21
	jc log_done
	mov bx, ax
	mov dx, calls - start + BASE
	mov cx, 128 + 12
	mov ah, 0x40
	int 0x21
	mov ah, 0x3E
	int 0x21
log_done:
	jmp advance

advance:
	add word ptr [ip - start + BASE], 5
	jmp next_op

op_wait:
	mov [wait_ticks - start + BASE], bx
	add word ptr [ip - start + BASE], 5
	jmp timer_done

op_move:
	mov ax, bx
	sub ax, [mx - start + BASE]
	add [mickx - start + BASE], ax
	mov ax, cx
	sub ax, [my - start + BASE]
	shl ax, 1
	add [micky - start + BASE], ax
	mov [mx - start + BASE], bx
	mov [my - start + BASE], cx
	// The real driver's pointer follows.
	mov dx, cx
	mov cx, bx
	mov ax, 4
	pushf
	call dword ptr [old33 - start + BASE]
	mov ax, 1
	call fire
	jmp advance

op_buttons:
	mov dx, [buttons - start + BASE]
	mov [buttons - start + BASE], bx
	xor bp, bp
	// Left: bit 0; right: bit 1. Events: 2/4 left down/up, 8/16 right down/up.
	mov di, 0
	mov ax, 2
	call button_change
	mov di, 2
	mov ax, 8
	call button_change
	mov ax, bp
	call fire
	jmp advance

op_key:
	mov ax, BIOS
	mov es, ax
	mov di, es:[KB_TAIL]
	cmp di, es:[KB_HEAD]
	jne timer_done
	mov es:[di], bx
	add di, 2
	cmp di, es:[KB_END]
	jb key_tail
	mov di, es:[KB_START]
key_tail:
	mov es:[KB_TAIL], di
	jmp advance

timer_done:
	pop es
	pop ds
	pop bp
	pop di
	pop si
	pop dx
	pop cx
	pop bx
	pop ax
	mov byte ptr cs:[busy - start + BASE], 0
	iret

// One button (di 0 left, 2 right; ax its press event, ax × 2 its release) from
// the old mask dx to the new bx: counts, places and the event bits in bp.
button_change:
	push cx
	mov cx, di
	shr cx, 1
	push dx
	push bx
	shr dx, cl
	shr bx, cl
	and dx, 1
	and bx, 1
	cmp dx, bx
	je button_same
	push ax
	mov ax, [mx - start + BASE]
	mov cx, [my - start + BASE]
	or bx, bx
	jz button_up
	inc word ptr [press_count - start + BASE + di]
	mov [press_x - start + BASE + di], ax
	mov [press_y - start + BASE + di], cx
	pop ax
	or bp, ax
	jmp button_same
button_up:
	inc word ptr [release_count - start + BASE + di]
	mov [release_x - start + BASE + di], ax
	mov [release_y - start + BASE + di], cx
	pop ax
	shl ax, 1
	or bp, ax
button_same:
	pop bx
	pop dx
	pop cx
	ret

// Calls the program's handler with the events in ax it asked for.
fire:
	and ax, [hmask - start + BASE]
	jz fire_done
	cmp word ptr [handler - start + BASE + 2], 0
	je fire_done
	mov bx, [buttons - start + BASE]
	mov cx, [mx - start + BASE]
	mov dx, [my - start + BASE]
	mov si, [mickx - start + BASE]
	mov di, [micky - start + BASE]
	push ds
	call dword ptr [handler - start + BASE]
	pop ds
fire_done:
	ret

log_name:
	.asciz "MLOG.BIN"
		.byte 0
script:
	.space SCRIPT_SIZE, 0

// Everything from here is dropped when the program stays resident.
install:
	mov dx, script_name - start + BASE
	mov ax, 0x3D00
	int 0x21
	jc no_script
	mov bx, ax
	mov dx, script - start + BASE
	mov cx, SCRIPT_SIZE
	mov ah, 0x3F
	int 0x21
	mov ah, 0x3E
	int 0x21

	mov ax, 0x3533
	int 0x21
	mov [old33 - start + BASE], bx
	mov [old33 - start + BASE + 2], es
	mov dx, int33 - start + BASE
	mov ax, 0x2533
	int 0x21
	mov ax, 0x351C
	int 0x21
	mov [old1c - start + BASE], bx
	mov [old1c - start + BASE + 2], es
	mov dx, timer - start + BASE
	mov ax, 0x251C
	int 0x21

	mov dx, (install - start + BASE + 15) / 16
	mov ax, 0x3100
	int 0x21

no_script:
	mov dx, missing - start + BASE
	mov ah, 0x09
	int 0x21
	mov ax, 0x4C01
	int 0x21

script_name:
	.asciz "MSCRIPT.BIN"
missing:
	.ascii "MOUSEKEY: no MSCRIPT.BIN$"
