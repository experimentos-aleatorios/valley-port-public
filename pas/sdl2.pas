unit sdl2;
{ Minimal hand-written SDL2 bindings for the port.
  SDL2 is a C library; FPC reaches it with plain `external 'SDL2'` declarations,
  so no extra Pascal package is needed (nothing to install). }
{$mode objfpc}{$H+}
interface

const
  SDL_INIT_VIDEO  = $00000020;
  SDL_INIT_AUDIO  = $00000010;
  SDL_INIT_EVENTS = $00004000;

  SDL_WINDOWPOS_CENTERED   = $2FFF0000;
  SDL_WINDOW_SHOWN         = $00000004;
  SDL_RENDERER_ACCELERATED = $00000002;

  SDL_PIXELFORMAT_ARGB8888 = $16362004;
  SDL_AUDIO_S16LSB         = $8010;
  SDL_AUDIO_S16SYS         = SDL_AUDIO_S16LSB; { x86 is little-endian }

  { P5.2 — THE ONE WRONG CONSTANT IN THIS BINDING, AND IT COST THE USER THE
    KEYBOARD.  SDL's event types are an ENUM: SDL_KEYDOWN = 0x300 and SDL_KEYUP
    is the NEXT enumerator, i.e. 0x301 — NOT 0x400 (0x400 is
    SDL_TEXTEDITING's successor... nothing the port handles at all).
    MEASURED (this round): /usr/include/SDL2/SDL_events.h:98-102
      `SDL_KEYDOWN = 0x300,  SDL_KEYUP,  SDL_TEXTEDITING, SDL_TEXTINPUT, ...`
    and a one-line C probe printed `SDL_KEYDOWN 768  SDL_KEYUP 769`
    (../valley-port-work/p45/p45_sdl_constants.txt).  With $400 here every
    KEY RELEASE fell through the port's `case` into the else arm, so the ISR was
    never told to clear KeyHeld: EVERY KEY EVER PRESSED STAYED HELD for the rest
    of the process, which is exactly the user's "when i click left, and i click
    right the miner freezes in place" (both directions held -> P57's elseif chain
    takes LEFT, and at a cell whose left neighbour is blocked the player cannot
    move at all).  The user's session is the evidence:
    VP_KBD_LOG output showed the release arriving as `sdl other type=769`.
    Every GATE missed it because every gate writes KeyHeld/KeyLatch directly
    (`latch`/`rel`) or through the BIOS buffer (`bios`) — neither goes through
    this `case`. }
  SDL_EV_QUIT    = $100;
  SDL_EV_KEYDOWN = $300;
  SDL_EV_KEYUP   = $301;   { P3.2 added the BREAK-code path; P5.2 fixed the value }

  SDL_SCANCODE_ESCAPE = 41;

  { the fullscreen feature's constants.  Every value below was READ OUT OF THE
    INSTALLED SDL2 2.30 by a C probe that prints the enumerators — not recalled
    from documentation, which is the discipline that caught SDL_EV_KEYUP above.
    The probe printed: SDL_SCANCODE_RETURN 40, SDL_SCANCODE_KP_ENTER 88,
    KMOD_ALT 0x300 (LALT 0x100 | RALT 0x200),
    SDL_WINDOW_FULLSCREEN_DESKTOP 0x1001, SDL_WINDOW_FULLSCREEN 0x1. }
  SDL_SCANCODE_RETURN   = 40;
  SDL_SCANCODE_KP_ENTER = 88;
  KMOD_LALT = $0100;
  KMOD_RALT = $0200;
  KMOD_ALT  = KMOD_LALT or KMOD_RALT;
  { DESKTOP fullscreen: the window grows to the desktop and SDL lets the window
    manager place it full-screen — the DISPLAY MODE is NOT changed, so nothing has
    to be restored when the game exits (a real mode switch, SDL_WINDOW_FULLSCREEN,
    would leave the panel in a changed mode). }
  SDL_WINDOW_FULLSCREEN_DESKTOP = $1001;
  SDL_WINDOW_FULLSCREEN         = $0001;

  SDL_EVENT_SIZE = 56; { sizeof(SDL_Event) in SDL2 }

