AYDiag  /  ZX Spectrum 128K  /  boot.B

Q/A   Move up/down     O/P   Change value
ENTER Select or start  SPACE Stop or back
Lower the volume. Select Device and
check Ports before starting a test.

ALL DEVICES
Signal generator
  ENTER starts or stops the signal.
  Use Sweep to measure frequency response
  with an external meter or recorder.
  Set range, spacing, step and dwell.
  ENTER starts, holds or resumes.
  O/P moves one step at a time.
Register editor
  O/P changes the value immediately.
  Press ENTER and type two hex digits
  to write a byte. Q cancels entry.
  WRITE ONLY shows the last value sent.
Music test
  Listen for missing or swapped parts.
  O/P selects another track on disk.
  Use any name up to 8 characters.
  AY .PT3   TurboSound .TS   SAA .ETC
  Beeper and Tape Out .RTT
  DAC .MOD or .WAV (1/2/4 channels)
Repeat ON loops tests until SPACE.

AY / YM / TurboSound
For two chips set Device to TURBOSOUND.
Auto test
  Checks setup, bits, addressing and,
  for two PSGs, chip selection.
Configuration
  Detects PSGs, shared banks and likely
  AY/YM family by register readback.
  R1 shows direct / reselected reads.
  Hints are tentative. FF may be an open
  bus. AY8930 probe / RESET ONCE clears
  chip registers during the bank test.
  Disconnect peripherals first.
Register test
  Writes patterns to R0-RD and checks
  each implemented bit by reading it back.
Address test
  Changes one register and checks that
  the others keep their values.
TurboSound test
  Checks whether writing to one PSG
  changes registers on the other.
Sound test
  Listen for tone, noise, envelope,
  volume steps and a frequency sweep.
  Expect LEFT, RIGHT, then CENTER.
Channel comparison
  Alternates the same tone between
  matching channels on two PSGs.
Signal generator
  Set PSG, channel, tone, noise, mixer,
  volume and envelope.
Register editor
  Compare Set and Read. Check attached
  hardware before changing R7, RE or RF.
Music test
  Plays PT3 on one PSG or 02TS on two.
Data bus test
  Tests D0-D7 with fixed and random data.
  Reads twice after each write. Retry XOR
  marks bits that differ between reads.
  0 or 1 suggests a stuck data line.
  Use Repeat for intermittent faults.

+ Pass   ! Error   - Untested
Ignore PASS if NO READBACK is shown.

Beeper / Tape Out
Signal generator  Set pulse frequency
  and duty cycle.
Sound test        16 tones, 80-2500 Hz.
Music test        RTTTL melody.
Register editor   Toggle one output bit.

Covox / SounDrive
Signal generator  Select waveform and
  channels. Scan plays one at a time.
  DC holds a code. BIT WALK tests bits.
Music test        MOD at 8 kHz or WAV.
  In Paso, Ch 2 joins on the second row.
  In Toxic, Ch 3 joins after 9 seconds.
  MOD voices 1+4 left, 2+3 right.
  Mono mixes all four. O/P changes song.
  Stereo A left, B right. SounDrive
  A/B left, C/D right.
Register editor   Set each DAC code.

SAA1099
Select SAM #xxFF or TSFM Pro in Device.
For ZX-MultiSound keep SAM #xxFF.
AYDiag starts the clock via #FFFD
and turns it off when the test stops.
Signal generator  Tone/noise on A-F.
  Set left and right levels separately.
Sound test        Left then right on
  each of the six channels.
Music test        Six-channel E-Tracker.
  Left/right bars show levels 0-F.
  T marks tone, N marks noise.
Register editor   Write 21 registers.

MIDI OUT
Device  128 std, TS chip 1 or 2, ShamaZX.
Sound test   Scale, velocity, pan, bend.
Channel test Four notes per channel.
  Listen for drums on channel 10.
Music test   Sends System Reset first.
  .MID type 0, PPQN, up to 32 KB.
  O/P changes track. Bars show velocity.
Manual control
  ENTER sends Program, CC value or bend.
  On Note or Velocity it toggles a note.
  Panic silences all 16 channels.
Piano   A S D F G H J K are white keys.
  W E T Y U are black. O/P sets octave.
  ENTER Panic. SPACE releases and exits.

Turbo Sound FM
Auto test   Timers, BUSY and chip select.
Sound test  Six FM voices, operators
  and algorithms of two YM2203 chips.
Signal generator  Patch, pitch and Sweep.
Register editor   O/P on Bank changes
  register group and chip.
Music test  .VGY, FM only.
  NO READBACK means no reliable reply.
  Try 3.5 MHz if reads are unreliable.

General Sound
Auto test       Check BB and B3.
Configuration   ROM version and RAM.
Sound test      Sample on channels A-D.
Music test      Native .MOD playback.
  Sound and music tests reset GS RAM!
Data bus test   ENTER uploads Z80 code
  and erases GS data. SPACE cancels.
  Repeat ON runs until SPACE. Transfer
  and error counts are hexadecimal.
  RESET GS REQUIRED means reset the card.

SID
Device  #xxCF or AY ports with FC.
Auto test   Read OSC3 and ENV3.
Sound test  Voices, waves and filters.
Signal generator  ADSR, width and Sweep.
Register editor  O/P on Bank for groups.
Music test  .SIR for a single SID.

OPL3
Auto test   Check the two YMF262 timers.
Sound test  18 channels, 6 pairs,
  stereo, waveforms and percussion.
Signal generator  2-op, 4-op and Sweep.
Register editor  O/P on Bank for groups.
Music test  .VG3, both banks.
  Use add_music.py on a PC to prepare
  .VGY, .SIR and .VG3 up to 32 KiB.
