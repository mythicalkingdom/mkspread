{ mkspread - a terminal spreadsheet for users of classic DOS spreadsheets.
  Copyright (C) 2026 The mkspread authors

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <https://www.gnu.org/licenses/>. }

{ Thin terminal layer over mktui (screen of cells with a diffed render, key parser,
  raw mode; Linux and Windows): drawing primitives and logical-key input.  The look is
  the one this program always had: white on black, black on cyan for the bars, bold
  yellow for messages, drawn with the palette colours of the terminal. }
unit terminal;
{$mode objfpc}{$H+}

interface

uses TuiKeys;

type
  TAttr = (taNormal, taHi, taMsg, taRef0, taRef1, taRef2, taRef3);   { taRef: the cells a typed formula refers to }

{ False when there is no terminal to draw on }
function TermInit: Boolean;
procedure TermDone;
{ colour: 0 decide from the terminal (NO_COLOR, TERM), 1 always colours, 2 never: reverse video and bold }
procedure TermSetColourMode(mode: Integer);
function TermIsMono: Boolean;
{ leave the screen for a while (a shell, a command) and come back }
procedure TermSuspend;
procedure TermResume;
function TermWidth: Integer;
function TermHeight: Integer;
procedure TermClear;
{ x, y are 1-based.  s is UTF-8. }
procedure TermPut(x, y: Integer; a: TAttr; const s: string);
procedure TermCursor(x, y: Integer);
procedure TermHideCursor;
procedure TermRefresh;
{ Wait up to ms milliseconds (-1 = forever) for a key; kNone on timeout. }
function TermReadKey(ms: Integer): Integer;
{ the logical key (keys.pas) of a key event of the parser; kNone for keys the program has no use for }
function KeyOfEvent(const e: TTuiKey): Integer;

implementation

uses keys, TuiCell, TuiScreen, TuiTerm, SysUtils;

const
  kmShiftBit = TuiKeys.kmShift;

var
  Scr: TTuiScreen = nil;
  ColourMode: Integer = 0;
  CurX: Integer = 0;
  CurY: Integer = 0;
  CurOn: Boolean = False;
  Mono: Boolean = False;

{ a terminal without colours: NO_COLOR is set, or TERM names one of the mono terminals }
function TermIsMono: Boolean;
var
  t: string;
  i: Integer;
const
  Mono: array[0..8] of string = ('dumb', 'vt100', 'vt102', 'vt52', 'vt220-nam', 'ansi-mono', 'tvi', 'wyse', 'adm');
begin
  case ColourMode of
    1: exit(False);
    2: exit(True);
  end;
  if GetEnvironmentVariable('NO_COLOR') <> '' then exit(True);
  t := LowerCase(GetEnvironmentVariable('TERM'));
  if (t = '') or (Pos('mono', t) > 0) then exit(t <> '');
  for i := 0 to High(Mono) do
    if (t = Mono[i]) or ((Mono[i] = 'tvi') and (Copy(t, 1, 3) = 'tvi')) or
       ((Mono[i] = 'wyse') and (Copy(t, 1, 4) = 'wyse')) or ((Mono[i] = 'adm') and (Copy(t, 1, 3) = 'adm')) then
      exit(True);
  Result := False;
end;

procedure TermSetColourMode(mode: Integer);
begin
  ColourMode := mode;
end;

function OpenScreen: Boolean;
var
  c, r: Integer;
begin
  Result := False;
  if not TuiTermSize(c, r) then begin c := 80; r := 25; end;
  if Scr = nil then Scr := TTuiScreen.Create(c, r, TuiTermDepth)
  else Scr.Resize(c, r);
  Result := Scr.Open;
end;

function TermInit: Boolean;
begin
  Mono := TermIsMono;
  Result := OpenScreen;
end;

procedure TermDone;
begin
  if Scr <> nil then Scr.Close;
end;

procedure TermSuspend;
begin
  if Scr <> nil then Scr.Close;
end;

procedure TermResume;
begin
  if OpenScreen then
  begin
    Scr.Invalidate;
    Scr.Clear;
  end;
end;

function TermWidth: Integer;
begin
  Result := Scr.Cols;
end;

function TermHeight: Integer;
begin
  Result := Scr.Rows;
end;

procedure TermClear;
begin
  Scr.Clear;
end;

procedure TermPut(x, y: Integer; a: TAttr; const s: string);
begin
  if s = '' then exit;
  if Mono then
  begin
    { no colours: plain, reverse video for the bars, bold for messages }
    case a of
      taNormal: Scr.PutText(x - 1, y - 1, s, 0, 0, 0);
      taHi:     Scr.PutText(x - 1, y - 1, s, 0, 0, cfReverse);
      taMsg:    Scr.PutText(x - 1, y - 1, s, 0, 0, cfBold);
      taRef0, taRef1, taRef2, taRef3: Scr.PutText(x - 1, y - 1, s, 0, 0, cfUnderline);
    end;
    exit;
  end;
  case a of
    taNormal: Scr.PutText(x - 1, y - 1, s, TuiIndex(7), TuiIndex(0), 0);
    taHi:     Scr.PutText(x - 1, y - 1, s, TuiIndex(0), TuiIndex(6), 0);
    taMsg:    Scr.PutText(x - 1, y - 1, s, TuiIndex(3), TuiIndex(0), cfBold);
    taRef0:   Scr.PutText(x - 1, y - 1, s, TuiIndex(0), TuiIndex(2), 0);
    taRef1:   Scr.PutText(x - 1, y - 1, s, TuiIndex(0), TuiIndex(3), 0);
    taRef2:   Scr.PutText(x - 1, y - 1, s, TuiIndex(7), TuiIndex(5), 0);
    taRef3:   Scr.PutText(x - 1, y - 1, s, TuiIndex(7), TuiIndex(4), 0);
  end;
end;

procedure TermCursor(x, y: Integer);
begin
  CurX := x;
  CurY := y;
  CurOn := True;
end;

procedure TermHideCursor;
begin
  CurOn := False;
end;

procedure TermRefresh;
begin
  if CurOn then Scr.SetCursor(CurX - 1, CurY - 1, True)
  else Scr.SetCursor(0, 0, False);
  Scr.Flush;
end;

{ ------------------------------------------------------------------ keys }

function KeyOfEvent(const e: TTuiKey): Integer;
var
  ch: Integer;
  ctrl, alt, shift: Boolean;
begin
  Result := kNone;
  ctrl := (e.Mods and kmCtrl) <> 0;
  alt := (e.Mods and kmAlt) <> 0;
  shift := (e.Mods and kmShift) <> 0;
  case e.Kind of
    kkChar:
      begin
        ch := e.Ch;
        if ctrl and not alt then
        begin
          { Ctrl-letter: 1..26 }
          if (ch >= Ord('a')) and (ch <= Ord('z')) then exit(Canonical(ch - 96));
          if (ch >= Ord('A')) and (ch <= Ord('Z')) then exit(Canonical(ch - 64));
          exit(kNone);
        end;
        if alt then
        begin
          if (ch < 128) and (Chr(ch) in ['a'..'z', 'A'..'Z']) then exit(MakeAlt(Chr(ch)));
          exit(kNone);
        end;
        Result := Canonical(ch);
      end;
    kkKey:
      case e.Code of
        TuiKeys.kUp:    if ctrl then Result := kCtrlUp else Result := keys.kUp;
        TuiKeys.kDown:  if ctrl then Result := kCtrlDown else Result := keys.kDown;
        TuiKeys.kLeft:  if ctrl then Result := kCtrlLeft else Result := keys.kLeft;
        TuiKeys.kRight: if ctrl then Result := kCtrlRight else Result := keys.kRight;
        TuiKeys.kHome:  if ctrl then Result := kCtrlHome else Result := keys.kHome;
        TuiKeys.kEnd:   if ctrl then Result := kCtrlEnd else Result := keys.kEnd;
        TuiKeys.kPgUp:  if ctrl then Result := kCtrlPgUp else Result := keys.kPgUp;
        TuiKeys.kPgDn:  if ctrl then Result := kCtrlPgDn else Result := keys.kPgDn;
        TuiKeys.kIns:   Result := keys.kIns;
        TuiKeys.kDel:   Result := keys.kDel;
        TuiKeys.kBack:  Result := keys.kBackspace;
        TuiKeys.kEnter: Result := keys.kEnter;
        TuiKeys.kTab:   if shift then Result := keys.kShiftTab else Result := keys.kTab;
        TuiKeys.kEsc:   Result := keys.kEsc;
        TuiKeys.kF1..TuiKeys.kF10:
          if alt then Result := kAltF1 + (e.Code - TuiKeys.kF1)
          else if not ctrl then Result := keys.kF1 + (e.Code - TuiKeys.kF1);
      end;
    kkResize: Result := keys.kResize;
  end;
end;

function TermReadKey(ms: Integer): Integer;
var
  e: TTuiKey;
  c, r: Integer;
begin
  Result := kNone;
  if not TuiReadKey(e, ms) then exit;
  if e.Kind = kkResize then
  begin
    if TuiTermSize(c, r) then Scr.Resize(c, r);
  end;
  Result := KeyOfEvent(e);
end;

end.
