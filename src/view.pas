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

{ Draws a session on the terminal.  Reads session state, never changes it
  (apart from telling it how big the cell area is). }
unit view;
{$mode objfpc}{$H+}

interface

uses session;

type
  TView = class
  public
    Expand: Boolean;       { use the whole terminal instead of 80x25 }
    procedure Draw(S: TSession);
  end;

implementation

uses uLimits, uRefEdit, Math, terminal, uSheet, uCellFmt, menutree, u8edit, helpdata, uLocaleNum, uDates, DateUtils, Classes, SysUtils;

const
  MinW = 80;
  MinH = 25;
  BorderW = 4;             { width of the row-number border }

function PadR(const s: string; n: Integer): string;
var
  u: UnicodeString;
begin
  u := UTF8Decode(s);
  if Length(u) >= n then
    Result := UTF8Encode(Copy(u, 1, n))
  else
    Result := s + StringOfChar(' ', n - Length(u));
end;

type
  TIntArray = array of Integer;

procedure DrawRow(S: TSession; r, y: Integer; const cols: TIntArray; gridW, x0: Integer; active: Boolean);
var
  buf, t: UnicodeString;
  ci, cj, c, x, w, k, av, hx, hw: Integer;
  cell: TCell;
  sel: TRange;
  rx, rw: array[0..7] of Integer;
  pre: Char;
  txt: string;

  procedure PutBuf(pos: Integer; const txt: UnicodeString);
  var
    j: Integer;
  begin
    for j := 1 to Length(txt) do
      if (pos + j - 1 >= 1) and (pos + j - 1 <= gridW) then
        buf[pos + j - 1] := txt[j];
  end;