type
  TSDLWindow        = Pointer;
  TSDLRenderer      = Pointer;
  TSDLTexture       = Pointer;
  TSDLAudioDeviceID = LongWord;

  { PORT P4.6(b): needed by the display path's window sizing — the HAL asks the
    desktop how big it is so a 640x480 title is not shown in a 1920x1440 window
    on a smaller panel.  Layout is SDL2's SDL_DisplayMode: Uint32 format, int w,
    int h, int refresh_rate, void *driverdata. }
  TSDLDisplayMode = record
    format:       LongWord;
    w, h:         LongInt;
    refresh_rate: LongInt;
    driverdata:   Pointer;
  end;
  PSDLDisplayMode = ^TSDLDisplayMode;

  { SDL_Event is an opaque 56-byte union; we read the few fields we need by
    offset (type@0, key.repeat@13, key.keysym.scancode@16) instead of modelling
    the union, which keeps the binding honest across SDL versions. }
  TSDLEvent = record
    bytes: array[0..SDL_EVENT_SIZE - 1] of Byte;
  end;

  { SDL_Rect — the destination rectangle the port draws its texture into.  The port
    computes this itself (see HalDispDstRect) instead of letting SDL's logical-size
    mechanism decide, because the SCALE it must use depends on flags SDL knows
    nothing about: `--1x` has to stay 1:1 even in fullscreen. }
  TSDLRect = record
    x, y: LongInt;
    w, h: LongInt;
  end;
  PSDLRect = ^TSDLRect;

  TSDLAudioSpec = record
    freq:     LongInt;
    format:   LongWord;
    channels: Byte;
    silence:  Byte;
    samples:  Word;
    padding:  Word;
    size:     LongWord;
    callback: Pointer;
    userdata: Pointer;
  end;
  PSDLAudioSpec = ^TSDLAudioSpec;

function SDL_Init(flags: LongWord): LongInt; cdecl; external 'SDL2';
function SDL_InitSubSystem(flags: LongWord): LongInt; cdecl; external 'SDL2';
procedure SDL_Quit; cdecl; external 'SDL2';
function SDL_GetError: PChar; cdecl; external 'SDL2';

function SDL_CreateWindow(title: PChar; x, y, w, h: LongInt; flags: LongWord): TSDLWindow; cdecl; external 'SDL2';
procedure SDL_DestroyWindow(win: TSDLWindow); cdecl; external 'SDL2';
procedure SDL_SetWindowSize(win: TSDLWindow; w, h: LongInt); cdecl; external 'SDL2';
function SDL_SetWindowFullscreen(win: TSDLWindow; flags: LongWord): LongInt; cdecl; external 'SDL2';
procedure SDL_GetWindowSize(win: TSDLWindow; w, h: PLongInt); cdecl; external 'SDL2';
{ the renderer's OUTPUT size — the coordinate space a destination rectangle is
  interpreted in.  It follows the window, but only after SDL has processed the
  resize event, so a fullscreen switch can leave it one size behind; logging it is
  how that class of bug is caught (see HalDisplayRetarget). }
