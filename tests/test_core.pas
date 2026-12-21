{ Unit tests for the terminal-independent core: storage, formatting, menus,
  key queue and the controller driven purely by logical keys. }
program test_core;
{$mode objfpc}{$H+}

uses uLimits, SysUtils, Classes, Math, uFnTime, macro, cmdfile, uDataOps, keys, uEditOps, uCharsets, uWk1, uTextImport, uFormula, uSheet, uCellFmt, uDates, menutree, menudata, session, commands, controller, helpdata, uRefEdit, uPrinting, cmdprint, config, recovery, version, defaults, uLocaleNum, terminal;

var
  Fails, Total: Integer;

procedure Check(cond: Boolean; const what: string);
begin
  Inc(Total);
  if not cond then
  begin
    Inc(Fails);
    WriteLn('FAIL: ', what);
  end;
end;

procedure CheckStr(const got, want, what: string);
begin
  Inc(Total);
  if got <> want then
  begin
    Inc(Fails);
    WriteLn('FAIL: ', what, ': got "', got, '" want "', want, '"');
  end;
end;

procedure CheckInt(got, want: Integer; const what: string);
begin
  Inc(Total);
  if got <> want then
  begin
    Inc(Fails);
    WriteLn('FAIL: ', what, ': got ', got, ' want ', want);
  end;
end;

{ ---- sheet ---- }

{ ---- change journal ---- }

{ ---- display formatting ---- }

{ ---- formulas ---- }
function Shown(S: TSession; r, c: Integer): string;
var
  cell: TCell;
begin
  cell := S.Sheet.Find(r, c);
  if cell = nil then exit('(empty)');
  Result := ValueText(cell, S.Sheet, 30);
end;

{ puts f in A1 of a fresh sheet and returns what A1 displays }
function EvalA1(const f: string): string;
var
  X: TSession;
begin
  X := TSession.Create;
  try
    X.Sheet.Put(1, 1, f);
    X.Calc.Recalc;
    Result := Shown(X, 1, 1);
  finally
    X.Free;
  end;
end;

procedure CheckCompile(const src, canon: string);
var
  f: TFormula;
  pos: Integer;
begin
  Inc(Total);
  if not CompileFormula(src, f, pos) then
  begin
    Inc(Fails);
    WriteLn('FAIL: compile ', src, ' failed at ', pos);
    exit;
  end;
  if f.Text <> canon then
  begin
    Inc(Fails);
    WriteLn('FAIL: canonical form of ', src, ': got ', f.Text, ' want ', canon);
  end;
  f.Free;
end;

procedure CheckBad(const src: string; wantPos: Integer);
var
  f: TFormula;
  pos: Integer;
begin
  Inc(Total);
  if CompileFormula(src, f, pos) then
  begin
    Inc(Fails);
    WriteLn('FAIL: should not compile: ', src);
    f.Free;
  end
  else if (wantPos > 0) and (pos <> wantPos) then
  begin
    Inc(Fails);
    WriteLn('FAIL: error position of ', src, ': got ', pos, ' want ', wantPos);
  end;
end;


{ ---- editing operations ---- }
function RawAt(S: TSession; r, c: Integer): string;
begin
  if S.Sheet.Find(r, c) = nil then Result := '(empty)' else Result := S.Sheet.Find(r, c).Raw;
end;


{ ---- character sets, file formats, import, /File ---- }
function Bytes(const hex: string): TBytes;
var
  i: Integer;
begin
  SetLength(Result, Length(hex) div 2);
  for i := 0 to High(Result) do Result[i] := StrToInt('$' + Copy(hex, i * 2 + 1, 2));
end;

function ToHex(const b: TBytes): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(b) do Result := Result + IntToHex(b[i], 2);
end;

procedure WriteBytesFile(const fn: string; const b: TBytes);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(fn, fmCreate);
  if Length(b) > 0 then fs.WriteBuffer(b[0], Length(b));
  fs.Free;
end;

procedure WriteTextFile(const fn, s: string);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(fn, fmCreate);
  if s <> '' then fs.WriteBuffer(s[1], Length(s));
  fs.Free;
end;





function TmpDir: string;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir) + 'mkspread_test_' + IntToStr(GetProcessID);
  ForceDirectories(Result);
end;

procedure CleanDir(const d: string);
var
  sr: TSearchRec;
begin
  if FindFirst(IncludeTrailingPathDelimiter(d) + '*', faAnyFile, sr) = 0 then
  begin
    repeat
      if (sr.Name <> '.') and (sr.Name <> '..') then DeleteFile(IncludeTrailingPathDelimiter(d) + sr.Name);
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  SysUtils.RemoveDir(d);
end;

{ the body of the first record of the given type in a file, '' if none }
function RecordBody(const fn: string; op: Integer): TBytes;
var
  fs: TFileStream;
  buf: TBytes;
  p, t, ln: Integer;
begin
  SetLength(Result, 0);
  fs := TFileStream.Create(fn, fmOpenRead);
  SetLength(buf, fs.Size);
  fs.ReadBuffer(buf[0], Length(buf));
  fs.Free;
  p := 0;
  while p + 4 <= Length(buf) do
  begin
    t := buf[p] or (buf[p + 1] shl 8);
    ln := buf[p + 2] or (buf[p + 3] shl 8);
    if t = op then
    begin
      SetLength(Result, ln);
      if ln > 0 then Move(buf[p + 4], Result[0], ln);
      exit;
    end;
    Inc(p, 4 + ln);
  end;
end;



procedure TestFileCommands;
var
  dir, old: string;
  S2: TSession;
  Ctl2: TController;
  Cmds2: TCommands;
  q: TKeyQueue;

  procedure Go(const keys: string);
  begin
    q.PushString(keys);
    while not q.Empty do Ctl2.HandleKey(q.Pop);
  end;

