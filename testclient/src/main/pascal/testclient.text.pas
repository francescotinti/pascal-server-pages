(* What the shell did with grep and sed, for the texts a live test looks at: patterns (regular
   expressions of Text.Regex, where ^ and $ are the start and the end of a line) and pieces cut out
   between two markers. *)
unit testclient.text;

interface

uses
  SysUtils, StrUtils, Generics.Collections, Text.Regex, testclient.http;

{ True when Pattern matches somewhere in Text. }
function HasMatch(const Text, Pattern: string): Boolean;
{ The same, with letters compared without case. }
function HasMatchNoCase(const Text, Pattern: string): Boolean;
{ The first match of Pattern in Text; '' when there is none. }
function FirstMatch(const Text, Pattern: string): string;
{ Every match of Pattern in Text, left to right. }
function AllMatches(const Text, Pattern: string): TList<string>;
{ Every piece of Text that sits between a Before and the After that follows it. }
function AllBetween(const Text, Before, After: string): TList<string>;
{ What follows the first Marker in Text, the marker included; '' when it is not there. }
function TextFrom(const Text, Marker: string): string;
{ The items one after the other, each followed by Separator. }
function Joined(Items: TList<string>; const Separator: string): string;
{ Text with every match of Pattern replaced; in Replacement $1..$9 are the groups, $& the match. }
function Replaced(const Text, Pattern, Replacement: string): string;
{ The same, but only the first match of each line: what "sed s/…/…/" does without its "g". }
function ReplacedOnceALine(const Text, Pattern, Replacement: string): string;
{ The lines of Text (a last line without its end counts; an empty text has none). }
function LinesOf(const Text: string): TList<string>;
{ The lines in byte order, each followed by a line end: "sort" under LC_ALL=C. }
function SortedLines(const Text: string): string;
{ The text an HTML attribute or element stands for: &amp; &lt; &gt; &quot; &#39; back to their characters. }
function HtmlDecoded(const Text: string): string;

implementation

function Compiled(const Pattern: string; IgnoreCase: Boolean): TRegex;
var
  Options: TRegexOptions;
begin
  if IgnoreCase then
    Options := [roMultiLine, roIgnoreCase]
  else
    Options := [roMultiLine];
  Result := TRegex.Create(Pattern, Options);
end;

function HasMatch(const Text, Pattern: string): Boolean;
begin
  Result := Compiled(Pattern, False).IsMatch(Text);
end;

function HasMatchNoCase(const Text, Pattern: string): Boolean;
begin
  Result := Compiled(Pattern, True).IsMatch(Text);
end;

function FirstMatch(const Text, Pattern: string): string;
var
  Found: TMatch;
begin
  Result := '';
  Found := Compiled(Pattern, False).Match(Text);
  if Found.Success then
    Result := Found.Value;
end;

function AllMatches(const Text, Pattern: string): TList<string>;
var
  Found: TList<TMatch>;
  Index: Int;
begin
  Result := TList<string>.Create();
  Found := Compiled(Pattern, False).Matches(Text);
  for Index := 0 to Found.Count - 1 do
    Result.Add(Found[Index].Value);
end;

function AllBetween(const Text, Before, After: string): TList<string>;
var
  First, Last: Int;
begin
  Result := TList<string>.Create();
  First := FindFrom(Text, Before, 0);
  while First >= 0 do
  begin
    First := First + Length(Before);
    Last := FindFrom(Text, After, First);
    if Last < 0 then
      Break;
    Result.Add(Copy(Text, First, Last - First));
    First := FindFrom(Text, Before, Last + Length(After));
  end;
end;

function TextFrom(const Text, Marker: string): string;
var
  Position: Int;
begin
  Result := '';
  Position := Pos(Marker, Text);
  if Position >= 0 then
    Result := Copy(Text, Position, Length(Text) - Position);
end;

function HtmlDecoded(const Text: string): string;
begin
  Result := ReplaceAll(Text, '&lt;', '<');
  Result := ReplaceAll(Result, '&gt;', '>');
  Result := ReplaceAll(Result, '&quot;', '"');
  Result := ReplaceAll(Result, '&#39;', '''');
  Result := ReplaceAll(Result, '&amp;', '&');
end;

function Joined(Items: TList<string>; const Separator: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to Items.Count - 1 do
    Result := Result + Items[Index] + Separator;
end;

function Replaced(const Text, Pattern, Replacement: string): string;
begin
  Result := Compiled(Pattern, False).Replace(Text, Replacement);
end;

function LinesOf(const Text: string): TList<string>;
var
  Start, Index: Int;
begin
  Result := TList<string>.Create();
  Start := 0;
  for Index := 0 to Length(Text) - 1 do
    if Text[Index] = 10 then
    begin
      Result.Add(Copy(Text, Start, Index - Start));
      Start := Index + 1;
    end;
  if Start < Length(Text) then
    Result.Add(Copy(Text, Start, Length(Text) - Start));
end;

{ One line with its first match replaced ($1..$9, $&, $$ as in Replaced). }
function LineReplacedOnce(Expression: TRegex; const Line, Replacement: string): string;
var
  Found: TMatch;
begin
  Found := Expression.Match(Line);
  if not Found.Success then
    Exit(Line);
  Result := Copy(Line, 0, Found.Index) + Expression.Replace(Found.Value, Replacement)
    + Copy(Line, Found.Index + Length(Found.Value), Length(Line));
end;

function ReplacedOnceALine(const Text, Pattern, Replacement: string): string;
var
  Expression: TRegex;
  Lines: TList<string>;
  Builder: TStringBuilder;
  Index: Int;
begin
  Expression := Compiled(Pattern, False);
  Lines := LinesOf(Text);
  Builder := TStringBuilder.Create();
  for Index := 0 to Lines.Count - 1 do
  begin
    Builder.Append(LineReplacedOnce(Expression, Lines[Index], Replacement));
    if (Index < Lines.Count - 1) or EndsStr(#10, Text) then
      Builder.Append(#10);
  end;
  Result := Builder.ToString();
end;

{ True when First comes before Second, byte by byte. }
function ComesBefore(const First, Second: string): Boolean;
var
  Index: Int;
begin
  Index := 0;
  while (Index < Length(First)) and (Index < Length(Second)) do
  begin
    if First[Index] <> Second[Index] then
      Exit(First[Index] < Second[Index]);
    Index := Index + 1;
  end;
  Result := Length(First) < Length(Second);
end;

function SortedLines(const Text: string): string;
var
  Lines: TList<string>;
  Builder: TStringBuilder;
  Index, Place: Int;
  Line: string;
begin
  Lines := LinesOf(Text);
  for Index := 1 to Lines.Count - 1 do
  begin
    Line := Lines[Index];
    Place := Index - 1;
    while (Place >= 0) and ComesBefore(Line, Lines[Place]) do
    begin
      Lines[Place + 1] := Lines[Place];
      Place := Place - 1;
    end;
    Lines[Place + 1] := Line;
  end;
  Builder := TStringBuilder.Create();
  for Index := 0 to Lines.Count - 1 do
    Builder.Append(Lines[Index] + #10);
  Result := Builder.ToString();
end;

end.
