; Shared by boot.B (before AYDiag is loaded) and the resident playlist.
; HL = destination, DE = track/sector, B = sector count. Returns Z on
; success, NZ on a TR-DOS status error or ROM exception. Leaves DI, IM 1.
    ; TR-DOS may enable interrupts between sectors. Its IM1 stub is
    ; inside the disk ROM. Fetching our IM2 handler would page it out.
    di
    im 1
    ld (.buffer+1),hl
    ld c,5
    ld iy,#5c3a
    ld (iy),#ff
    ld a,#c9
    ld (#5cc2),a
    ld a,#83
    ld (#5cc8),a
    xor a
    ld (#5d0f),a
    ld (#5d10),a
    ld (#5c12),a
    ld hl,(#5c3d)
    ld (.err_sp+1),hl
    ld (.stack+1),sp
    ld hl,.error
    push hl
    ld (#5c3d),sp
.buffer:
    ld hl,#c000
    call #3d13
    di
    ld a,(#5d0f)
    jr .done
.error:
    di
    ld a,#ff
    ld (#5c3a),a
.done:
.stack:
    ld sp,0
.err_sp:
    ld hl,0
    ld (#5c3d),hl
    or a