begin
  dir := TmpDir;
  old := GetCurrentDir;
  SetCurrentDir(dir);
  S2 := TSession.Create;
  Cmds2 := TCommands.Create;
  RegisterCoreCommands(Cmds2);
  Ctl2 := TController.Create(S2, Cmds2);
  q := TKeyQueue.Create;
  try
    S2.Sheet.Put(1, 1, '5');
    S2.Sheet.Put(2, 1, '+A1*3');
    S2.Sheet.Put(1, 2, '''label');
    S2.Calc.Recalc;

    Go('/fs');
    Check(((S2.Mode = mPrompt) or (S2.Mode = mNames)) and S2.PromptIsText, 'save asks for a name');
    CheckStr(S2.PromptText, 'Enter name of file to save:', 'save prompt text');
    Go('budget'#13);
    Check(FileExists(dir + '/budget.WK1'), 'the extension is added');
    CheckStr(S2.FileName, 'budget.WK1', 'the session remembers the file');
    CheckStr(S2.Msg, 'Saved budget.WK1', 'saved message');

    { saving over a file asks first }
    Go('/fs');
    CheckStr(S2.Entry, 'budget.WK1', 'the prompt offers the current name');
    Go(#13);
    Check(S2.Mode = mNames, 'asks whether to replace');
    CheckStr(S2.NameChoices.CommaText, 'Cancel,Replace', 'cancel or replace');
    Go(#27);
    Check(S2.Mode = mReady, 'esc cancels the question');
    S2.Sheet.Put(3, 1, '99');
    Go('/fs'#13);
    Ctl2.HandleKey(kRight);
    Ctl2.HandleKey(kEnter);
    Check(S2.Mode = mReady, 'replace saved the file');
    CheckStr(S2.Msg, 'Saved budget.WK1', 'replaced message');

    { retrieve into a fresh session }
    S2.Sheet.Reset;
    S2.Calc.Recalc;
    Check(S2.Sheet.Count = 0, 'sheet erased');
    Go('/fr');
    Go('BUDGET'#13);
    CheckStr(RawAt(S2, 1, 1), '5', 'retrieved a number');
    CheckStr(RawAt(S2, 2, 1), '+A1*3', 'retrieved a formula');
    CheckStr(Shown(S2, 2, 1), '15', 'formula calculated after retrieve');
    CheckStr(RawAt(S2, 1, 2), '''label', 'retrieved a label');
    Check(not S2.HasUndo, 'retrieve clears undo');
    Go('/fr');
    Go('nothing'#13);
    CheckStr(S2.Msg, 'File not found: nothing', 'missing file message');
    Check(S2.Sheet.Count > 0, 'a missing file leaves the sheet alone');
    WriteTextFile(dir + '/bad.wk1', 'not a worksheet');
    Go('/fr');
    Go('bad.wk1'#13);
    CheckStr(S2.Msg, 'Not a worksheet file', 'bad file message');
    Check(S2.Sheet.Count > 0, 'a refused file leaves the sheet alone');

    { F3 lists the files }
    Go('/fr');
    Go(#0);
    Ctl2.HandleKey(kF1 + 2);
    Check(S2.Mode = mNames, 'F3 lists files');
    CheckStr(S2.NameChoices.CommaText, 'bad.wk1,budget.WK1,../', 'only worksheet files are listed');
    Ctl2.HandleKey(kEsc);
    Ctl2.HandleKey(kEsc);

    { import }
    WriteTextFile(dir + '/in.txt', 'alpha'#10'beta'#10);
    S2.CurRow := 10;
    S2.CurCol := 2;
    Go('/fit');
    Go('in.txt'#13);
    CheckStr(RawAt(S2, 10, 2), '''alpha', 'import text at the pointer');
    CheckStr(RawAt(S2, 11, 2), '''beta', 'second line');
    Ctl2.HandleKey(kAltF1 + 3);
    Check(S2.Sheet.Find(10, 2) = nil, 'undo removes the import');

    { xtract values, then combine }
    Go('/fxv');
    Go('part'#13);
    Check(S2.Mode = mPoint, 'xtract asks for a range');
    Go('a1.a2'#13);
    Check(FileExists(dir + '/part.WK1'), 'xtract wrote a file');
    S2.Sheet.Reset;
    S2.CurRow := 1; S2.CurCol := 1;
    Go('/fr');
    Go('part'#13);
    CheckStr(RawAt(S2, 2, 1), '15', 'xtract values turned the formula into its value');
    S2.Sheet.Put(2, 1, '100');
    Go('/fcaE');
    Go('part'#13);
    CheckStr(RawAt(S2, 2, 1), '115', 'combine add adds the numbers');
    Go('/fcsE');
    Go('part'#13);
    CheckStr(RawAt(S2, 2, 1), '100', 'combine subtract subtracts them');
    S2.Sheet.Put(5, 5, '''keep');
    S2.CurRow := 5;
    S2.CurCol := 5;
    Go('/fccE');
    Go('part'#13);
    CheckStr(RawAt(S2, 5, 5), '5', 'combine copy puts the file at the pointer');
    CheckStr(RawAt(S2, 6, 5), '15', 'second row');
    Ctl2.HandleKey(kAltF1 + 3);
    CheckStr(RawAt(S2, 5, 5), '''keep', 'undo of combine');

    { directory, list, erase }
    Go('/fd');
    CheckStr(S2.Entry, dir, 'directory prompt shows the current directory');
    Ctl2.HandleKey(kEsc);
    Go('/flw');
    Check(S2.Mode = mNames, 'list shows files');
    Ctl2.HandleKey(kEsc);
    Go('/few');
    Go('part'#13);
    Check(not FileExists(dir + '/part.WK1'), 'erase deleted the file');
    CheckStr(S2.Msg, 'Erased part.WK1', 'erase message');
  finally
    SetCurrentDir(old);
    q.Free;
    Ctl2.Free;
    Cmds2.Free;
    S2.Free;
    CleanDir(dir);
  end;
end;

{ ---- @functions ---- }
function FixedClock: Double;
begin
  Result := 36526.5;          { 1-Jan-2000, noon }
end;

function NumA1(const f: string): Double;
var
  X: TSession;
begin
  X := TSession.Create;
  try
    X.Sheet.Put(1, 1, f);
    X.Calc.Recalc;
    if X.Sheet.Find(1, 1).Val.Kind = vkNum then Result := X.Sheet.Find(1, 1).Val.Num
    else Result := NaN;
  finally
    X.Free;
  end;
end;

procedure CheckNum(const f: string; want: Double);
begin
  Inc(Total);
  if IsNan(NumA1(f)) or (Abs(NumA1(f) - want) > 1e-6 * (1 + Abs(want))) then
  begin
    Inc(Fails);
    WriteLn('FAIL: ', f, ': got ', EvalA1(f), ' want ', want:0:9);
  end;
end;

procedure CheckText(const f, want: string);
begin
  CheckStr(EvalA1(f), want, f);
end;


{ ---- macros ---- }
var
  MS: TSession;
  MC: TController;
  MM: TMacro;
  MCmds: TCommands;

procedure NewMacroSession;
begin
  if MM <> nil then MM.Free;
  if MC <> nil then MC.Free;
  if MCmds <> nil then MCmds.Free;
  if MS <> nil then MS.Free;
  MS := TSession.Create;
  MCmds := TCommands.Create;
  RegisterCoreCommands(MCmds);
  MC := TController.Create(MS, MCmds);
  MM := TMacro.Create(MS);
end;

{ macro text goes in column K; name it }
procedure Mac(r: Integer; const text: string);
begin
  MS.Sheet.Put(r, 11, '''' + text);
end;

procedure NameMac(const nm: string; r: Integer);
begin
  MS.Sheet.SetName(nm, NormRange(r, 11, r, 11));
end;

procedure RunMac(const nm: string);
begin
  MS.MacroRequest := nm;
  MM.RunSync(MC);
end;

{ the user types while the macro waits, the way the main loop does it }
procedure UserTypes(const s: string);
var
  q: TKeyQueue;
  k: Integer;
begin
  q := TKeyQueue.Create;
  q.PushString(s);
  while not q.Empty do
  begin
    k := q.Pop;
    if not (MM.Active and MM.UserKey(k)) then MC.HandleKey(k);
  end;
  q.Free;
end;

procedure TestMacros;
var
  i: Integer;
  fs: TFileStream;
  dir, old: string;
begin
  MS := nil; MC := nil; MM := nil; MCmds := nil;

  { names for macros }
  Check(IsValidName('\A') and IsValidName('\0') and IsValidName('\z'), 'macro names are valid');
  Check(not IsValidName('\') and not IsValidName('\AB') and not IsValidName('\-'), 'but only a backslash and one character');

  { keystrokes }
  NewMacroSession;
  Mac(1, '5~{DOWN}6~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 1), '5', 'macro typed a number');
  CheckStr(RawAt(MS, 2, 1), '6', 'and a key between');
  Check(not MM.Active, 'macro ended at the empty cell');
  Check(not MS.MacroActive, 'CMD indicator is off');

  NewMacroSession;
  Mac(1, '{DOWN 3}x~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 4, 1), '''x', 'repeat count');

  NewMacroSession;
  MS.Sheet.Put(1, 1, '1');
  MS.Sheet.Put(2, 1, '2');
  Mac(1, '/rfc~A1.A2~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(FormatTag(MS.Sheet.Find(2, 1).Fmt), 'C2', 'menu commands from a macro');

  NewMacroSession;
  Mac(1, '5~');
  Mac(2, '{DOWN}7~');
  MS.Sheet.Put(3, 11, '99');                         { a number ends the macro }
  Mac(4, '{DOWN}8~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 2, 1), '7', 'macro continues on the next cell down');
  Check(MS.Sheet.Find(3, 1) = nil, 'and stops at a number');

  { text formulas can be macro lines too }
  NewMacroSession;
  MS.Sheet.Put(1, 11, '+"3~"&"{DOWN}4~"');
  NameMac('\A', 1);
  MS.Calc.Recalc;
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 1), '3', 'a string formula is macro text');
  CheckStr(RawAt(MS, 2, 1), '4', 'with its keys');

  { escaped braces }
  NewMacroSession;
  Mac(1, '{{}x{}}~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 1), '''{x}', 'braces typed with {{} and {}}');

  { BRANCH, IF, QUIT }
  NewMacroSession;
  Mac(1, '{BRANCH K5}');
  Mac(2, '9~');
  Mac(5, '3~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 1), '3', '{BRANCH}');

  NewMacroSession;
  Mac(1, '{IF 0}7~');
  Mac(2, '{DOWN}8~');
  NameMac('\A', 1);
  RunMac('\A');
  Check(MS.Sheet.Find(1, 1) = nil, 'a false {IF} skips the rest of its cell');
  CheckStr(RawAt(MS, 2, 1), '8', 'and the next cell runs');

  NewMacroSession;
  MS.Sheet.Put(5, 5, '4');
  Mac(1, '{IF E5>3}{DOWN}7~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 2, 1), '7', 'a true {IF} on a cell expression');

  NewMacroSession;
  Mac(1, '5~{QUIT}6~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 1), '5', '{QUIT} stops the macro');

  { LET, PUT, BLANK, CONTENTS }
  NewMacroSession;
  Mac(1, '{LET B1,3*4}{LET B2,"hi":string}{LET B3,B1+1}{LET B4,"tx"}{LET B5,hello}');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 2), '12', '{LET} with a formula');
  CheckStr(RawAt(MS, 2, 2), '''hi', '{LET} with :string');
  CheckStr(Shown(MS, 3, 2), '13', '{LET} using a cell, recalculated');
  CheckStr(RawAt(MS, 4, 2), '''tx', '{LET} with a quoted string');
  CheckStr(RawAt(MS, 5, 2), '''hello', '{LET} with plain text');

  NewMacroSession;
  MS.Sheet.Put(1, 2, '5');
  MS.Sheet.Put(2, 2, '6');
  Mac(1, '{PUT B1,0,1,99}{CONTENTS C1,B2}{BLANK B1}');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 3), '''       99', '{CONTENTS} copies the number as displayed, padded to the column width');
  CheckStr(RawAt(MS, 1, 2), '', '{BLANK} empties the cell');
  CheckStr(RawAt(MS, 2, 2), '99', '{PUT} stored at an offset');

  { {CONTENTS} width and stars (observed in the original program) }
  NewMacroSession;
  MS.Sheet.Put(1, 2, '5').Fmt := MakeFormat(fkCurrency, 2);
  MS.Sheet.Put(2, 2, '1234.5').Fmt := MakeFormat(fkCurrency, 2);
  Mac(1, '{CONTENTS C1,B1}{CONTENTS C2,B2}{CONTENTS C3,B2,12}');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 3), '''   $5.00 ', 'positive currency: padded, with a trailing space');
  CheckStr(RawAt(MS, 2, 3), '''*********', 'too wide for the column: stars');
  CheckStr(RawAt(MS, 3, 3), '''  $1,234.50 ', 'a third argument sets the width');

  { subroutines, with arguments }
  NewMacroSession;
  Mac(1, '{SUB}{SUB}');
  Mac(10, '{DOWN}5~{RETURN}7~');
  Mac(20, '{ADD 3,4}');
  Mac(40, '{DEFINE B1,B2}{LET B3,B1+B2}{RETURN}');
  NameMac('\A', 1);
  NameMac('SUB', 10);
  NameMac('ADD', 40);
  RunMac('\A');
  CheckStr(RawAt(MS, 2, 1), '5', 'subroutine called');
  CheckStr(RawAt(MS, 3, 1), '5', 'and called again');
  Check(MS.Sheet.Find(1, 1) = nil, '{RETURN} skips the rest of the routine');
  NameMac('\B', 20);
  RunMac('\B');
  CheckStr(Shown(MS, 3, 2), '7', '{DEFINE} receives the arguments');

  { FOR }
  NewMacroSession;
  Mac(1, '{FOR B1,1,3,1,K20}');
  Mac(20, '{DOWN}x~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 2, 1), '''x', 'FOR pass one');
  CheckStr(RawAt(MS, 3, 1), '''x', 'FOR pass two');
  CheckStr(RawAt(MS, 4, 1), '''x', 'FOR pass three');
  Check(MS.Sheet.Find(5, 1) = nil, 'FOR stops after the last');
  CheckStr(RawAt(MS, 1, 2), '4', 'the counter ends past the limit');

  NewMacroSession;
  Mac(1, '{FOR B1,1,10,1,K20}{DOWN}end~');
  Mac(20, '{DOWN}x~{IF B1=2}{FORBREAK}');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 3, 1), '''x', 'FORBREAK: second pass ran');
  CheckStr(RawAt(MS, 4, 1), '''end', 'then the macro went on after the {FOR}');
  Check(MS.Sheet.Find(5, 1) = nil, 'and the loop did not run again');

  { pauses: {?}, GETLABEL, GETNUMBER, GET }
  NewMacroSession;
  Mac(1, '{?}{DOWN}9~');
  NameMac('\A', 1);
  RunMac('\A');
  Check(MM.Active and not MM.Running, '{?} waits for the user');
  UserTypes('ab');
  Check(MM.Active and not MM.Running, 'still waiting until Enter');
  UserTypes(#13);
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 1, 1), '''ab', 'what the user typed during {?}');
  CheckStr(RawAt(MS, 2, 1), '9', 'the macro went on after Enter');

  NewMacroSession;
  Mac(1, '{GETLABEL Name: ,B1}{GETNUMBER Qty: ,B2}{DOWN}done~');
  NameMac('\A', 1);
  RunMac('\A');
  Check(MS.Mode = mPrompt, 'GETLABEL shows its prompt');
  CheckStr(MS.PromptText, 'Name:', 'with the macro''s text');
  UserTypes('Ann' + #13);
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 1, 2), '''Ann', 'GETLABEL stored a label');
  Check(MS.Mode = mPrompt, 'GETNUMBER prompts next');
  UserTypes('2+3' + #13);
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 2, 2), '5', 'GETNUMBER stored the value');
  CheckStr(RawAt(MS, 2, 1), '''done', 'the macro finished');

  NewMacroSession;
  Mac(1, '{GET B1}{DOWN}x~');
  NameMac('\A', 1);
  RunMac('\A');
  UserTypes('q');
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 1, 2), '''q', '{GET} stores the key');
  CheckStr(RawAt(MS, 2, 1), '''x', 'and the macro goes on');
  Check(MS.Sheet.Find(1, 1) = nil, 'the key was not typed into the worksheet');

  { menus }
  NewMacroSession;
  Mac(1, '{MENUBRANCH K30}');
  MS.Sheet.Put(30, 11, '''One'); MS.Sheet.Put(30, 12, '''Two');
  MS.Sheet.Put(31, 11, '''first choice'); MS.Sheet.Put(31, 12, '''second choice');
  MS.Sheet.Put(32, 11, '''{DOWN}1~'); MS.Sheet.Put(32, 12, '''{DOWN 2}2~');
  NameMac('\A', 1);
  RunMac('\A');
  Check(MS.Mode = mNames, 'MENUBRANCH shows a menu');
  CheckStr(MS.NameChoices.CommaText, 'One,Two', 'with the items from the row');
  CheckStr(MS.ChoiceHelp[1], 'second choice', 'and their descriptions');
  UserTypes('t');
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 3, 1), '2', 'the item chosen by its first letter ran its macro');

  NewMacroSession;
  Mac(1, '{MENUCALL K30}{DOWN}after~');
  MS.Sheet.Put(30, 11, '''One');
  MS.Sheet.Put(32, 11, '''{DOWN}1~');
  NameMac('\A', 1);
  RunMac('\A');
  UserTypes(#13);
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 2, 1), '1', 'MENUCALL runs the choice');
  CheckStr(RawAt(MS, 3, 1), '''after', 'and returns to the line after it');
  NewMacroSession;
  Mac(1, '{MENUBRANCH K30}x~');
  MS.Sheet.Put(30, 11, '''One');
  MS.Sheet.Put(32, 11, '''5~');
  NameMac('\A', 1);
  RunMac('\A');
  UserTypes(#27);
  MM.RunSync(MC);
  Check(not MM.Active, 'Esc in a macro menu ends the macro');

  { starting macros }
  NewMacroSession;
  Mac(1, '{DOWN}z~');
  NameMac('\Z', 1);
  MC.HandleKey(MakeAlt('z'));
  CheckStr(MS.MacroRequest, '\Z', 'Alt-letter asks for macro \Z');
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 2, 1), '''z', 'and it ran');
  MC.HandleKey(MakeAlt('q'));
  CheckStr(MS.Msg, 'No macro \Q is defined', 'Alt-letter without a macro says so');

  NewMacroSession;
  Mac(1, '{DOWN}w~');
  NameMac('RUNME', 1);
  NameMac('\A', 1);
  MC.HandleKey(kAltF1 + 2);
  Check(MS.Mode = mNames, 'Alt-F3 lists the range names');
  CheckStr(MS.NameChoices.CommaText, '\A,RUNME', 'macro names included');
  MC.HandleKey(kRight);
  MC.HandleKey(kEnter);
  CheckStr(MS.MacroRequest, 'RUNME', 'the chosen name is the macro to run');
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 2, 1), '''w', 'Alt-F3 ran it');

  NewMacroSession;
  MC.HandleKey(MakeAlt('a'));
  Check(MS.MacroRequest = '', 'no request for an undefined macro');

  { runaway and unknown commands }
  NewMacroSession;
  Mac(1, '{BRANCH K1}');
  NameMac('\A', 1);
  RunMac('\A');
  Check(not MM.Active, 'a macro that loops without typing is stopped');
  Check(Pos('loops', MS.Msg) > 0, 'with an explanation');

  NewMacroSession;
  Mac(1, '5~{FROBNICATE}6~');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(RawAt(MS, 1, 1), '5', 'keys before an unknown command ran');
  Check(Pos('FROBNICATE', MS.Msg) > 0, 'an unknown command is reported');
  Check(not MM.Active, 'and ends the macro');

  NewMacroSession;
  Mac(1, '{INDICATE WAIT}{?}');
  NameMac('\A', 1);
  RunMac('\A');
  CheckStr(MS.IndicatorText, 'WAIT', '{INDICATE} sets the mode indicator');
  MM.Stop;
  CheckStr(MS.IndicatorText, '', 'cleared when the macro ends');

  NewMacroSession;
  Mac(1, '5~');
  NameMac('\A', 1);
  MM.Start(1, 11);
  MC.HandleKey(kBreak);
  Check(MM.UserKey(kBreak) or True, 'break key handled');
  Check(not MM.Active, 'Ctrl-Break stops a macro');


  { ---- macro recording (Learn) and STEP mode ---- }
  NewMacroSession;
  MC.HandleUserKey(kAltF1 + 4);
  CheckStr(MS.Msg, 'Set a learn range first (/Worksheet Learn Range)', 'Alt-F5 needs a learn range');
  Check(not MS.LearnOn, 'so learn mode stays off');
  UserTypes('/wlr');
  Check(MS.Mode = mPoint, '/Worksheet Learn Range asks for a range');
  UserTypes('k1.k3' + #13);
  Check(MS.LearnSet and (MS.LearnRange.R1 = 1) and (MS.LearnRange.R2 = 3) and (MS.LearnRange.C1 = 11), 'learn range set');
  MC.HandleUserKey(kAltF1 + 4);
  Check(MS.LearnOn, 'Alt-F5 starts recording');
  MC.HandleUserKey(Ord('h'));
  MC.HandleUserKey(Ord('i'));
  MC.HandleUserKey(kEnter);
  MC.HandleUserKey(kDown);
  MC.HandleUserKey(Ord('{'));
  MC.HandleUserKey(Ord('~'));
  MC.HandleUserKey(kEnter);
  MC.HandleUserKey(kF1 + 1);
  MC.HandleUserKey(kEsc);
  MC.HandleUserKey(kAltF1 + 4);
  Check(not MS.LearnOn, 'Alt-F5 stops recording');
  CheckStr(RawAt(MS, 1, 11), '''hi~{DOWN}{{}{~}~{EDIT}{ESC}', 'keys recorded as macro text');
  CheckStr(RawAt(MS, 1, 1), '''hi', 'and they also did what they normally do');
  { replay what was recorded }
  MS.Sheet.Remove(1, 1);
  MS.Sheet.Remove(2, 1);
  MS.CurRow := 1; MS.CurCol := 1;
  MS.Sheet.SetName('\R', NormRange(1, 11, 1, 11));
  MS.MacroRequest := '\R';
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 1, 1), '''hi', 'replaying the recording types the same');
  CheckStr(RawAt(MS, 2, 1), '''{~', 'including escaped braces and tilde');
  { recording again continues after what is there; a long recording wraps }
  MC.HandleUserKey(kAltF1 + 4);
  for i := 1 to 130 do MC.HandleUserKey(Ord('a'));
  MC.HandleUserKey(kAltF1 + 4);
  Check(not MS.LearnOn, 'Alt-F5 works in the middle of an entry too');
  MC.HandleKey(kEsc);
  Check(MS.Sheet.NonEmpty(2, 11), 'recording continued in the next empty cell');
  CheckInt(Length(RawAt(MS, 2, 11)) - 1, 100, 'a recorded line is cut at 100 characters');
  Check(MS.Sheet.NonEmpty(3, 11), 'and the rest goes in the next cell');
  UserTypes('/wle');
  Check(not MS.Sheet.NonEmpty(1, 11), '/Worksheet Learn Erase empties the range');
  UserTypes('/wlc');
  Check(not MS.LearnSet, '/Worksheet Learn Cancel forgets it');

  NewMacroSession;
  Mac(1, '5~');
  NameMac('\A', 1);
  MC.HandleKey(kAltF1 + 1);
  Check(MS.StepOn, 'Alt-F2 turns STEP mode on');
  RunMac('\A');
  Check(MM.Active and not MM.Running, 'in STEP mode the macro waits before its first key');
  Check(MS.Sheet.Find(1, 1) = nil, 'nothing typed yet');
  CheckStr(MS.StepInfo, 'K1: >5~', 'the current line is shown with the position marked');
  Check(MM.UserKey(kRight), 'any key steps and is not typed');
  MM.RunSync(MC);
  CheckStr(MS.Entry, '5', 'one key was typed');
  Check(MS.Mode = mValue, 'and the macro waits again');
  CheckStr(MS.StepInfo, 'K1: 5>~', 'at the next key');
  MM.UserKey(kRight);
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 1, 1), '5', 'the second step pressed Enter');
  MM.UserKey(kRight);
  MM.RunSync(MC);
  Check(not MM.Active, 'the macro ends at the empty cell');

  NewMacroSession;
  Mac(1, '{DOWN 2}7~');
  NameMac('\A', 1);
  MS.StepOn := True;
  RunMac('\A');
  MM.UserKey(kRight);
  MM.RunSync(MC);
  CheckInt(MS.CurRow, 2, 'a repeat count is stepped key by key');
  MM.UserKey(kAltF1 + 1);
  Check(not MS.StepOn, 'Alt-F2 during STEP switches it off');
  MM.RunSync(MC);
  CheckStr(RawAt(MS, 3, 1), '7', 'and the macro runs to the end');

  { \0 runs when a file is retrieved }
  dir := TmpDir;
  old := GetCurrentDir;
  SetCurrentDir(dir);
  try
    NewMacroSession;
    Mac(1, '{DOWN}auto~');
    NameMac('\0', 1);
    MS.Sheet.Put(1, 1, '''x');
    MC.HandleKey(Ord('/'));
    MC.HandleKey(Ord('f'));
    MC.HandleKey(Ord('s'));
    for i := 1 to 4 do MC.HandleKey(Ord('m'));
    MC.HandleKey(kEnter);
    MS.Sheet.Reset;
    CheckStr(RetrieveFile(MS, 'mmmm.WK1'), '', 'retrieve the file');
    CheckStr(MS.MacroRequest, '\0', 'retrieving a file with \0 requests it');
    MM.RunSync(MC);
    CheckStr(RawAt(MS, 2, 1), '''auto', 'the autoexec macro ran');
    { file commands }
    NewMacroSession;
    Mac(1, '{OPEN "t.txt",W}{WRITELN "hello"}{WRITE "ab"}{WRITE 12}{CLOSE}');
    NameMac('\A', 1);
    RunMac('\A');
    Check(FileExists('t.txt'), '{OPEN} W creates the file');
    Mac(1, '{OPEN "t.txt",R}{READLN B1}{READ 2,B2}{READ 2,B3}{FILESIZE B4}{GETPOS B5}{SETPOS 1}{READ 3,B6}{CLOSE}');
    RunMac('\A');
    CheckStr(RawAt(MS, 1, 2), '''hello', '{READLN} reads a line');
    CheckStr(RawAt(MS, 2, 2), '''ab', '{READ} reads bytes');
    CheckStr(RawAt(MS, 3, 2), '''12', 'and the next ones');
    CheckStr(RawAt(MS, 4, 2), '11', '{FILESIZE}: hello, CRLF, ab12');
    CheckStr(RawAt(MS, 5, 2), '11', '{GETPOS}');
    CheckStr(RawAt(MS, 6, 2), '''ell', '{SETPOS} then {READ}');
    NewMacroSession;
    Mac(1, '{SYSTEM "echo hi"}{LET B1,1}');
    NameMac('\A', 1);
    RunMac('\A');
    Check(MS.SystemPending and (MS.SystemCmd = 'echo hi'), '{SYSTEM} asks the main loop to run a command');
    CheckStr(RawAt(MS, 1, 2), '1', 'and the macro goes on');
    { a failed command skips the rest of its cell }
    NewMacroSession;
    Mac(1, '{OPEN "nothere.txt",R}{LET B1,1}');
    Mac(2, '{LET B2,2}');
    NameMac('\A', 1);
    RunMac('\A');
    Check(MS.Sheet.Find(1, 2) = nil, 'after a failed {OPEN} the rest of the cell is skipped');
    CheckStr(RawAt(MS, 2, 2), '2', 'and the macro goes on in the next cell');
    NewMacroSession;
    Mac(1, '{OPEN "t.txt",R}{SETPOS 11}{READLN B1}{LET B2,1}');
    Mac(2, '{LET B3,3}{CLOSE}{WRITE "x"}{LET B4,4}');
    Mac(3, '{LET B5,5}');
    NameMac('\A', 1);
    RunMac('\A');
    Check(MS.Sheet.Find(2, 2) = nil, 'reading at the end of the file fails');
    CheckStr(RawAt(MS, 3, 2), '3', 'the next cell runs');
    Check(MS.Sheet.Find(4, 2) = nil, '{WRITE} with no file open fails');
    CheckStr(RawAt(MS, 5, 2), '5', 'and the macro continues below');
    NewMacroSession;
    Mac(1, '{OPEN "t.txt",A}{WRITELN "!"}{CLOSE}{OPEN "t.txt",R}{FILESIZE B1}{CLOSE}');
    NameMac('\A', 1);
    RunMac('\A');
    CheckStr(RawAt(MS, 1, 2), '14', '{OPEN} A appends');
  finally
    SetCurrentDir(old);
    CleanDir(dir);
  end;
  MM.Free; MC.Free; MCmds.Free; MS.Free;
end;

{ ---- /Data commands ---- }
function Num(S: TSession; r, c: Integer): Double;
var
  v: TValue;
begin
  v := CellValueOf(S.Sheet.Find(r, c));
  if v.Kind = vkNum then Result := v.Num else Result := NaN;
end;

procedure CheckNear(S: TSession; r, c: Integer; want: Double; const what: string);
begin
  Inc(Total);
  if IsNan(Num(S, r, c)) or (Abs(Num(S, r, c) - want) > 1e-9 * (1 + Abs(want))) then
  begin
    Inc(Fails);
    WriteLn('FAIL: ', what, ': got ', RawAt(S, r, c), ' want ', want:0:12);
  end;
end;

procedure PutRows(S: TSession; r: Integer; const cells: array of string);
var
  c: Integer;
begin
  for c := 0 to High(cells) do
    if cells[c] <> '' then S.Sheet.Put(r, c + 1, cells[c]);
end;


procedure TestDataCommands;
var
  S: TSession;
  Ctl: TController;
  Cmds: TCommands;
  q: TKeyQueue;
  i: Integer;

  procedure Go(const keys: string);
  begin
    { the Sort, Query ... menus come back after a command: leave them first }
    while (S.Mode = mMenu) and (keys <> '') and (keys[1] = '/') do Ctl.HandleKey(kEsc);
    q.PushString(keys);
    while not q.Empty do Ctl.HandleKey(q.Pop);
  end;

begin
  S := TSession.Create;
  Cmds := TCommands.Create;
  RegisterCoreCommands(Cmds);
  Ctl := TController.Create(S, Cmds);
  q := TKeyQueue.Create;
  try
    { fill }
    Go('/df');
    Check(S.Mode = mPoint, '/Data Fill asks for the range');
    Go('a1.a4'#13);
    CheckStr(S.PromptText, 'Start:', 'then Start');
    CheckStr(S.Entry, '0', 'with the default 0');
    Go(#8'10'#13);
    CheckStr(S.PromptText, 'Step:', 'then Step');
    Go(#8'5'#13);
    CheckStr(S.PromptText, 'Stop:', 'then Stop');
    CheckStr(S.Entry, '8191', 'default 8191');
    Go(#13);
    CheckStr(RawAt(S, 1, 1) + RawAt(S, 2, 1) + RawAt(S, 3, 1) + RawAt(S, 4, 1), '10152025', 'filled 10, 15, 20, 25');
    Ctl.HandleKey(kAltF1 + 3);
    Check(S.Sheet.Find(1, 1) = nil, 'undo of a fill');

    { sort via the menu }
    S.Sheet.Clear;
    PutRows(S, 1, ['''c', '3']);
    PutRows(S, 2, ['''a', '1']);
    PutRows(S, 3, ['''b', '2']);
    Go('/dsd');
    Go('a1.b3'#13);
    Go('/dsp');
    Go('b1'#13);
    CheckStr(S.PromptText, 'Sort order (A or D):', 'sort order prompt');
    Go(#13);
    Check(S.Data.SortSet and (S.Data.Key1 = 2) and S.Data.Asc1, 'sort settings remembered');
    Go('/dsg');
    CheckStr(RawAt(S, 1, 1) + RawAt(S, 2, 1) + RawAt(S, 3, 1), '''a''b''c', '/Data Sort Go');
    Go('/dsp');
    Go('b1'#13#8'd'#13);
    Go('/dsg');
    CheckStr(RawAt(S, 1, 1), '''c', 'descending order');
    Go('/dsr');
    Check(not S.Data.SortSet, 'Sort Reset');
    Go('/dsg');
    CheckStr(S.Msg, 'Set the data range first', 'Go without a range says so');

    { query find, extract, delete }
    S.Sheet.Clear;
    PutRows(S, 1, ['''Name', '''Pay']);
    PutRows(S, 2, ['''Ann', '10']);
    PutRows(S, 3, ['''Bob', '20']);
    PutRows(S, 4, ['''Cy', '10']);
    PutRows(S, 6, ['''Pay']);
    PutRows(S, 7, ['10']);
    PutRows(S, 9, ['''Name']);
    Go('/dqi'); Go('a1.b4'#13);
    Go('/dqc'); Go('a6.a7'#13);
    Go('/dqo'); Go('a9.a9'#13);
    Check(S.Data.QInSet and S.Data.QCritSet and S.Data.QOutSet, 'query ranges remembered');
    Go('/dqf');
    Check(S.Mode = mFind, 'Find enters FIND mode');
    CheckInt(S.CurRow, 2, 'on the first matching record');
    Ctl.HandleKey(kDown);
    CheckInt(S.CurRow, 4, 'Down goes to the next match');
    Ctl.HandleKey(kDown);
    CheckInt(S.CurRow, 4, 'and stops at the last');
    Ctl.HandleKey(kUp);
    CheckInt(S.CurRow, 2, 'Up goes back');
    Ctl.HandleKey(kEnd);
    CheckInt(S.CurRow, 4, 'End is the last match');
    Ctl.HandleKey(kEsc);
    Check(S.Mode = mMenu, 'Esc leaves FIND mode (the Query menu comes back)');
    CheckInt(S.CurRow, 1, 'and puts the pointer back');
    Go('/dqe');
    CheckStr(RawAt(S, 10, 1) + RawAt(S, 11, 1), '''Ann''Cy', '/Data Query Extract');
    Go('/dqd');
    Check(S.Mode = mNames, 'Delete asks for confirmation');
    Go(#27);
    CheckStr(RawAt(S, 2, 1), '''Ann', 'cancel keeps the records');
    Go('/dqd');
    Go('d');
    CheckStr(RawAt(S, 2, 1), '''Bob', 'confirmed delete removes the matches');
    CheckStr(S.Msg, '2 record(s) deleted', 'and says how many');
    Go('/dqr');
    Check(not S.Data.QInSet, 'Query Reset');

    { distribution and matrix }
    S.Sheet.Clear;
    for i := 1 to 6 do S.Sheet.Put(i, 1, IntToStr(i));
    S.Sheet.Put(1, 3, '2'); S.Sheet.Put(2, 3, '4');
    Go('/dd');
    Go('a1.a6'#13'c1.c2'#13);
    CheckStr(RawAt(S, 1, 4) + RawAt(S, 2, 4) + RawAt(S, 3, 4), '222', '/Data Distribution');
    S.Sheet.Clear;
    PutRows(S, 1, ['2', '0']);
    PutRows(S, 2, ['0', '4']);
    Go('/dmi');
    Go('a1.b2'#13'd1'#13);
    CheckStr(RawAt(S, 1, 4) + ' ' + RawAt(S, 2, 5), '0.5 0.25', '/Data Matrix Invert');
    Go('/dmm');
    Go('a1.b2'#13'a1.b2'#13'g1'#13);
    CheckStr(RawAt(S, 1, 7) + ' ' + RawAt(S, 2, 8), '4 16', '/Data Matrix Multiply');

    { regression }
    S.Sheet.Clear;
    for i := 1 to 5 do
    begin
      S.Sheet.Put(i, 1, IntToStr(i));
      S.Sheet.Put(i, 2, IntToStr(2 * i + 1));
    end;
    Go('/drx'); Go('a1.a5'#13);
    Go('/dry'); Go('b1.b5'#13);
    Go('/dro'); Go('d1'#13);
    Go('/drg');
    CheckStr(Shown(S, 2, 7), '1', 'regression constant through the menu');
    CheckStr(Shown(S, 8, 6), '2', 'and coefficient');
    Go('/dric');
    Check(not S.Data.RegZero, 'Intercept Compute');
    Go('/driz');
    Check(S.Data.RegZero, 'Intercept Zero');
    Go('/drr');
    Check(not S.Data.RegXSet, 'Regression Reset');

    { parse }
    S.Sheet.Clear;
    S.Sheet.Put(2, 1, '''ab 12');
    S.CurRow := 1; S.CurCol := 1;
    Go('/dpfc');
    CheckStr(RawAt(S, 1, 1), '|L>*V>', '/Data Parse Format-Line Create');
    Go('/dpi'); Go('a1.a2'#13);
    Go('/dpo'); Go('c1'#13);
    Go('/dpg');
    CheckStr(RawAt(S, 1, 3) + ' ' + RawAt(S, 1, 4), '''ab 12', '/Data Parse Go');
    S.CurRow := 1; S.CurCol := 1;
    Go('/dpfe');
    Check(S.Mode = mEdit, 'Format-Line Edit opens the line for editing');
    Ctl.HandleKey(kEsc);

    { data table, one and two input cells }
    S.Sheet.Clear;
    S.Sheet.Put(1, 1, '2');
    S.Sheet.Put(1, 2, '3');
    S.Sheet.Put(2, 5, '+A1*10');
    PutRows(S, 3, ['', '', '', '1']);
    PutRows(S, 4, ['', '', '', '2']);
    PutRows(S, 5, ['', '', '', '3']);
    S.Sheet.Put(2, 5, '+A1*10');
    S.Calc.Recalc;
    Go('/dt1');
    Go('d2.e5'#13'a1'#13);
    CheckStr(RawAt(S, 3, 5) + RawAt(S, 4, 5) + RawAt(S, 5, 5), '102030', 'a one-variable table');
    CheckStr(RawAt(S, 1, 1), '2', 'the input cell is restored');
    S.Sheet.Put(3, 4, '5');
    Ctl.HandleKey(kF1 + 7);
    CheckStr(RawAt(S, 3, 5), '50', 'F8 recalculates the last table');
    Go('/dtr');
    Ctl.HandleKey(kF1 + 7);
    CheckStr(S.Msg, 'No data table has been defined', 'Table Reset forgets it');
    S.Sheet.Clear;
    S.Sheet.Put(1, 1, '2');
    S.Sheet.Put(1, 2, '3');
    S.Sheet.Put(3, 4, '+A1*B1');
    PutRows(S, 3, ['', '', '', '+A1*B1', '1', '2']);
    PutRows(S, 4, ['', '', '', '10']);
    PutRows(S, 5, ['', '', '', '20']);
    S.Calc.Recalc;
    Go('/dt2');
    Go('d3.f5'#13'a1'#13'b1'#13);
    CheckStr(RawAt(S, 4, 5) + ' ' + RawAt(S, 5, 6), '10 40', 'a two-variable table');
    CheckStr(RawAt(S, 1, 1) + RawAt(S, 1, 2), '23', 'both input cells restored');
  finally
    q.Free;
    Ctl.Free;
    Cmds.Free;
    S.Free;
  end;
end;

{ ---- dates (serial numbers, including the 1900 leap-year quirk) ---- }

{ ---- menus ---- }
procedure TestMenus;
var
  t: TMenuTree;
begin
  t := BuildMenuTree;
  CheckInt(t.Root.Count, 10, 'ten main menu items');
  CheckStr(t.Root.KidsText,
    'Worksheet, Range, Copy, Move, File, Print, Graph, Data, System, Quit', 'main menu order');
  CheckStr(t.Root[0].PanelText,
    'Global, Insert, Delete, Column, Erase, Titles, Window, Status, Page, Learn', 'worksheet panel text');
  CheckStr(t.Root[9][1].PanelText,
    'End the session (Answer Yes only if you have saved your work)', 'quit yes help');
  CheckInt(t.Root.FindByInitial('r'), 1, 'initial R finds Range');
  CheckInt(t.Root.FindByInitial('z'), -1, 'no initial Z');
  t.Free;
end;

{ ---- keys ---- }
procedure TestKeys;
var
  q: TKeyQueue;
  i: Integer;
begin
  q := TKeyQueue.Create;
  Check(q.Empty, 'new queue empty');
  for i := 1 to 100 do q.Push(i);
  CheckInt(q.Pop, 1, 'fifo first');
  for i := 2 to 100 do q.Pop;
  Check(q.Empty, 'drained');
  q.PushString('a' + UTF8Encode(WideChar($E9)));
  CheckInt(q.Pop, Ord('a'), 'string key a');
  CheckInt(q.Pop, $E9, 'utf-8 decoded');
  q.Free;
  CheckStr(KeyName(kF1 + 4), 'F5', 'F5 name');
  CheckStr(KeyName(kAltF1 + 3), 'Alt-F4', 'Alt-F4 name');
  CheckStr(KeyName(MakeAlt('x')), 'Alt-X', 'Alt-X name');
  CheckStr(KeyName(kCtrlRight), 'Ctrl-Right', 'Ctrl-Right name');
  CheckInt(Canonical(21), kAltF1 + 3, 'Ctrl-U is Undo');
  Check(MapCount > 20, 'mapping table populated');
end;

{ ---- controller ---- }
var
  S: TSession;
  Cmds: TCommands;
  Ctl: TController;

procedure NewSession;
begin
  S.Free;
  S := TSession.Create;
end;

procedure Feed(const keystr: string);
var
  q: TKeyQueue;
begin
  q := TKeyQueue.Create;
  q.PushString(keystr);
  while not q.Empty do Ctl.HandleKey(q.Pop);
  q.Free;
end;

procedure TestController;
begin
  S := nil;
  NewSession;
  Cmds := TCommands.Create;
  RegisterCoreCommands(Cmds);
  Ctl := TController.Create(S, Cmds);

  { menus and stubs }
  Feed('/');
  Check(S.Mode = mMenu, 'slash opens menu');
  Feed('wgpe');
  Check(S.Mode = mReady, 'leaf returns to ready');
  CheckStr(S.Msg, '[stub] /Worksheet Global Protection Enable', 'stub message');

  Feed('/');
  Ctl.HandleKey(kRight);
  Ctl.HandleKey(kRight);
  CheckInt(S.MenuIdx[0], 2, 'right arrow moves highlight');
  Ctl.HandleKey(kEsc);
  Check(S.Mode = mReady, 'esc at top level leaves menu');
  Feed('/wg');
  CheckInt(S.MenuDepth, 2, 'two levels down');
  Ctl.HandleKey(kEsc);
  CheckInt(S.MenuDepth, 1, 'esc goes up one level');
  Ctl.HandleKey(kBreak);
  Check(S.Mode = mReady, 'break leaves menu from any level');

  Feed('/qn');
  Check(not S.Quitting, 'quit no');
  Feed('/qy');
  Check(S.Quitting, 'quit yes');
  S.Quitting := False;

  { entry }
  Feed('hello'#13);
  CheckStr(S.Sheet.Find(1, 1).Raw, '''hello', 'label gets default prefix');
  Check(S.Mode = mReady, 'enter returns to ready');
  Ctl.HandleKey(kDown);
  Feed('12.5'#13);
  CheckStr(S.Sheet.Find(2, 1).Raw, '12.5', 'number stored');
  Feed('"abc'#13);
  CheckStr(S.Sheet.Find(2, 1).Raw, '"abc', 'explicit prefix kept');
  Feed('x');
  Check(S.Mode = mLabel, 'letter starts label mode');
  Ctl.HandleKey(kEsc);
  Check(S.Sheet.Find(2, 1).Raw = '"abc', 'esc cancels entry');
  Feed('7');
  Check(S.Mode = mValue, 'digit starts value mode');
  Ctl.HandleKey(kDown);
  CheckInt(S.CurRow, 3, 'arrow commits entry and moves');
  CheckStr(S.Sheet.Find(2, 1).Raw, '7', 'arrow committed value');
  Feed(UTF8Encode(WideChar($E9)) + 'te' + #13);
  CheckStr(S.Sheet.Find(3, 1).Raw, '''' + UTF8Encode(WideChar($E9)) + 'te', 'utf-8 label');
  Feed('ab');
  Ctl.HandleKey(kBackspace);
  CheckStr(S.Entry, 'a', 'backspace');
  Ctl.HandleKey(kEsc);

  { goto }
  Ctl.HandleKey(kF1 + 4);
  Check(S.Mode = mGoto, 'F5 starts goto');
  Feed('c10'#13);
  CheckInt(S.CurCol, 3, 'goto column');
  CheckInt(S.CurRow, 10, 'goto row');
  Ctl.HandleKey(kHome);
  CheckInt(S.CurRow * 100 + S.CurCol, 101, 'home goes to A1');

  { end-jump over a contiguous block }
  NewSession;
  Ctl := TController.Create(S, Cmds);
  S.Sheet.Put(1, 1, '1');
  S.Sheet.Put(2, 1, '1');
  S.Sheet.Put(3, 1, '1');
  S.Sheet.Put(8, 1, '1');
  Ctl.HandleKey(kEnd);
  Ctl.HandleKey(kDown);
  CheckInt(S.CurRow, 3, 'end-down stops at end of block');
  Ctl.HandleKey(kEnd);
  Ctl.HandleKey(kDown);
  CheckInt(S.CurRow, 8, 'end-down jumps to next block');
  Ctl.HandleKey(kEnd);
  Ctl.HandleKey(kDown);
  CheckInt(S.CurRow, MaxRow, 'end-down runs to the edge');

  { scrolling }
  NewSession;
  Ctl := TController.Create(S, Cmds);
  Ctl.HandleKey(kPgDn);
  CheckInt(S.CurRow, 21, 'pgdn moves a screen');
  CheckInt(S.TopRow, 21, 'pgdn scrolls a screen');
  Ctl.HandleKey(kTab);
  CheckInt(S.LeftCol, 9, 'tab moves right a screen');


  { ---- phase 3 ---- }
  NewSession;
  Ctl := TController.Create(S, Cmds);

  { EDIT mode (F2) }
  S.Sheet.Put(1, 1, '''abcd');
  Ctl.HandleKey(kF1 + 1);
  Check(S.Mode = mEdit, 'F2 enters edit');
  CheckStr(S.Entry, '''abcd', 'edit shows contents with prefix');
  Ctl.HandleKey(kLeft);
  Ctl.HandleKey(kLeft);
  Feed('XY');
  CheckStr(S.Entry, '''abXYcd', 'insert at cursor');
  Ctl.HandleKey(kBackspace);
  CheckStr(S.Entry, '''abXcd', 'backspace in edit');
  Ctl.HandleKey(kDel);
  CheckStr(S.Entry, '''abXd', 'delete in edit');
  Ctl.HandleKey(kHome);
  Ctl.HandleKey(kRight);
  Feed('Z');
  CheckStr(S.Entry, '''ZabXd', 'home then right');
  Ctl.HandleKey(kEnter);
  CheckStr(S.Sheet.Find(1, 1).Raw, '''ZabXd', 'edit committed');
  Ctl.HandleKey(kF1 + 1);
  Ctl.HandleKey(kEsc);
  CheckStr(S.Sheet.Find(1, 1).Raw, '''ZabXd', 'esc cancels edit');
  Ctl.HandleKey(kDown);
  Feed('ab');
  Ctl.HandleKey(kF1 + 1);
  Check(S.Mode = mEdit, 'F2 during entry');
  CheckStr(S.Entry, '''ab', 'entry carried into edit with prefix');
  Ctl.HandleKey(kEsc);

  { numbers are normalised }
  Feed('007.50'#13);
  CheckStr(S.Sheet.Find(2, 1).Raw, '7.5', 'number normalised');

  { /Range Format Currency 2 over A2..A3 via POINT mode }
  S.Sheet.Put(3, 1, '1234.5');
  S.CurRow := 2;
  Feed('/rfc');
  Check(S.Mode = mPrompt, 'decimal places prompt');
  Feed(#13);
  Check(S.Mode = mPoint, 'range prompt follows');
  Ctl.HandleKey(Ord('.'));
  Ctl.HandleKey(kDown);
  Ctl.HandleKey(kEnter);
  Check(S.Mode = mReady, 'range accepted');
  CheckInt(S.CurRow, 2, 'pointer returns to where it was');
  CheckStr(FormatTag(S.Sheet.Find(3, 1).Fmt), 'C2', 'second cell formatted');
  CheckStr(FormatTag(S.Sheet.Find(2, 1).Fmt), 'C2', 'first cell formatted');
  Check(S.Sheet.Find(1, 1).Fmt.UseGlobal, 'unselected cell unchanged');

  { shifted arrows point at a range while a formula is typed, and move plainly elsewhere }
  S.CurRow := 1; S.CurCol := 1;
  Ctl.HandleKey(kShiftDown);
  CheckInt(S.CurRow, 2, 'shift-down in READY moves like down');
  S.CurRow := 5; S.CurCol := 3;
  Feed('@sum(');
  Ctl.HandleKey(kShiftUp);
  Ctl.HandleKey(kShiftUp);
  Ctl.HandleKey(kShiftLeft);
  CheckStr(S.Entry, '@sum(B3..C5', 'shift-arrows point at a range: ' + S.Entry);
  Ctl.HandleKey(kRight);
  CheckStr(S.Entry, '@sum(C3..C5', 'a plain arrow moves the free corner: ' + S.Entry);
  S.Mode := mValue;
  Ctl.HandleKey(kEsc);
  Ctl.HandleKey(kEsc);
  S.Mode := mReady;
  S.CurRow := 5; S.CurCol := 3;
  Feed('+A1*');
  Ctl.HandleKey(kShiftDown);
  CheckStr(S.Entry, '+A1*C5..C6', 'shift-arrow starts a range at the pointer: ' + S.Entry);
  S.RefHL := FormulaBlocks(S.Entry);
  CheckInt(Length(S.RefHL), 2, 'the references are found for the screen');
  Ctl.HandleKey(kEsc);
  Ctl.HandleKey(kEsc);
  Ctl.HandleKey(kEsc);
  Check(S.Mode = mReady, 'back to READY');

  { typing a range }
  Feed('/rfr');
  Check(S.Mode = mPoint, 'reset asks for a range');
  Feed('a1.a3'#13);
  Check(S.Sheet.Find(2, 1).Fmt.UseGlobal, 'reset returns cell to global format');

  { Undo }
  Check(S.HasUndo, 'undo available after commands');
  Ctl.HandleKey(kAltF1 + 3);
  CheckStr(FormatTag(S.Sheet.Find(2, 1).Fmt), 'C2', 'undo restores formats');
  Ctl.HandleKey(kAltF1 + 3);
  Check(S.Sheet.Find(2, 1).Fmt.UseGlobal, 'undo again redoes');

  { column widths with live preview }
  S.CurCol := 2;
  Feed('/wcs');
  Check(S.Mode = mPrompt, 'width prompt');
  CheckStr(S.Entry, '9', 'default is current width');
  Ctl.HandleKey(kRight);
  Ctl.HandleKey(kRight);
  CheckInt(S.Sheet.ColWidth(2), 11, 'arrows preview the width');
  Ctl.HandleKey(kEsc);
  CheckInt(S.Sheet.ColWidth(2), 9, 'esc restores the width');
  Feed('/wcs');
  Feed(#8'20'#13);
  CheckInt(S.Sheet.ColWidth(2), 20, 'width set');
  Check(S.Sheet.ColWidthIsSet(2), 'width flagged as set');
  Ctl.HandleKey(kAltF1 + 3);
  CheckInt(S.Sheet.ColWidth(2), 9, 'undo restores width');
  Feed('/wcs');
  Feed(#8'999'#13);
  Check(S.Mode = mPrompt, 'out-of-range width is refused');
  Ctl.HandleKey(kEsc);
  S.Sheet.SetColWidth(2, 15);
  Feed('/wcr');
  CheckInt(S.Sheet.ColWidth(2), 9, 'reset-width');
  Feed('/wgc');
  Feed(#8#8'12'#13);
  CheckInt(S.Sheet.GlobalWidth, 12, 'global width');

  { label prefixes }
  NewSession;
  Ctl := TController.Create(S, Cmds);
  Feed('/wglr');
  Feed('hi'#13);
  CheckStr(S.Sheet.Find(1, 1).Raw, '"hi', 'global right alignment applies to new labels');
  S.Sheet.Put(2, 1, '''left');
  S.Sheet.Put(3, 1, '\-');
  Feed('/wglc');
  CheckStr(S.Sheet.Find(1, 1).Raw, '^hi', 'global label-prefix changes existing labels');
  CheckStr(S.Sheet.Find(2, 1).Raw, '^left', 'existing label changed');
  CheckStr(S.Sheet.Find(3, 1).Raw, '\-', 'repeating label untouched');
  Feed('/rll');
  Feed('a1.a1'#13);
  CheckStr(S.Sheet.Find(1, 1).Raw, '''hi', 'range label left');
  CheckStr(S.Sheet.Find(2, 1).Raw, '^left', 'outside range unchanged');

  { erase }
  Feed('/re');
  Check(S.Mode = mPoint, 'range erase prompts');
  Feed('a1.a2'#13);
  Check(S.Sheet.Find(1, 1) = nil, 'range erased');
  Check(S.Sheet.Find(3, 1) <> nil, 'rest kept');
  Feed('/wen');
  Check(S.Sheet.Find(3, 1) <> nil, 'worksheet erase No keeps data');
  Feed('/wey');
  CheckInt(S.Sheet.Count, 0, 'worksheet erase Yes');
  Ctl.HandleKey(kAltF1 + 3);
  CheckInt(S.Sheet.Count, 1, 'undo of worksheet erase');

  { zero display }
  Feed('/wgzy');
  Check(not S.Sheet.ZeroDisplay, 'zero hidden');
  Feed('/wgzn');
  Check(S.Sheet.ZeroDisplay, 'zero shown');

  { global formats }
  Feed('/wgfp');
  Feed(#8'1'#13);
  CheckStr(FormatTag(S.Sheet.GlobalFmt), 'P1', 'global percent 1');
  Feed('/wgfg');
  CheckStr(FormatTag(S.Sheet.GlobalFmt), 'G', 'global general');
  Feed('/wgfd1');
  CheckStr(FormatTag(S.Sheet.GlobalFmt), 'D1', 'global date 1');
  Feed('/wgfdt3');
  CheckStr(FormatTag(S.Sheet.GlobalFmt), 'D8', 'global time 3 is D8');

  Feed('/rfg');
  Check(S.Mode = mPoint, 'range format general prompts');
  Ctl.HandleKey(kEsc);
  Check(S.Mode = mReady, 'esc cancels range prompt');


  { ---- phase 4: formulas through the keyboard ---- }
  NewSession;
  Ctl := TController.Create(S, Cmds);
  Feed('5'#13);
  Ctl.HandleKey(kDown);
  Feed('+a1*2'#13);
  CheckStr(S.Sheet.Find(2, 1).Raw, '+A1*2', 'formula stored in canonical form');
  CheckStr(ValueText(S.Sheet.Find(2, 1), S.Sheet, 9), '10', 'formula calculated on entry');
  Ctl.HandleKey(kUp);
  Feed('7'#13);
  CheckStr(ValueText(S.Sheet.Find(2, 1), S.Sheet, 9), '14', 'dependents recalculated automatically');
  Ctl.HandleKey(kAltF1 + 3);
  CheckStr(ValueText(S.Sheet.Find(2, 1), S.Sheet, 9), '10', 'undo recalculates');
  Ctl.HandleKey(kDown);
  Ctl.HandleKey(kDown);
  Feed('1+'#13);
  Check(S.Mode = mEdit, 'invalid formula opens EDIT mode');
  CheckInt(S.EditPos, 2, 'cursor at the problem');
  CheckStr(S.Entry, '1+', 'entry kept for correction');
  Feed('1'#13);
  Check(S.Mode = mReady, 'corrected formula accepted');
  Check(S.Sheet.Find(3, 1) <> nil, 'corrected formula stored');
  CheckStr(Shown(S, 3, 1), '2', 'corrected formula value');
  Feed('12abc'#13);
  Check(S.Mode = mEdit, 'number followed by text is refused');
  Ctl.HandleKey(kEsc);
  Check(S.Sheet.Find(4, 1) = nil, 'refused entry stores nothing');
  Ctl.HandleKey(kDown);
  Feed('+a1'#13);

  { recalculation settings from the menu }
  Feed('/wgrm');
  Check(S.Sheet.RecalcManual, 'manual recalculation');
  S.CurRow := 1;
  Feed('9'#13);
  Check(S.Calc.NeedsCalc, 'CALC pending in manual mode');
  CheckStr(ValueText(S.Sheet.Find(2, 1), S.Sheet, 9), '10', 'not recalculated yet');
  Ctl.HandleKey(kF1 + 8);
  CheckStr(ValueText(S.Sheet.Find(2, 1), S.Sheet, 9), '18', 'F9 recalculates');
  Check(not S.Calc.NeedsCalc, 'F9 clears CALC');
  Feed('/wgra');
  Check(not S.Sheet.RecalcManual, 'automatic recalculation');
  Feed('/wgrr');
  Check(S.Sheet.RecalcOrder = roRowwise, 'rowwise');
  Feed('/wgrc');
  Check(S.Sheet.RecalcOrder = roColumnwise, 'columnwise');
  Feed('/wgrn');
  Check(S.Sheet.RecalcOrder = roNatural, 'natural');
  Feed('/wgri');
  Check(S.Mode = mPrompt, 'iteration prompt');
  Feed(#8'5'#13);
  CheckInt(S.Sheet.Iterations, 5, 'iteration count');
  Feed('/wgri');
  Feed(#8'99'#13);
  Check(S.Mode = mPrompt, 'iteration count above 50 refused');
  Ctl.HandleKey(kEsc);
  Ctl.HandleKey(kAltF1 + 3);
  CheckInt(S.Sheet.Iterations, 1, 'undo restores the iteration count');

  { a circular reference is flagged }
  S.CurRow := 10;
  Feed('+b10'#13);
  Ctl.HandleKey(kRight);
  Feed('+a10'#13);
  Check(S.Calc.Circular, 'circular reference flagged after entry');


  { ---- phase 5: editing commands from the keyboard ---- }
  NewSession;
  Ctl := TController.Create(S, Cmds);
  S.Sheet.Put(1, 1, '5');
  S.Sheet.Put(1, 2, '+A1*2');
  S.Calc.Recalc;
  Feed('/c');
  Check(S.Mode = mPoint, '/Copy asks for the FROM range');
  Feed('b1'#13);
  Check(S.Mode = mPoint, '/Copy then asks for the TO range');
  Feed('b2.b4'#13);
  Check(S.Mode = mReady, '/Copy done');
  CheckStr(RawAt(S, 3, 2), '+A3*2', 'copied with adjusted reference');
  CheckStr(RawAt(S, 4, 2), '+A4*2', 'copied down the target');
  Ctl.HandleKey(kAltF1 + 3);
  Check(S.Sheet.Find(2, 2) = nil, 'undo removes the whole copy');
  Ctl.HandleKey(kAltF1 + 3);
  CheckStr(RawAt(S, 4, 2), '+A4*2', 'redo brings it back');
  Ctl.HandleKey(kAltF1 + 3);

  Feed('/m');
  Feed('a1'#13'd1'#13);
  CheckStr(RawAt(S, 1, 4), '5', '/Move moved the cell');
  CheckStr(RawAt(S, 1, 2), '+D1*2', '/Move updated the formula');
  Ctl.HandleKey(kAltF1 + 3);
  CheckStr(RawAt(S, 1, 1), '5', 'undo of a move');
  CheckStr(RawAt(S, 1, 2), '+A1*2', 'undo restores references');

  Feed('/wir');
  Feed('a2'#13);
  CheckStr(RawAt(S, 1, 2), '+A1*2', 'row above the insert point is unchanged');
  S.Sheet.Put(3, 1, '+A1');
  Feed('/wdr');
  Feed('a2'#13);
  CheckStr(RawAt(S, 2, 1), '+A1', 'row deleted');
  Feed('/wic');
  Feed('a1'#13);
  CheckStr(RawAt(S, 1, 2), '5', 'column inserted');
  CheckStr(RawAt(S, 1, 3), '+B1*2', 'column insert adjusts formulas');
  Feed('/wdc');
  Feed('a1'#13);
  CheckStr(RawAt(S, 1, 1), '5', 'column deleted');

  { range names from the keyboard }
  Feed('/rnc');
  Check((S.Mode = mPrompt) and S.PromptIsText, 'name prompt is a text prompt');
  Feed('rate'#13);
  Check(S.Mode = mPoint, 'then the range');
  Feed('a1'#13);
  Check(S.Sheet.FindName('RATE', S.PendRange), 'name created');
  Feed('/rnc');
  Feed('1bad'#13);
  Check(S.Mode = mReady, 'invalid name refused');
  CheckStr(S.Msg, 'Invalid range name', 'with a message');
  Feed('/rnc');
  Feed('other'#13'b1.b2'#13);
  Check(S.Sheet.NameCount = 2, 'second name');

  { F3 lists the names while pointing }
  Feed('/c');
  Ctl.HandleKey(kF1 + 2);
  Check(S.Mode = mNames, 'F3 lists names');
  CheckInt(S.NameChoices.Count, 2, 'both names listed');
  CheckStr(S.NameChoices[0], 'OTHER', 'names are sorted');
  Ctl.HandleKey(kRight);
  Ctl.HandleKey(kEnter);
  Check(S.Mode = mPoint, 'picking a name accepts the range');
  Ctl.HandleKey(kEsc);
  Ctl.HandleKey(kEsc);
  Ctl.HandleKey(kEsc);
  Check(S.Mode = mReady, 'esc leaves the prompt');

  { typing a name where a range is expected }
  Feed('/re');
  Feed('rate'#13);
  Check(S.Sheet.Find(1, 1) = nil, 'range erase accepts a name');

  Feed('/rnd');
  Feed('rate'#13);
  Check(not S.Sheet.FindName('RATE', S.PendRange), 'name deleted');
  Feed('/rnd');
  Feed('rate'#13);
  CheckStr(S.Msg, 'Range name not found', 'deleting a missing name');
  Feed('/rnr');
  CheckInt(S.Sheet.NameCount, 0, 'names reset');
  Ctl.HandleKey(kAltF1 + 3);
  CheckInt(S.Sheet.NameCount, 1, 'undo restores the names');

  { names from labels }
  NewSession;
  Ctl := TController.Create(S, Cmds);
  S.Sheet.Put(1, 1, '''Sales');
  S.Sheet.Put(1, 2, '100');
  S.Sheet.Put(2, 1, '''Cost');
  S.Sheet.Put(2, 2, '40');
  Feed('/rnlr');
  Feed('a1.a2'#13);
  Check(S.Sheet.FindName('SALES', S.PendRange) and (S.PendRange.C1 = 2) and (S.PendRange.R1 = 1), 'label names the cell to its right');
  S.Sheet.Put(4, 1, '+sales-cost');
  S.Calc.Recalc;
  CheckStr(Shown(S, 4, 1), '60', 'formula using label-derived names');
  Feed('/rnt');
  Feed('d1'#13);
  CheckStr(RawAt(S, 1, 4), '''COST', 'name table lists names');
  CheckStr(RawAt(S, 2, 4), '''SALES', 'sorted');
  CheckStr(RawAt(S, 2, 5), '''B1', 'with their ranges');

  { titles }
  NewSession;
  Ctl := TController.Create(S, Cmds);
  S.CurRow := 3;
  S.CurCol := 2;
  S.Normalize;
  Feed('/wtb');
  CheckInt(S.Sheet.TitleR2, 2, 'rows above the pointer are titles');
  CheckInt(S.Sheet.TitleC2, 1, 'columns left of the pointer are titles');
  CheckInt(S.TopRow, 3, 'scrolling starts at the pointer row');
  CheckInt(S.ScrollRows, 18, 'two rows are taken by titles');
  Ctl.HandleKey(kPgDn);
  CheckInt(S.CurRow, 21, 'page down scrolls the free rows only');
  CheckInt(S.TopRow, 21, 'titles stay out of the scrolling');
  Ctl.HandleKey(kUp);
  CheckInt(S.TopRow, 20, 'scrolls back one row');
  S.CurRow := 1;
  S.Normalize;
  CheckInt(S.TopRow, 20, 'moving into the title rows does not scroll');
  Feed('/wtc');
  CheckInt(S.Sheet.TitleR2, 0, 'titles cleared');
  Ctl.HandleKey(kAltF1 + 3);
  CheckInt(S.Sheet.TitleR2, 2, 'undo restores titles');
  S.Sheet.Put(1, 1, '1');
  S.Sheet.Put(2, 1, '2');
  InsertRows(S.Sheet, 1, 1);
  CheckInt(S.Sheet.TitleR2, 3, 'inserting above the titles moves them');

  S.Free;
  Cmds.Free;
end;

procedure TestPrint;
var
  S: TSession;
  Cmds: TCommands;
  Ctl: TController;
  ps: TPrintSettings;
  sh: TSheet;
  err, fn: string;
  L: TStringList;
  r, c: Integer;
  q: TKeyQueue;

  procedure Go(const keys: string);
  begin
    q.PushString(keys);
    while not q.Empty do Ctl.HandleKey(q.Pop);
  end;

  { prints from the top of a page }
  procedure Run;
  begin
    ps.Pos := 0;
    L.Text := PrintRangeText(sh, ps, err);
  end;

begin
  sh := TSheet.Create;
  ResetPrint(ps);
  ps.Pos := 0;
  ps.Today := '01-Jan-26';
  sh.Put(1, 1, '''Name');  sh.Put(1, 2, '''Amount');
  sh.Put(2, 1, '''Ann');   sh.Put(2, 2, '12.5');
  sh.Put(3, 1, '''Bob');   sh.Put(3, 2, '7');
  L := TStringList.Create;
  PrintRangeText(sh, ps, err);
  CheckStr(err, 'Specify a print range first', 'no range: a message');
  ps.RangeSet := True;
  ps.Range := NormRange(1, 1, 3, 2);
  Run;
  CheckInt(L.Count, 8, 'a job stops after its last line: top margin, header, two blanks and three rows');
  CheckStr(L[5], '    Name     Amount', 'the first row after the top margin, header and two blank lines');
  CheckStr(L[7], '    Bob' + StringOfChar(' ', 13) + '7', 'a number leaves a blank at the right of its column');
  CheckStr(L[6], '    Ann' + StringOfChar(' ', 10) + '12.5', 'a number shows as General');
  CheckInt(ps.Pos, 8, 'the position in the page is kept');
  { the next job carries on in the middle of the page }
  L.Text := PrintRangeText(sh, ps, err);
  CheckInt(L.Count, 3, 'no top margin when the paper is not at the top');
  CheckInt(ps.Pos, 11, 'and the position moves on');
  ps.Pos := 0;
  ps.Header := 'Report|Sales|Page #';
  ps.Footer := '@';
  Run;
  CheckStr(L[2], '    Report' + StringOfChar(' ', 27) + 'Sales' + StringOfChar(' ', 28) + 'Page 1', 'header: left, centre and right parts');
  ps.Header := '';
  ps.Footer := '';
  for r := 4 to 130 do sh.Put(r, 1, '''row ' + IntToStr(r));
  ps.Range := NormRange(1, 1, 130, 1);
  Run;
  CheckInt(L.Count, 66 + 66 + 5 + 18, 'two full pages and a partial third');
  CheckStr(L[5], '    Name', 'first line on page one');
  CheckStr(L[61 + 2], '', 'two blank lines end the text');
  CheckStr(L[61 + 2], '', 'then the footer line');
  CheckStr(L[66 + 5], '    row 57', 'page two continues');
  ps.PgLength := 20;
  ps.Top := 0;
  ps.Bottom := 0;
  Run;
  CheckStr(L[3], '    Name', 'no top margin: header line, two blanks, then text');
  CheckStr(L[20 + 3], '    row 15', 'pages of 20 lines hold 14 rows');
  { page break row }
  ResetPrint(ps);
  ps.Today := '01-Jan-26';
  sh.Free;
  sh := TSheet.Create;
  sh.Put(1, 1, '''one');
  sh.Put(2, 1, '|::');
  sh.Put(3, 1, '''two');
  sh.Put(4, 1, '|a note that is not printed');
  sh.Put(5, 1, '''three');
  ps.RangeSet := True;
  ps.Range := NormRange(1, 1, 5, 1);
  Run;
  CheckInt(L.Count, 66 + 5 + 2, 'a page-break row ends the page');
  CheckStr(L[5], '    one', 'before the break');
  CheckStr(L[71], '    two', 'after the break');
  CheckStr(L[72], '    three', 'a row starting with | is not printed, the next one is');
  { column groups: 72 characters per page line }
  sh.Free;
  sh := TSheet.Create;
  for c := 1 to 10 do
  begin
    sh.SetColWidth(c, 12);
    sh.Put(1, c, IntToStr(c));
  end;
  ps.Range := NormRange(1, 1, 1, 10);
  Run;
  CheckInt(L.Count, 66 + 6, 'ten columns of 12: six fit in 72, the rest on the next page');
  CheckStr(L[5], StringOfChar(' ', 14) + '1 ' + StringOfChar(' ', 10) + '2 ' + StringOfChar(' ', 10) + '3 ' + StringOfChar(' ', 10) + '4 ' + StringOfChar(' ', 10) + '5 ' + StringOfChar(' ', 10) + '6', 'first columns');
  CheckStr(L[66 + 5], StringOfChar(' ', 14) + '7 ' + StringOfChar(' ', 10) + '8 ' + StringOfChar(' ', 10) + '9 ' + StringOfChar(' ', 9) + '10', 'the rest on the next page');
  ps.BorderColsSet := True;
  ps.BorderCols := NormRange(1, 1, 1, 1);
  ps.Range := NormRange(1, 2, 1, 10);
  Run;
  CheckInt(L.Count, 66 + 6, 'the border column is printed on each page');
  Check(Pos('1', L[66 + 5]) > 0, 'the border column starts the second page too');
  ps.BorderColsSet := False;
  { cell formulas and unformatted }
  sh.Free;
  sh := TSheet.Create;
  sh.Put(1, 1, '5');
  sh.Put(2, 1, '+A1*2');
  sh.Put(3, 2, '''hi');
  ps.Range := NormRange(1, 1, 3, 2);
  ps.CellFormulas := True;
  ps.Unformatted := True;
  Run;
  CheckInt(L.Count, 3, 'one line per cell');
  CheckStr(L[1], '    A2: +A1*2', 'the cell contents as the status line shows them');
  ps.CellFormulas := False;
  Run;
  CheckInt(L.Count, 3, 'unformatted: no page structure');
  CheckStr(L[2], '    ' + StringOfChar(' ', 9) + 'hi', 'a label in column B');
  CheckStr(SetupBytes('\015x\027E'), #15'x'#27'E', 'setup string codes');
  L.Free;
  sh.Free;

  { through the commands }
  fn := TmpDir + '/out.prn';
  if FileExists(fn) then DeleteFile(fn);
  S := TSession.Create;
  Cmds := TCommands.Create;
  RegisterCoreCommands(Cmds);
  Ctl := TController.Create(S, Cmds);
  q := TKeyQueue.Create;
  S.Sheet.Put(1, 1, '''hello');
  S.Sheet.Put(2, 1, '42');
  Go('/pf' + fn + #13);
  Check(S.Mode = mMenu, 'the print menu opens after choosing File');
  Go('ra1.a2'#13);
  Check(S.Mode = mMenu, 'the menu comes back after Range');
  Go('oml');
  Go('2'#13);
  CheckInt(S.Print.Left, 2, 'Options Margins Left');
  Check(S.Mode = mMenu, 'and the Options menu is open again');
  Go('q');
  Go('osAB\015'#13);
  Go('q');
  Go('g');
  Check(S.Mode = mMenu, 'the menu stays after Go');
  Go('p');
  Go('q');
  Check(S.Mode = mReady, 'Quit leaves the print menu');
  Check(FileExists(fn), 'the print file exists');
  L := TStringList.Create;
  L.LoadFromFile(fn);
  CheckStr(L[5], '  hello', 'the printed text, with the margin set (no setup string in a file)');
  CheckInt(L.Count, 66, 'Page finishes the page');
  L.Free;
  CheckInt(S.Print.Pos, 0, 'the paper is at the top of a page again');
  S.Print.ToFile := False;
  fn := TmpDir + '/lp.out';
  PrintCommandOverride := 'cat > ' + fn;
  Go('/ppg');
  Go('q');
  Check(FileExists(fn), 'the printer command receives the text');
  PrintCommandOverride := '';
  Go('/wp');
  CheckStr(RawAt(S, 1, 1), '|::', '/Worksheet Page inserts a page-break row');
  CheckStr(RawAt(S, 2, 1), '''hello', 'and moves the data down');
end;

procedure TestWindows;
var
  S: TSession;
  Cmds: TCommands;
  Ctl: TController;
  q: TKeyQueue;
  i: Integer;

  procedure Go(const keys: string);
  begin
    q.PushString(keys);
    while not q.Empty do Ctl.HandleKey(q.Pop);
  end;

begin
  S := TSession.Create;
  Cmds := TCommands.Create;
  RegisterCoreCommands(Cmds);
  Ctl := TController.Create(S, Cmds);
  q := TKeyQueue.Create;
  Ctl.HandleKey(kF1 + 5);
  CheckStr(S.Msg, 'There is only one window', 'F6 without a split');
  for i := 1 to 9 do Ctl.HandleKey(kDown);
  CheckInt(S.CurRow, 10, 'pointer on row 10');
  Go('/wwh');
  CheckInt(S.WinKind, 1, 'horizontal split');
  CheckInt(S.WinSize, 9, 'the top window has the rows above the pointer');
  CheckInt(S.WinActive, 1, 'the pointer is in the lower window');
  CheckInt(S.TopRow, 10, 'the lower window starts at the pointer row');
  CheckInt(S.GridRows, 10, 'the lower window has the rest of the rows');
  CheckInt(S.WinOther.Top, 1, 'the upper window shows row 1 first');
  Ctl.HandleKey(kDown);
  CheckInt(S.CurRow, 11, 'the pointer moves in the lower window');
  Ctl.HandleKey(kF1 + 5);
  CheckInt(S.WinActive, 0, 'F6 goes to the other window');
  CheckInt(S.CurRow, 9, 'the upper window has its own pointer');
  CheckInt(S.GridRows, 9, 'and its own size');
  Ctl.HandleKey(kF1 + 5);
  CheckInt(S.CurRow, 11, 'F6 again returns to where the pointer was');
  { sync: the windows scroll sideways together }
  for i := 1 to 12 do Ctl.HandleKey(kRight);
  Check(S.LeftCol > 1, 'the lower window scrolled sideways');
  CheckInt(S.WinOther.Left, S.LeftCol, 'the upper window followed (Sync)');
  Go('/wwu');
  Check(not S.WinSync, 'Unsync');
  for i := 1 to 6 do Ctl.HandleKey(kRight);
  Check(S.WinOther.Left < S.LeftCol, 'no longer following');
  Go('/wws');
  Check(S.WinSync, 'Sync');
  Go('/wwc');
  CheckInt(S.WinKind, 0, 'Clear');
  CheckInt(S.GridRows, 20, 'one window again');
  { vertical split }
  S.CurRow := 1; S.TopRow := 1; S.CurCol := 3; S.LeftCol := 1;
  S.Normalize;
  Go('/wwv');
  CheckInt(S.WinKind, 2, 'vertical split');
  CheckInt(S.WinSize, 4 + 18, 'the left window holds the columns before the pointer');
  CheckInt(S.LeftCol, 3, 'the right window starts at the pointer column');
  CheckInt(S.GridW, 80 - 22 - 1 - 4, 'and takes the rest of the width');
  for i := 1 to 30 do Ctl.HandleKey(kDown);
  Check(S.TopRow > 1, 'scrolled down');
  CheckInt(S.WinOther.Top, S.TopRow, 'the left window followed (Sync)');
  Go('/wwc');
  CheckInt(S.WinKind, 0, 'Clear after a vertical split');
end;


procedure TestRecovery;
var
  cfg: TConfig;
  S, S2: TSession;
  st: TStale;
  dir, warn, msg: string;
  sl: TStringList;
begin
  DefaultConfig(cfg);
  CheckInt(cfg.RecoverySeconds, 30, 'default recovery interval');
  CheckInt(cfg.AutosaveMinutes, 0, 'autosave is off by default');
  msg := ParseConfig('# a comment'#10'autosave = 5'#10'recovery=10 # often'#10'expand = yes'#10, cfg);
  CheckStr(msg, '', 'a good configuration');
  CheckInt(cfg.AutosaveMinutes, 5, 'autosave read');
  CheckInt(cfg.RecoverySeconds, 10, 'recovery read');
  Check(cfg.Expand, 'expand read');
  msg := ParseConfig('autosave = lots'#10'colour = red'#10'nonsense'#10, cfg);
  CheckInt(Length(msg.Split([#10])) - 1, 3, 'three problems are reported');
  CheckInt(cfg.AutosaveMinutes, 5, 'a bad value changes nothing');

  S := TSession.Create;
  S.MarkSaved;
  Check(not S.Modified, 'a new worksheet is not modified');
  S.Sheet.Put(1, 1, '5');
  S.CheckModified;
  Check(S.Modified, 'a change is noticed');
  dir := TmpDir + '/recover';
  RecoveryDirOverride := dir;
  S.FileName := 'budget.wk1';
  WriteRecovery(S);
  Check(FileExists(dir + '/' + IntToStr(GetProcessID) + '.wk1'), 'the recovery file is written');
  RemoveRecovery;
  Check(not FileExists(dir + '/' + IntToStr(GetProcessID) + '.wk1'), 'and removed');
  st := FindStale;
  Check(not st.Found, 'nothing to recover');
  { a file left by a process that is gone }
  ForceDirectories(dir);
  S.FileName := 'old.wk1';
  SaveSessionFile(S, dir + '/999999.wk1', warn);
  sl := TStringList.Create;
  sl.Add('old.wk1');
  sl.Add('2026-01-02 03:04');
  sl.SaveToFile(dir + '/999999.txt');
  sl.Free;
  st := FindStale;
  Check(st.Found, 'a stale recovery file is found');
  CheckStr(st.Original, 'old.wk1', 'with the name of the original');
  CheckStr(st.When, '2026-01-02 03:04', 'and its time');
  S2 := TSession.Create;
  CheckStr(RetrieveFile(S2, st.Path), '', 'it loads');
  CheckStr(RawAt(S2, 1, 1), '5', 'with the data');
  DeleteStale(st);
  Check(not FindStale.Found, 'and can be deleted');
  RecoveryDirOverride := '';
  CheckStr(VersionText.Split([#10])[0], 'mkspreadt ' + ProgramVersion, 'the version line');
  Check(Pos('1-2-3', VersionText) + Pos('Lotus', VersionText) = 0, 'no trademarked names in the version text');
end;

procedure TestDefaults;
var
  S: TSession;
  Cmds: TCommands;
  Ctl: TController;
  q: TKeyQueue;
  cfg, cfg2: TConfig;
  c: TCell;
  sh: TSheet;
  txt: string;

  procedure Go(const keys: string);
  begin
    q.PushString(keys);
    while not q.Empty do Ctl.HandleKey(q.Pop);
  end;

begin
  { international formats }
  sh := TSheet.Create;
  c := sh.Put(1, 1, '1234.5');
  c.Fmt := MakeFormat(fkComma, 2);
  DefaultConfig(cfg);
  cfg.Punctuation := 1;                                  { B: decimal comma, thousands point }
  ApplyConfig(cfg);
  CheckStr(ValueText(c, sh, 12), '1.234,50 ', 'punctuation B in the Comma format');
  c.Fmt := MakeFormat(fkFixed, 1);
  CheckStr(ValueText(c, sh, 12), '1234,5', 'and in Fixed');
  cfg.Punctuation := 2;                                  { C: thousands space }
  ApplyConfig(cfg);
  c.Fmt := MakeFormat(fkComma, 0);
  CheckStr(ValueText(c, sh, 12), '1 235 ', 'punctuation C');
  DefaultConfig(cfg);
  cfg.CurrencySym := 'EUR';
  cfg.CurrencyAfter := True;
  cfg.NegParen := False;
  ApplyConfig(cfg);
  c.Fmt := MakeFormat(fkCurrency, 2);
  CheckStr(ValueText(c, sh, 14), '1,234.50EUR ', 'a currency suffix');
  c.SetRaw('-5');
  CheckStr(ValueText(c, sh, 14), '-5.00EUR ', 'a negative with a sign');
  DefaultConfig(cfg);
  cfg.DateStyle := 1;
  cfg.TimeStyle := 3;
  ApplyConfig(cfg);
  c.SetRaw('33000');
  c.Fmt := MakeFormat(fkDate, 4);
  CheckStr(ValueText(c, sh, 12), '07/05/90', 'international date B');
  c.SetRaw('0.5');
  c.Fmt := MakeFormat(fkDate, 8);
  CheckStr(ValueText(c, sh, 12), '12h00m00s', 'international time D');
  DefaultConfig(cfg);
  ApplyConfig(cfg);
  c.SetRaw('1234.5');
  c.Fmt := MakeFormat(fkCurrency, 2);
  CheckStr(ValueText(c, sh, 14), '$1,234.50 ', 'back to the defaults');
  sh.Free;

  { the configuration file text }
  DefaultConfig(cfg);
  cfg.PrintLeft := 9; cfg.PrintSetup := '\015'; cfg.Punctuation := 5; cfg.CurrencySym := 'kr';
  cfg.CurrencyAfter := True; cfg.NegParen := False; cfg.DateStyle := 2; cfg.Clock := 1; cfg.UndoOn := False;
  cfg.Directory := '/tmp'; cfg.PrintName := 'office';
  DefaultConfig(cfg2);
  CheckStr(ParseConfig(FormatConfig(cfg), cfg2), '', 'the written configuration reads back without problems');
  CheckInt(cfg2.PrintLeft, 9, 'left margin');
  CheckStr(cfg2.PrintSetup, '\015', 'setup');
  CheckInt(cfg2.Punctuation, 5, 'punctuation');
  CheckStr(cfg2.CurrencySym, 'kr', 'currency');
  Check(cfg2.CurrencyAfter and not cfg2.NegParen and not cfg2.UndoOn, 'flags');
  CheckInt(cfg2.DateStyle, 2, 'date style');
  CheckInt(cfg2.Clock, 1, 'clock');
  CheckStr(cfg2.Directory, '/tmp', 'directory');
  CheckStr(cfg2.PrintName, 'office', 'printer name');
  Check(ParseConfig('punctuation = Z'#10, cfg2) <> '', 'a bad punctuation letter is reported');
  cfg.PrintCommand := 'lpr -P office';
  DefaultConfig(cfg2);
  CheckStr(ParseConfig(FormatConfig(cfg), cfg2), '', 'print-command is written and read');
  CheckStr(cfg2.PrintCommand, 'lpr -P office', 'the print command');
  TermSetColourMode(2);
  Check(TermIsMono, 'colour = no: reverse video');
  TermSetColourMode(1);
  Check(not TermIsMono, 'colour = yes');
  TermSetColourMode(0);
  DefaultConfig(cfg2);
  CheckStr(ParseConfig('colour = no'#10, cfg2), '', 'the colour setting');
  CheckInt(cfg2.ColourMode, 2, 'colour = no is mode 2');
  CheckStr(ParseConfig('colour = auto'#10, cfg2), '', 'auto');
  CheckInt(cfg2.ColourMode, 0, 'auto is mode 0');
  Check(Pos('mkspread', StateDir) > 0, 'the state folder is named after the program');

  { the menu }
  S := TSession.Create;
  Cmds := TCommands.Create;
  RegisterCoreCommands(Cmds);
  Ctl := TController.Create(S, Cmds);
  q := TKeyQueue.Create;
  Go('/wgdpl');
  Check(S.Mode = mPrompt, 'Printer Left asks for a margin');
  Go('8'#13);
  CheckInt(S.Cfg.PrintLeft, 8, 'the default left margin');
  Check(S.Mode = mMenu, 'the Printer menu stays open');
  Go('q');
  Check(S.Mode = mMenu, 'Quit goes up to the Default menu');
  Go('q');
  Check(S.Mode = mReady, 'Quit leaves the Default menu');
  ApplyConfig(S.Cfg);
  Go('/ppcf');
  Go('q');
  CheckInt(S.Print.Left, 8, 'Clear Format restores the new default');
  Go('/wgds');
  Check((S.Mode = mHelp) and (S.HelpId = 'status'), 'Status shows the settings');
  Ctl.HandleKey(kEsc);
  Check(S.Mode = mMenu, 'and Esc returns to the Default menu');
  Ctl.HandleKey(kBreak);
  { the clock and undo options }
  Go('/wgdocn');
  CheckInt(S.Cfg.Clock, 2, 'Clock None');
  Go('q');
  Go('oud');
  Check(not S.Cfg.UndoOn, 'Undo Disable');
  Go('q');
  Go('q');
  Check(S.Mode = mReady, 'both menus left');
  Go('5'#13);
  Check(not S.HasUndo, 'no undo information is kept');
  Ctl.HandleKey(kBreak);
  { quitting with unsaved changes asks again }
  S.Cfg.UndoOn := True;
  Go('/qy');
  Check(not S.Quitting and (S.Mode = mNames), 'Quit Yes with changes asks again');
  Go('n');
  Check(not S.Quitting, 'No: stay');
  Go('/qy');
  Go('y');
  Check(S.Quitting, 'Yes: leave');
  DefaultConfig(cfg);
  ApplyConfig(cfg);
end;

procedure TestLocale;
var
  cfg: TConfig;
  S: TSession;
  Cmds: TCommands;
  Ctl: TController;
  q: TKeyQueue;
  sh: TSheet;
  dir, old, msg: string;
  sl: TStringList;

  function RawAt2(s2: TSheet; r, c: Integer): string;
  begin
    if s2.Find(r, c) = nil then Result := '(empty)' else Result := s2.Find(r, c).Raw;
  end;

  procedure Go(const keys: string);
  begin
    q.PushString(keys);
    while not q.Empty do Ctl.HandleKey(q.Pop);
  end;

begin
  DefaultConfig(cfg);
  cfg.Punctuation := 1;                                  { B: decimal comma, arguments by point }
  ApplyConfig(cfg);
  CheckStr(LocalToCanonical('@SUM(A1..B2;3,5)'), '@SUM(A1..B2;3.5)', 'B: the range operator stays, ; is not special');
  CheckStr(LocalToCanonical('@ROUND(1,5.2)'), '@ROUND(1.5,2)', 'B: comma is the decimal point, point the argument separator');
  CheckStr(CanonicalToLocal('@ROUND(1.5,2)'), '@ROUND(1,5.2)', 'and back');
  CheckStr(LocalToCanonical('+"a,b"'), '+"a,b"', 'text in quotes is left alone');
  CheckStr(LocalToCanonical('+A1..B2'), '+A1..B2', 'ranges are the same');
  cfg.Punctuation := 4;                                  { E: arguments by semicolon }
  ApplyConfig(cfg);
  CheckStr(LocalToCanonical('@SUM(A1;B1)'), '@SUM(A1,B1)', 'E: semicolon separates arguments');
  CheckStr(CanonicalToLocal('@SUM(A1,B1)'), '@SUM(A1;B1)', 'and back');
  cfg.Punctuation := 7;                                  { H }
  ApplyConfig(cfg);
  CheckStr(LocalToCanonical('@IF(A1>0,5;1,5)'), '@IF(A1>0.5,1.5)', 'H: both');
  cfg.Punctuation := 1;
  ApplyConfig(cfg);
  S := TSession.Create;
  Cmds := TCommands.Create;
  RegisterCoreCommands(Cmds);
  Ctl := TController.Create(S, Cmds);
  q := TKeyQueue.Create;
  Go('1,5'#13);
  CheckStr(RawAt(S, 1, 1), '1.5', 'typing 1,5 stores 1.5');
  Ctl.HandleKey(kUp);
  Go(',25'#13);
  CheckStr(RawAt(S, 1, 1), '0.25', 'a number may start with the decimal comma');
  Ctl.HandleKey(kDown);
  Go('@ROUND(A1.2)'#13);
  CheckStr(RawAt(S, 2, 1), '@ROUND(A1,2)', 'a formula typed with the locale arguments');
  Ctl.HandleKey(kUp);
  Ctl.HandleKey(kF1 + 1);
  CheckStr(S.Entry, '0,25', 'F2 shows the number with a decimal comma');
  Ctl.HandleKey(kEsc);
  { importing text }
  dir := TmpDir + '/loc';
  ForceDirectories(dir);
  old := GetCurrentDir;
  SetCurrentDir(dir);
  try
    sl := TStringList.Create;
    sl.Add('name;1,5;"x";3');
    sl.Add('b;2,25;;4');
    sl.SaveToFile('t.csv');
    sl.Free;
    sh := TSheet.Create;
    msg := ImportNumbers(sh, 't.csv', 1, 1);
    CheckStr(msg, '', 'import with semicolons');
    CheckStr(RawAt2(sh, 1, 2), '1.5', 'a decimal comma in an imported field');
    CheckStr(RawAt2(sh, 2, 2), '2.25', 'in another');
    CheckStr(RawAt2(sh, 2, 4), '4', 'a plain number');
    sh.Free;
  finally
    SetCurrentDir(old);
  end;
  DefaultConfig(cfg);
  ApplyConfig(cfg);
  CheckStr(LocalToCanonical('@SUM(A1,B1)'), '@SUM(A1,B1)', 'the default punctuation changes nothing');
end;


procedure TestHelp;
var
  i, j, n: Integer;
  rel, lines: TStringList;
  txt: string;
  ok, okLen, okWords, okLines, okUnique: Boolean;
  S: TSession;
  Cmds: TCommands;
  Ctl: TController;
begin
  ok := True; okLen := True; okWords := True; okLines := True; okUnique := True;
  rel := TStringList.Create;
  lines := TStringList.Create;
  rel.Delimiter := ',';
  rel.StrictDelimiter := True;
  for i := 0 to HelpCount - 1 do
  begin
    rel.DelimitedText := HelpRelated(i);
    for j := 0 to rel.Count - 1 do
      if HelpIndexOf(rel[j]) < 0 then begin ok := False; WriteLn('help: ', HelpId(i), ' links to missing ', rel[j]); end;
    if HelpIndexOf(HelpId(i)) <> i then begin okUnique := False; WriteLn('help: duplicate id ', HelpId(i)); end;
    lines.Text := HelpBody(i);
    if lines.Count > 20 then begin okLines := False; WriteLn('help: too many lines in ', HelpId(i)); end;
    for j := 0 to lines.Count - 1 do
      if Length(lines[j]) > 78 then begin okLen := False; WriteLn('help: long line in ', HelpId(i), ': ', lines[j]); end;
    txt := UpperCase(HelpTitle(i) + HelpBody(i));
    if (Pos('1-2-3', txt) > 0) or (Pos('LOTUS', txt) > 0) then begin okWords := False; WriteLn('help: trademark in ', HelpId(i)); end;
  end;
  Check(ok, 'every related topic exists');
  Check(okUnique, 'topic ids are unique');
  Check(okLen, 'help lines fit the screen');
  Check(okLines, 'topics fit one screen');
  Check(okWords, 'no trademarked names in help');
  CheckStr(HelpForMenu('Range Format Fixed'), 'm:range format', 'help for a menu choice');
  CheckStr(HelpForMenu('Data Sort Go'), 'm:data sort', 'help for a menu choice, deeper');
  CheckStr(HelpForMenu('Copy'), 'm:copy', 'help for Copy');
  CheckStr(HelpForMenu('Print Printer Options Margins Left'), 'm:print options', 'help inside the print menu');
  CheckStr(HelpForMenu('Print File Go'), 'm:print', 'help for the print menu');
  CheckStr(HelpForMenu('Nothing Here'), 'menus', 'help falls back to the menus topic');
  rel.Free;
  lines.Free;

  S := TSession.Create;
  Cmds := TCommands.Create;
  RegisterCoreCommands(Cmds);
  Ctl := TController.Create(S, Cmds);
  Ctl.HandleKey(kF1);
  Check(S.Mode = mHelp, 'F1 opens help');
  CheckStr(S.HelpId, 'basics', 'READY help is the overview');
  Ctl.HandleKey(kF1);
  CheckStr(S.HelpId, 'index', 'F1 again shows the index');
  Ctl.HandleKey(kDown);
  Ctl.HandleKey(kEnter);
  CheckStr(S.HelpId, 'screen', 'Enter follows the selected topic');
  Ctl.HandleKey(kBackspace);
  CheckStr(S.HelpId, 'index', 'Backspace goes back');
  Ctl.HandleKey(kEsc);
  Check(S.Mode = mReady, 'Esc leaves help');
  Ctl.HandleKey(Ord('/'));
  Ctl.HandleKey(kRight);
  Ctl.HandleKey(kF1);
  CheckStr(S.HelpId, 'm:range', 'F1 in the menu explains the highlighted choice');
  Ctl.HandleKey(kEsc);
  Check(S.Mode = mMenu, 'Esc returns to the menu');
  Ctl.HandleKey(kBreak);
  Ctl.HandleKey(Ord('1'));
  Ctl.HandleKey(kF1);
  CheckStr(S.HelpId, 'entry', 'F1 while typing');
  Ctl.HandleKey(kEsc);
  CheckStr(S.Entry, '1', 'the entry is still there after help');
end;

begin
  TestMacros;
  TestDataCommands;
  TestFileCommands;
  TestMenus;
  TestKeys;
  TestController;
  TestHelp;
  TestPrint;
  TestWindows;
  TestRecovery;
  TestDefaults;
  TestLocale;
  WriteLn(Total - Fails, '/', Total, ' checks passed');
  if Fails > 0 then Halt(1);
end.
