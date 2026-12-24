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

end.
