# A2

An Apple II emulator for the Amiga, written in 68020 assembly. It emulates
the Apple ][+, the Apple //e and the enhanced //e (65C02).

A2 continues Kevin Kralian's **Apple 2000** (1994), an Apple ][+ emulator.
With the //e it has grown into a different program, so its version numbers
start again at 1.0.

## Contents

- [What you need](#what-you-need)
- [Installing](#installing)
- [First steps](#first-steps)
- [The ROM images](#the-rom-images)
- [Starting A2](#starting-a2)
- [Keys](#keys)
- [Settings window](#settings-window)
- [Disks](#disks)
- [The Apple //e](#the-apple-e)
- [Display](#display)
- [Speed](#speed)
- [Known issues](#known-issues)
- [New since Apple 2000](#new-since-apple-2000)
- [Building](#building)
- [Credits](#credits)
- [Licence](#licence)

## What you need

- An Amiga with a 68020 or better and AmigaOS 2.04 or later. A fast
  68030 is recommended for the //e (see [Speed](#speed)).
- A native Amiga screen (ECS or AGA); A2 does not open on a graphics card.
- Apple ROM images. They are Apple's code and do not come with A2: see
  [The ROM images](#the-rom-images).
- Disk images of Apple II software.

## Installing

1. Unpack the archive, for example to `RAM:`. It makes a drawer `A2`.
2. Open it and double-click **Install_A2**. (The Installer program comes with
   AmigaOS; on older systems it is on Aminet.)
3. Follow the questions:
   - **Where:** a drawer `A2` is made in the place you choose, with a drawer
     `Disks` in it for your disk images.
   - **ROM images:** choose the drawer that holds yours. The installer knows
     A2's names, AppleWin's names and single chip dumps, copies what it finds
     under the right name, and shows what is still missing.
   - **Which Apple:** ][+, //e or enhanced //e.
   - **Options:** second drive, drive lights, sound, monochrome, capitals only.

Nothing is changed outside the A2 drawer except A2's own settings
(`ENVARC:A2.#?`). No libraries or assigns are needed.

**To update,** run the installer of the new version and choose the same
place: settings, ROM images and disks are kept. **To remove** A2, choose
"Remove A2" there.

**By hand:** copy the drawer `A2` anywhere and put the ROM images into it.

## First steps

1. Double-click **A2**. The settings window opens.
2. On the "Drives, screen" page choose a disk image for drive 1.
3. Click **Start**. The Apple boots from the disk.
4. While it runs:
   - **Right-Amiga+P** opens the settings window again, to change disks.
   - **Help** shows A2's keys.
   - **Ctrl+Del** reboots the Apple, for example after changing the disk.
   - **F10** quits.

If a program does not start, try another model: many games from before 1983
want the ][+, most from 1985 on the enhanced //e. A joystick goes into the
second port (F9 switches between joystick, mouse and paddles).

## The ROM images

They go next to the program, under these names. One of the first three is
enough to start:

| File | What it is | Size | Needed |
|---|---|---|---|
| `_Apple.Rom` | Apple ][+ ROM, $D000-$FFFF | 12K | For the ][+ |
| `_AppleIIe.Rom` | //e ROM, $C000-$FFFF | 16K | For the //e |
| `_AppleIIeEnh.Rom` | Enhanced //e ROM, $C000-$FFFF | 16K | For the enhanced //e |
| `_AppleIIeVideo.Rom` | Enhanced //e video ROM | 4K | Optional: MouseText |
| `_Disk16.Rom` | 16-sector Disk II boot PROM | 256 bytes | Optional, recommended |
| `_Disk13.Rom` | 13-sector Disk II boot PROM | 256 bytes | Optional |

Find the images under these names, then copy or rename them to A2's
names. Other emulators and ROM archives use these names:

| A2 name | AppleWin name | Chips (MAME and dump names) |
|---|---|---|
| `_Apple.Rom` | `Apple2_Plus.rom` | 341-0011, -0012, -0013, -0014, -0015, -0020 (2K each, $D000 to $F800) |
| `_AppleIIe.Rom` | `Apple2e.rom` | 342-0135 ($C000-$DFFF) + 342-0134 ($E000-$FFFF), 8K each |
| `_AppleIIeEnh.Rom` | `Apple2e_Enhanced.rom` | 342-0349-B (one 16K file), or MAME's 342-0304-A + 342-0303-A |
| `_AppleIIeVideo.Rom` | - | 342-0265-A (`342-0265-a.chr` in MAME) |
| `_Disk16.Rom` | `DISK2.rom` | 341-0027 (`341-0027-a.p5` in MAME) |
| `_Disk13.Rom` | `DISK2-13sector.rom` | 341-0009 |

If you have the ROM as separate chip dumps, join them in address order
with the Shell:

    Join 341-0011 341-0012 341-0013 341-0014 341-0015 341-0020 AS _Apple.Rom
    Join 342-0135-A 342-0134-A AS _AppleIIe.Rom

A2 looks for these files in its current directory. From Workbench that
is its own drawer; from a Shell, `CD` to A2's drawer first. If the ROM
it needs is missing, A2 says which file and where it looked, then quits.

A2 tells the machines apart by size: a 12K file is a ][+ and a 16K file
is a //e (enhanced if it has a 65C02 at $FBC0). A 16K ][+ dump that
starts at $C000 would therefore load as a //e; cut it down to the last
12K. A raw image, a DOS 3.3 binary (4-byte header) or a ProDOS file with
its $80-byte header all load.

Without `_Disk16.Rom` A2 uses its own fast boot page. Most disks are happy
with it, but ProDOS 1.x boot blocks are not: they copy part of the real
PROM, patch it, and stop with ERR (Ultima I from 1986 is one). With the
file present every disk boots through the real PROM.

With `_Disk13.Rom` present, disks that only have 13-sector tracks (the
DOS 3.1 / 3.2 era) boot from it automatically.

## Starting A2

**From Workbench:** double-click the A2 icon. A disk image given as a
project argument (shift-click) boots at once.

| Tooltype | Effect |
|---|---|
| `IIE` | Apple //e |
| `ENHANCED` | Enhanced //e |
| `TWODRIVES` | Second drive |

**From the Shell:**

```
A2 [-2] [-e|-c|-p] [diskimage [diskimage2]]
```

| Option | Effect |
|---|---|
| `-p` | Apple ][+, whatever is saved in the settings |
| `-e` | Apple //e |
| `-c` | Enhanced //e (65C02) |
| `-2` | Second drive |

- A disk image goes into drive 1 and boots at once, without the settings
  window. A second image goes into drive 2.
- A DOS 3.3 binary file (with its load address and length header) is
  loaded and run from its address instead.
- With no disk given, A2 starts with its settings window.
- With no disk in drive 1 the Apple starts in Applesoft instead of waiting
  for a disk.

## Keys

The Apple keyboards have no function keys, so A2 uses the Amiga's for
itself.

**A2's own keys**

| Key | Action |
|---|---|
| Right-Amiga+P | Settings window |
| Right-Amiga+L | Load a disk image |
| Right-Amiga+S | Save a disk image |
| Right-Amiga+W | Drive 1: write protected / writable |
| Right-Amiga+Shift+W | The same for drive 2 |
| F1 - F4 | Speed 50 / 100 / 150 / 200% |
| F5 | No speed limit |
| F7 | Drive lights off / on |
| F9 | Next controller: joystick, mouse, analog joystick, Atari paddles |
| F10 or Right-Amiga+Q | Quit to Workbench. A2 warns about a changed disk and asks first. |
| Help | A line of key help on the screen; press again for the next line |

**Keys of the Apple**

| Key | On the Apple |
|---|---|
| Del | Reset (Ctrl-Reset) |
| Ctrl+Del | Reboot |
| Left Alt, Right Alt | The two Apple keys (joystick buttons 0 and 1) |
| Arrow keys | The cursor keys |
| Numpad 4 / 6 / 8 / 2 | Move the joystick's centre left / right / up / down |
| Numpad 5 | Joystick centre back to the middle |

- Keys typed faster than the Apple program reads them wait in a 15-key
  queue instead of replacing each other.
- The //e has lowercase. For older games that only know capitals, turn
  Caps Lock on, as on a real //e.
- The mouse buttons act as the Apple keys too, except while a program has
  the mouse card switched on.

## Settings window

The window has these pages:

- **Apple:** machine (Apple ][+, Apple //e, Enhanced //e), speed,
  controller (joystick, mouse, analog joystick, Atari paddles),
  upper-case keys, sound.
- **Drives, screen:** a disk (or Empty) for each drive, second drive,
  write protection per drive, drive lights, screen mode, Monochrome.
- **Cards:** the //e's cards (see [The Apple //e](#the-apple-e)).

The machine, the second drive and the screen mode can only be chosen in
the window shown at the start; opened while A2 runs, they are greyed out.

Start / Use applies the settings. Save also keeps them in `ENVARC:A2.*`,
including the start disks.

Opened while A2 runs (Right-Amiga+P), the drive rows show what is in the
drives, and Use swaps disks.

## Disks

| Format | Load | Save |
|---|---|---|
| `.dsk` / `.do` | Yes | Yes |
| `.po` (ProDOS order) | Yes | Yes |
| `.nib` | Yes | Yes |
| `.2mg` | Yes | Yes |
| DDD | Yes | Yes |
| `.woz` (WOZ 1 and 2, 5.25") | Yes | No |

**WOZ disks** are emulated bit by bit, in step with the 6502: the disk
turns one bit every 4 cycles, the controller's shift register is modelled,
and half and quarter tracks are where the image puts them. Copy protection
that counts or times bits therefore works. Writes to a WOZ disk work while
A2 runs but are not saved to the file.

**Write protection:**

- A disk image whose AmigaDOS write bit is off (`Protect image -w`) goes
  into the drive write protected. A WOZ image marked write protected does
  too.
- The settings window has a box per drive, and Right-Amiga+W switches
  drive 1 (with Shift: drive 2). Loading another image starts again from
  the file.
- Some programs insist on a protected disk: the original Wizardry (1981)
  shows a black screen after its title until its boot disk is write
  protected.
- AppleWorks writes to its program disk. With a protected WOZ image it
  asks for the notch to be uncovered: untick the box or press
  Right-Amiga+W.

Saving a disk that cannot be decoded does not overwrite the file.

**Drive lights:** a small dim-green light per drive below the picture
shows when that drive's motor runs. F7 turns them off or on (remembered
in `ENVARC:`).

## The Apple //e

- 128K, with RamWorks-style memory up to 1 MB (AppleWorks shows it as a
  larger desktop). Each 64K bank is allocated when first used.
- 80 columns (PR#3) and double hi-res, shown on a second, 640-wide Amiga
  screen.
- Interrupts.

**Cards.** The Cards page has a box for each card. They are fitted when
A2 starts, so these boxes can only be changed in the window shown at the
start.

| Slot | Card | Notes |
|---|---|---|
| 1 | Printer | Output goes to the file named in `ENV:A2.Printer` (default `RAM:A2.print`) as plain text. With `SetEnv A2.PrinterRaw 1` the bytes are stored exactly as sent. |
| 2 | Super Serial Card | On `serial.device` unit 0 (`ENV:A2.SerialDevice`, `ENV:A2.SerialUnit`). The device is opened when an Apple program first uses the card. Its DIP switches read as 9600 baud, communications mode, 8 data bits, 1 stop bit, no parity. |
| 4 | AppleMouse II | Driven by the Amiga mouse and its left button; the card's ROM is A2's own. MousePaint, Dazzle Draw, Mouse Desk and GEOS use it. Mouse interrupts need speed regulation on (the default). Pascal programs can read it as a character device (the same "X,Y,button" line as `IN#4`). |
| 5 | Clock | ProDOS takes the date and time from the Amiga. ProDOS works out the year from the weekday, so old ProDOS versions show an old year. |
| - | 1 MB memory | See above. |

## Display

### Monochrome

The Monochrome setting shows double hi-res as 560 black and white pixels,
which Mouse Desk, GEOS and Publish It! are drawn for.

On the //e plain hi-res is shown the same way, as a monochrome monitor
does: 560 positions, with the half-dot shift of bytes that have their top
bit set (mixed mode's four text lines included). The ][+ keeps its 280
white pixels.

### Split screens

A program that switches video modes at the same lines of every frame (it
times itself from the //e's `$C019`) gets its split picture, for example
hi-res above and text below at a line of its choosing.

- Up to four bands, in whole lines.
- 40-column text, lo-res and hi-res on either page.
- Text and lo-res of the same page cannot be mixed this way.
- Flashing text does not flash below the first band.
- Needs speed regulation on and a native Amiga screen mode.

Changes in the middle of a line (French Touch's "Crazy Cycles", "Super
Mixed Mode") are shown too. Such demos find the beam by reading the
"floating bus" (a soft switch or `$C070` read returns the byte the video
circuit is fetching), which A2 provides. When switches come inside the
lines of two frames running, A2 draws the picture itself, byte by byte in
the mode in effect at that place on the screen, and shows that instead.

- 40-column text, lo-res and hi-res on either page, mixed in any way.
- Drawn at most every second frame, which costs speed: on a 68030 at
  50 MHz Crazy Cycles runs at roughly half to three quarters of a real
  Apple's speed.
- Text does not flash and the drive lights are not shown meanwhile.
- Not with 80 columns or double hi-res.

### RGB card modes (//e)

The Cards page has a box "RGB card modes (//e)" (`ENV:A2.RgbCard`), off
unless ticked. This one can be changed while A2 runs. With it ticked A2
follows the extra modes of the Video-7 / AppleColor RGB cards.

**Double hi-res modes.** A program picks one by toggling annunciator 3
with 80COL on or off:

| Mode | Picture |
|---|---|
| 140 colours | Ordinary double hi-res |
| 560 black and white | One dot per bit |
| Mixed | Each byte's top bit chooses colour or black and white |
| 160 colours | Two 4-bit pixels per byte |

**Coloured 40-column text.** In 40-column text with double hi-res
switched on (`$C05E`), each character takes its colours from aux memory at
the same address: the high four bits are the foreground, the low four the
background, from the 16 lo-res colours.

**Foreground/background hi-res.** In hi-res with double hi-res switched
on and 80COL off, each byte's seven dots take their two colours from aux
memory in the same way. In mixed mode the four text lines are coloured
text.

**Text colour.** The Video-7 RGB-SL7 has switches that colour ordinary
text. The Cards page's "RGB card text" box (`ENV:A2.RgbText`) does the
same: White (the default), Green, Amber or Blue, on black, in 40 and 80
columns and in the text lines of mixed modes. Inverse and flashing
characters stay white on black (AppleWin's rule). It takes effect only
with the RGB card box ticked, and can be changed while A2 runs.

**Lo-res with coloured text.** In mixed lo-res on page 1 with double
hi-res switched on and 80COL off, the four text lines under the picture
are coloured text, lined up with the lo-res blocks.

Apple's own demo disks for the card, "The Apple Extended 80-Column
Text / AppleColor Card Demo" (1984, two disks), run through these modes
and are a good test.

Things to know with the box ticked:

- Mouse Desk shows in 560 black and white by itself, without the
  Monochrome setting.
- Dazzle Draw and Dragon Wars show in black and white. Like the Sierra
  games, they pick the mixed mode, but unlike them they leave each
  byte's top bit clear, which mixed mode shows as black and white. This
  is why the box is off at first.
- The Sierra games (The Black Cauldron, Leisure Suit Larry) show their
  pictures in colour and their text in sharp black and white.
- A program that leaves double hi-res on when it returns to 40-column
  text, plain hi-res or mixed lo-res shows whatever is in aux memory as
  colours.

## Speed

- A stock A1200 (68020/14 MHz) runs Lode Runner at full speed. Heavier
  games may fall a little short, and WOZ disks load more slowly than other
  formats on it.
- Measured on real machines, as a share of a real Apple's speed:

| Program | A500, 68030/40 | A2000, 68030/50 | A1200, 68030/50 | A4000, 68060/50 |
|---|---|---|---|---|
| Lode Runner (][+) | 100% | 100% | 99% | 100% |
| Thexder, demo (//e) | 38% | 68% | 74% | 100% |
| Airheart, demo (//e) | 21% | 66% | 65% | 100% |
| Mouse Desk, desktop (//e) | 30% | 37% | 32% | 100% |

- Memory speed counts as much as the processor. The A500 (GVP A530) has
  fast RAM at less than half the A2000's speed and much slower chip RAM;
  there even Karateka on the ][+ runs at about half speed (A2000: 92%).

- Programs that switch //e memory banks or video pages all the time, or
  draw a lot in double hi-res, are the slow ones on a 68030.
- WOZ disks are slower while they load, because every bit is emulated.
- F1 - F4 set 50 / 100 / 150 / 200%, F5 removes the limit.

## Known issues

This is a beta. Reports of programs that fail are welcome: say which disk
image, which Apple model and which Amiga.

- A2 needs a native Amiga screen mode (ECS or AGA). It does not open on a
  graphics card.
- WOZ disks cannot be saved; changes to them are lost when A2 quits.
- Only 5.25" disks: 3.5" and hard disk images are refused.
- .nib images of some copy-protected disks do not work because the format
  leaves out what the protection checks (Summer Games). Use a WOZ image.

## New since Apple 2000

Compared with Apple 2000 1.3:

- The Apple //e and enhanced //e, with the cards and display modes above.
- No ReqTools needed: the standard ASL file requester and system
  requesters.
- The undocumented NMOS 6502 opcodes (LAX, SAX, DCP, ISC, SLO, RLA, SRE,
  RRA, ANC, ALR, ARR, AXS, the multi-byte NOPs and the rest). Only the JAM
  opcodes still stop the CPU, as on a real 6502.
- More disk formats, and bit-level WOZ emulation.
- A settings window, drive lights, write protection, a type-ahead queue.
- A stock A1200 now runs Lode Runner at full speed (it was about 85%).

## Building

A2 builds with vasm (`vasmm68k_mot`) and the Amiga NDK's assembler
includes, on Linux or WSL:

```
./build.sh
```

`build.sh` expects both where Bebbo's amiga-gcc puts them
(`/opt/amiga`); change `PATH` and `NDK` in it if yours are elsewhere.
The program is written to `out/A2`.

`test/` has generators for small Apple programs that check the emulation;
each one says at the top what it checks and how to run it.

## Credits

**Apple 2000** (1994) is the work of **Kevin Kralian**, who wrote this
emulator's 6502 core, its hi-res and text drawing and its disk code, and in
2017 released the source under the MIT licence. Without that A2 would not
exist. His original manual, with his own thanks, is in `docs/`.

The source was published on Aminet by the Amiga Source Code Preservation
project (misc/emu/Apple2000v13_src.lha); his own copy is at
https://github.com/kkralian/Apple2000.

**A2** is developed by Laine Jones, with the help of Anthropic's Claude.

These were a great help; none of their code is in A2:

- Jim Sather, *Understanding the Apple IIe*: the video timing.
- The AppleWin project: the reference A2's RGB card modes, double hi-res
  colours and serial card switches were compared with.
- John K. Morris (Applesauce): the WOZ disk image format.
- Klaus Dormann: the 6502 functional test the CPU is checked with.
- Volker Barthelmann and Frank Wille: the vasm assembler.

Apple, Apple II and AppleWorks are trademarks of Apple Inc. A2 is not
connected with Apple.

## Licence

A2 is free software: you can redistribute it and/or modify it under the
terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. It is distributed in the hope that it will be useful, but
WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY
or FITNESS FOR A PARTICULAR PURPOSE. The full text is in `LICENSE`.

Apple 2000 is (C) 1994 Kevin Kralian. His code keeps its MIT licence as
well; the text is in `LICENSE-Apple2000.txt` and must stay with any copy.