function SDL_GetRendererOutputSize(r: TSDLRenderer; w, h: PLongInt): LongInt; cdecl; external 'SDL2';
function SDL_GetDesktopDisplayMode(displayIndex: LongInt; mode: PSDLDisplayMode): LongInt; cdecl; external 'SDL2';
function SDL_CreateRenderer(win: TSDLWindow; index: LongInt; flags: LongWord): TSDLRenderer; cdecl; external 'SDL2';
procedure SDL_DestroyRenderer(r: TSDLRenderer); cdecl; external 'SDL2';
function SDL_RenderSetLogicalSize(r: TSDLRenderer; w, h: LongInt): LongInt; cdecl; external 'SDL2';
{ PIXEL-PERFECT presentation (the fullscreen/1x feature): integer-only scaling of
  the logical grid, and a hint that selects nearest-neighbour sampling instead of
  bilinear.  Both are advisory — an SDL older than 2.0.5 just returns an error and
  the port keeps SDL's default centred fit. }
function SDL_RenderSetIntegerScale(r: TSDLRenderer; enable: LongInt): LongInt; cdecl; external 'SDL2';
function SDL_SetHint(name, value: PChar): LongInt; cdecl; external 'SDL2';
function SDL_CreateTexture(r: TSDLRenderer; format: LongWord; access, w, h: LongInt): TSDLTexture; cdecl; external 'SDL2';
procedure SDL_DestroyTexture(t: TSDLTexture); cdecl; external 'SDL2';
function SDL_UpdateTexture(t: TSDLTexture; rect: Pointer; pixels: Pointer; pitch: LongInt): LongInt; cdecl; external 'SDL2';
function SDL_RenderClear(r: TSDLRenderer): LongInt; cdecl; external 'SDL2';
function SDL_RenderCopy(r: TSDLRenderer; t: TSDLTexture; srcrect, dstrect: Pointer): LongInt; cdecl; external 'SDL2';
{ read back the renderer's target: what the port ACTUALLY drew, with no X server and no
  window manager in the way (VP_PRESENT_DUMP, see HalPresentDump) }
function SDL_RenderReadPixels(r: TSDLRenderer; rect: Pointer; format: LongWord;
                              pixels: Pointer; pitch: LongInt): LongInt; cdecl; external 'SDL2';
procedure SDL_RenderPresent(r: TSDLRenderer); cdecl; external 'SDL2';
function SDL_PollEvent(e: Pointer): LongInt; cdecl; external 'SDL2';
function SDL_GetTicks: LongWord; cdecl; external 'SDL2';
procedure SDL_Delay(ms: LongWord); cdecl; external 'SDL2';

function SDL_OpenAudioDevice(dev: PChar; iscapture: LongInt; want, have: PSDLAudioSpec;
                             allowed_changes: LongInt): TSDLAudioDeviceID; cdecl; external 'SDL2';
procedure SDL_PauseAudioDevice(dev: TSDLAudioDeviceID; pause_on: LongInt); cdecl; external 'SDL2';
function SDL_QueueAudio(dev: TSDLAudioDeviceID; data: Pointer; len: LongWord): LongInt; cdecl; external 'SDL2';
function SDL_GetQueuedAudioSize(dev: TSDLAudioDeviceID): LongWord; cdecl; external 'SDL2';
procedure SDL_CloseAudioDevice(dev: TSDLAudioDeviceID); cdecl; external 'SDL2';

{ field readers for the opaque event union }
function SDLEventType(const e: TSDLEvent): LongWord;
function SDLEventRepeat(const e: TSDLEvent): Byte;
function SDLEventScancode(const e: TSDLEvent): LongWord;
function SDLEventMod(const e: TSDLEvent): Word;

implementation

function SDLEventType(const e: TSDLEvent): LongWord;
begin
  Result := PLongWord(@e.bytes[0])^;
end;

function SDLEventRepeat(const e: TSDLEvent): Byte;
begin
  Result := e.bytes[13];
end;

function SDLEventScancode(const e: TSDLEvent): LongWord;
begin
  Result := PLongWord(@e.bytes[16])^;
end;

function SDLEventMod(const e: TSDLEvent): Word;
begin
  { SDL_KeyboardEvent.keysym.mod (km).  MEASURED on the installed SDL2 2.30 with a
    C probe using offsetof(): sizeof(SDL_Event)=56, key.repeat@13,
    key.keysym.scancode@16, key.keysym.sym@20, key.keysym.mod@24 — SDL 2.30's
    SDL_KeyboardEvent has NO `which` field, which is why these offsets are two
    bytes lower than older SDL2 documentation implies. }
  Result := PWord(@e.bytes[24])^;
end;

end.