begin
  SetLength(buf, gridW);
  for k := 1 to gridW do buf[k] := ' ';
  hx := 0;
  hw := 0;
  x := 1;
  FillChar(rx, SizeOf(rx), 0);
  FillChar(rw, SizeOf(rw), 0);
  if active then sel := S.Selection else sel := NormRange(0, 0, 0, 0);
  for ci := 0 to High(cols) do
  begin
    c := cols[ci];
    w := S.Sheet.ColWidth(c);
    if (r >= sel.R1) and (r <= sel.R2) and (c >= sel.C1) and (c <= sel.C2) then
    begin
      if hx = 0 then hx := x;
      hw := x + w - hx;
    end;
    if active then
      for k := 0 to Min(High(S.RefHL), 7) do
        if (r >= S.RefHL[k].R1) and (r <= S.RefHL[k].R2) and (c >= S.RefHL[k].C1) and (c <= S.RefHL[k].C2) then
        begin
          if rx[k] = 0 then rx[k] := x;
          rw[k] := x + w - rx[k];
        end;
    cell := S.Sheet.Find(r, c);
    if (cell <> nil) and (cell.Raw <> '') then
    begin
      if TextOf(cell, pre, txt) then
      begin
        t := UTF8Decode(txt);
        case pre of
          '''', '|':
            begin
              av := w;
              cj := ci + 1;
              while (cj <= High(cols)) and (S.Sheet.Find(r, cols[cj]) = nil) do
              begin
                Inc(av, S.Sheet.ColWidth(cols[cj]));
                Inc(cj);
              end;
              PutBuf(x, Copy(t, 1, av));
            end;
          '"':
            begin
              t := Copy(t, 1, w);
              if Length(t) < w then PutBuf(x + w - Length(t) - 1, t) else PutBuf(x, t);
            end;
          '^':
            begin
              t := Copy(t, 1, w);
              PutBuf(x + (w - Length(t)) div 2, t);
            end;
          '\':
            if t <> '' then
              for k := 1 to w do
                buf[x + k - 1] := t[((k - 1) mod Length(t)) + 1];
        end;
      end
      else
      begin
        t := UTF8Decode(ValueDisplay(cell, S.Sheet, w));
        if Length(t) > w then
        begin
          SetLength(t, w);
          for k := 1 to w do t[k] := '*';
        end;
        if EffectiveFormat(cell, S.Sheet).Kind in [fkPlusMinus, fkText] then
          PutBuf(x, t)                          { +/- bars and formula text start at the left }
        else
          PutBuf(x + w - Length(t), t);
      end;
    end;
    Inc(x, w);
  end;
  TermPut(x0 + BorderW, y, taNormal, UTF8Encode(buf));
  for k := 0 to 7 do
    if rw[k] > 0 then
      TermPut(x0 + BorderW - 1 + rx[k], y, TAttr(Ord(taRef0) + k mod 4), UTF8Encode(Copy(buf, rx[k], rw[k])));
  if hw > 0 then
    TermPut(x0 + BorderW - 1 + hx, y, taHi, UTF8Encode(Copy(buf, hx, hw)));
end;

{ one window of the worksheet: its column letters, row numbers and cells }
procedure DrawWindow(S: TSession; idx, left, top: Integer; active: Boolean);
var
  x0, y0, nrows, wtot, gridW, tw, c, r, x, i, n, line, used: Integer;
  cols, rowsList: TIntArray;
begin
  S.WinRect(idx, x0, y0, nrows, wtot);
  gridW := wtot - BorderW;
  SetLength(cols, 0);
  tw := 0;
  if S.HasTitleCols then
    for c := S.Sheet.TitleC1 to S.Sheet.TitleC2 do
    begin
      SetLength(cols, Length(cols) + 1);
      cols[High(cols)] := c;
      Inc(tw, S.Sheet.ColWidth(c));
    end;
  used := 0;
  c := left;
  while c <= MaxCol do
  begin
    if (used > 0) and (used + S.Sheet.ColWidth(c) > gridW - tw) then break;
    SetLength(cols, Length(cols) + 1);
    cols[High(cols)] := c;
    Inc(used, S.Sheet.ColWidth(c));
    Inc(c);
  end;
  SetLength(rowsList, 0);
  if S.HasTitleRows then
    for r := S.Sheet.TitleR1 to S.Sheet.TitleR2 do
    begin
      SetLength(rowsList, Length(rowsList) + 1);
      rowsList[High(rowsList)] := r;
    end;
  n := Length(rowsList);
  for r := top to top + (nrows - n) - 1 do
  begin
    SetLength(rowsList, Length(rowsList) + 1);
    rowsList[High(rowsList)] := r;
  end;
  { column letters }
  TermPut(x0, y0, taHi, StringOfChar(' ', wtot));
  x := x0 + BorderW;
  for i := 0 to High(cols) do
  begin
    c := S.Sheet.ColWidth(cols[i]);
    if x + c - 1 > x0 + wtot - 1 then break;
    TermPut(x + (c - Length(ColLetter(cols[i]))) div 2, y0, taHi, ColLetter(cols[i]));
    Inc(x, c);
  end;
  { rows }
  for line := 0 to High(rowsList) do
  begin
    r := rowsList[line];
    if r > MaxRow then break;
    TermPut(x0, y0 + 1 + line, taHi, PadR(IntToStr(r), BorderW));
    DrawRow(S, r, y0 + 1 + line, cols, gridW, x0, active);
  end;
end;

procedure DrawMenu(S: TSession);
var
  d, i, x: Integer;
  nd, kid: TMenuNode;
  a: TAttr;
begin
  d := S.MenuDepth;
  nd := S.MenuNodes[d];
  x := 1;
  for i := 0 to nd.Count - 1 do
  begin
    if x + Length(nd[i].Name) > MinW + 1 then break;
    if i = S.MenuIdx[d] then a := taHi else a := taNormal;
    TermPut(x, 2, a, nd[i].Name);
    Inc(x, Length(nd[i].Name) + 2);
  end;
  kid := nd[S.MenuIdx[d]];
  TermPut(1, 3, taNormal, PadR(kid.PanelText, MinW));
end;

procedure DrawHelp(S: TSession; w, h: Integer);
var
  i, k, x, y, first, rows, idx, wd: Integer;
  rel, lines: TStringList;
  body: string;
  a: TAttr;
begin
  idx := HelpIndexOf(S.HelpId);
  if idx < 0 then exit;
  rel := TStringList.Create;
  lines := TStringList.Create;
  try
    rel.Delimiter := ',';
    rel.StrictDelimiter := True;
    rel.DelimitedText := HelpRelated(idx);
    lines.Text := HelpBody(idx);
    TermPut(1, 1, taNormal, PadR(' ' + HelpTitle(idx), w - 5));
    TermPut(w - 3, 1, taHi, 'HELP');
    rows := h - 5;
    for y := 2 to h do TermPut(1, y, taNormal, StringOfChar(' ', w));
    y := 3;
    for i := S.HelpScroll to lines.Count - 1 do
    begin
      if y - 3 >= rows then break;
      TermPut(2, y, taNormal, Copy(lines[i], 1, w - 2));
      Inc(y);
    end;
    if S.HelpId = 'index' then
    begin
      { one topic per line, in two columns when there are many }
      y := 3 + lines.Count + 1;
      rows := h - 2 - y;
      if rows < 1 then rows := 1;
      first := (S.HelpSel div (2 * rows)) * 2 * rows;       { a page holds two columns }
      for i := first to rel.Count - 1 do
      begin
        if i - first >= 2 * rows then break;
        k := HelpIndexOf(rel[i]);
        if k < 0 then continue;
        if i = S.HelpSel then a := taHi else a := taNormal;
        TermPut(3 + ((i - first) div rows) * 38, y + (i - first) mod rows, a, PadR(HelpTitle(k), 36));
      end;
    end
    else if rel.Count > 0 then
    begin
      { related topics on the second line from the bottom: the selected one is lit }
      first := 0;
      while first < S.HelpSel do
      begin
        wd := 10;
        for i := first to S.HelpSel do
          if HelpIndexOf(rel[i]) >= 0 then Inc(wd, Length(HelpTitle(HelpIndexOf(rel[i]))) + 2);
        if wd <= w then break;
        Inc(first);
      end;
      TermPut(2, h - 2, taNormal, 'See also:');
      x := 12;
      for i := first to rel.Count - 1 do
      begin
        k := HelpIndexOf(rel[i]);
        if k < 0 then continue;
        body := HelpTitle(k);
        if x + Length(body) > w then break;
        if i = S.HelpSel then a := taHi else a := taNormal;
        TermPut(x, h - 2, a, body);
        Inc(x, Length(body) + 2);
      end;
    end;
    TermPut(2, h, taNormal, 'Esc leave  Backspace previous  F1 index  Enter go  Arrows choose or scroll');
  finally
    rel.Free;
    lines.Free;
  end;
end;

procedure TView.Draw(S: TSession);
var
  w, h, gridW, gridRows, rc, r, c, x, cx, i, n, line, ly: Integer;
  cols, rowsList: TIntArray;
  st, mname, es: string;
  p: Integer;
  stp: string;
  cell: TCell;
  sel: TRange;
begin
  w := TermWidth;
  h := TermHeight;
  SetLength(S.RefHL, 0);
  if (S.Mode in [mValue, mEdit]) and (S.Entry <> '') and (S.Entry[1] in ['+', '-', '(', '@', '#', '$', '.', '0'..'9']) then
    S.RefHL := FormulaBlocks(S.Entry);
  TermClear;
  TermHideCursor;
  if (w < MinW) or (h < MinH) then
  begin
    TermPut(1, 1, taNormal, Format('Terminal too small (%dx%d): mkspreadt needs at least 80x25.', [w, h]));
    TermRefresh;
    exit;
  end;
  if not Expand then
  begin
    w := MinW;
    h := MinH;
  end;
  if S.Mode = mHelp then
  begin
    S.GridRows := h - 5;
    DrawHelp(S, w, h);
    TermRefresh;
    exit;
  end;
  S.ScreenW := w;
  S.ScreenH := h;
  S.ApplyGeometry;
  S.Normalize;

  { line 1: cell status and mode indicator }
  st := ColLetter(S.CurCol) + IntToStr(S.CurRow) + ':';
  cell := S.Sheet.Find(S.CurRow, S.CurCol);
  if (cell <> nil) and not cell.Fmt.UseGlobal then st := st + ' (' + FormatTag(cell.Fmt) + ')';
  if S.Sheet.ColWidthIsSet(S.CurCol) then st := st + ' [W' + IntToStr(S.Sheet.ColWidth(S.CurCol)) + ']';
  if (cell <> nil) and (cell.Raw <> '') and (cell.Raw[1] in ValueStarts) then st := st + ' ' + CanonicalToLocal(cell.Raw)
  else if cell <> nil then st := st + ' ' + cell.Raw;
  case S.Mode of
    mReady: mname := 'READY';
    mLabel: mname := 'LABEL';
    mValue: mname := 'VALUE';
    mEdit:  mname := 'EDIT';
    mMenu:  mname := 'MENU';
    mGoto:  mname := 'POINT';
    mPrompt: mname := 'EDIT';
    mPoint: mname := 'POINT';
    mNames: mname := 'NAMES';
    mFind: mname := 'FIND';
    mHelp: mname := 'HELP';
  end;
  TermPut(1, 1, taNormal, PadR(st, w - Length(mname) - 1));
  if S.FPActive then mname := 'POINT';
  if S.IndicatorText <> '' then mname := S.IndicatorText;
  TermPut(w - Length(mname) + 1, 1, taHi, mname);

  { lines 2-3: control panel }
  cx := 0;
  case S.Mode of
    mMenu: DrawMenu(S);
    mLabel, mValue:
      begin
        es := S.Entry;
        if (S.Mode = mLabel) and ((es = '') or not (es[1] in LabelPrefixes)) then
          es := '''' + es;
        if Length(UTF8Decode(es)) > w - 1 then
          es := UTF8Encode(Copy(UTF8Decode(es), Length(UTF8Decode(es)) - w + 2, w));
        TermPut(1, 2, taNormal, es);
        cx := Length(UTF8Decode(es)) + 1;
      end;
    mEdit:
      begin
        TermPut(1, 2, taNormal, PadR(S.Entry, w - 1));
        cx := S.EditPos + 1;
      end;
    mGoto:
      begin
        es := 'Enter address to go to: ' + S.Entry;
        TermPut(1, 2, taNormal, es);
        cx := Length(es) + 1;
      end;
    mPrompt:
      begin
        es := S.PromptText + ' ' + S.Entry;
        TermPut(1, 2, taNormal, es);
        if S.PromptIsText then
          cx := U8Len(S.PromptText) + 2 + S.EditPos
        else
          cx := Length(es) + 1;
      end;
    mNames:
      begin
        x := 1;
        ly := 2;
        if (S.NameReturn = mPrompt) and (S.PromptFilter <> '') then
        begin
          { choosing a file: the prompt with the directory and pattern, the files below }
          TermPut(1, 2, taNormal, S.PromptText + ' ' + IncludeTrailingPathDelimiter(GetCurrentDir) + '*');
          ly := 3;
        end;
        for i := 0 to S.NameChoices.Count - 1 do
        begin
          if x + Length(S.NameChoices[i]) > w then break;
          if i = S.NameIdx then TermPut(x, ly, taHi, S.NameChoices[i])
          else TermPut(x, ly, taNormal, S.NameChoices[i]);
          Inc(x, Length(S.NameChoices[i]) + 2);
        end;
        if (not S.ChoiceIsName) and (S.NameIdx < S.ChoiceHelp.Count) then
          TermPut(1, 3, taNormal, S.ChoiceHelp[S.NameIdx]);
        if S.ChoiceIsName and S.Sheet.FindName(S.NameChoices[S.NameIdx], sel) then
        begin
          es := ColLetter(sel.C1) + IntToStr(sel.R1);
          if (sel.R1 <> sel.R2) or (sel.C1 <> sel.C2) then
            es := es + '..' + ColLetter(sel.C2) + IntToStr(sel.R2);
          TermPut(1, 3, taNormal, es);
        end;
      end;
    mPoint:
      begin
        if S.Typing then
          es := S.PointText + ' ' + S.Entry
        else
        begin
          sel := S.Selection;
          es := S.PointText + ' ' + ColLetter(sel.C1) + IntToStr(sel.R1);
          if (sel.R1 <> sel.R2) or (sel.C1 <> sel.C2) then
            es := es + '..' + ColLetter(sel.C2) + IntToStr(sel.R2);
        end;
        TermPut(1, 2, taNormal, es);
        if S.Typing then cx := Length(es) + 1;
      end;
  end;

  { the windows }
  if S.WinKind = 0 then
    DrawWindow(S, 0, S.LeftCol, S.TopRow, True)
  else
  begin
    if S.WinActive = 0 then
    begin
      DrawWindow(S, 0, S.LeftCol, S.TopRow, True);
      DrawWindow(S, 1, S.WinOther.Left, S.WinOther.Top, False);
    end
    else
    begin
      DrawWindow(S, 0, S.WinOther.Left, S.WinOther.Top, False);
      DrawWindow(S, 1, S.LeftCol, S.TopRow, True);
    end;
    if S.WinKind = 2 then
      for line := 4 to h - 1 do TermPut(S.WinSize + 1, line, taHi, ' ');
  end;

  { bottom line: clock, message, indicators }
  case S.Cfg.Clock of
    0: TermPut(1, h, taNormal, UpperCase(FormatDateTime('dd-mmm-yy hh:nn AM/PM', Now)));
    1: TermPut(1, h, taNormal, FormatSerial(DateToSerial(YearOf(Now), MonthOf(Now), DayOf(Now)), 4) +
                                '  ' + FormatDateTime('hh:nn', Now));
  end;
  if S.Msg <> '' then TermPut(23, h, taMsg, PadR(S.Msg, 55))
  else if (S.StepInfo <> '') and not (S.Mode in [mMenu, mNames]) then
    TermPut(1, 3, taMsg, PadR(S.StepInfo, w))          { line 3 is free: show the whole macro line }
  else if S.StepInfo <> '' then
  begin
    { the stepped line, windowed around the > marker so it clears the indicators }
    p := Pos('>', S.StepInfo);
    if p > 14 then stp := Copy(S.StepInfo, p - 13, MaxInt) else stp := S.StepInfo;
    TermPut(20, h, taMsg, PadR(stp, w - 46 - 20));
  end;
  if S.LearnOn then TermPut(w - 44, h, taNormal, 'LEARN');
  if S.StepOn then TermPut(w - 38, h, taNormal, 'STEP');
  if S.MacroActive then TermPut(w - 32, h, taNormal, 'CMD');
  if S.Calc.NeedsCalc then TermPut(w - 20, h, taNormal, 'CALC');
  if S.Calc.Circular then TermPut(w - 26, h, taNormal, 'CIRC');
  if S.HasUndo then TermPut(w - 14, h, taNormal, 'UNDO');
  if S.EndMode then TermPut(w - 5, h, taNormal, 'END');

  if cx > 0 then
  begin
    if cx > w then cx := w;
    TermCursor(cx, 2);
  end;
  TermRefresh;
end;

end.
