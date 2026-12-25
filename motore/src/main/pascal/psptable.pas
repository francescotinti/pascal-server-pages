{ Una tabella con colonne ordinabili e pagine: il controller la prepara, la vista la scrive.
  Stessi membri e stesso HTML della versione per Free Pascal (src/psptable.pas).

  Nel controller:
      Tabella := TPspTable(Bean('Tabella'));
      Tabella.Setup('/listino', 20);
      Tabella.AddColumn('nome', 'Nome', True);
      Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');
      Tabella.ReadRequest('nome');             // o, d, p dall'indirizzo
      Tabella.Total := quante righe in tutto;  // poi la query con Tabella.Offset e Tabella.PageSize
      Riga := Tabella.AddRow();
      Tabella.SetCell(Riga, 'nome', Nome);

  Nella vista:  <%= Tabella.Render %>

  Registrazione:  PspBeans().Add('Tabella', 'TPspTable');   (il collegamento è in pspstdbeans.pas) }
unit psptable;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspscript, pspbean, psputil;

type
  TPspTableColumn = class
  public
    Name, Title, CssClass: string;
    Sortable: Boolean;
  end;

  TPspTable = class(TPspBean)
  private
    FColumns: TList<TPspTableColumn>;
    FRows: TList<TList<String>>;
    FAddress, FSortColumn, FCssClass, FCaption, FEmptyText: string;
    FDescending: Boolean;
    FPage, FPageSize, FTotal: Int;
    function ColumnIndex(const Name: string): Int;
    function GetPages: Int;
    function GetOffset: Int;
    function GetRowCount: Int;
    function GetPage: Int;
    function Link(const Column: string; Descending: Boolean; Page: Int): string;
  public
    constructor Create; override;
    { Address è l'indirizzo dell'elenco, anche con altri parametri (/listino?c=cucina). }
    procedure Setup(const Address: string; PageSize: Int);
    procedure AddColumn(const Name, Title: string; Sortable: Boolean; const CssClass: string = '');
    { Legge o (colonna), d (giu = decrescente), p (pagina). Una colonna non ordinabile o
      sconosciuta diventa DefaultSort; una pagina non valida diventa 1. }
    procedure ReadRequest(const DefaultSort: string);
    { Lo stesso senza la richiesta: per chi ordinamento e pagina li sa già (un'API, un lavoro). Una
      colonna sconosciuta diventa nessuna, una pagina non valida 1. }
    procedure Choose(const SortColumn: string; Descending: Boolean; Page: Int);
    function AddRow: Int;
    procedure SetCell(Row: Int; const Column, Text: string);
    procedure SetCellHtml(Row: Int; const Column, Html: string);
    property SortColumn: string read FSortColumn;
    property Descending: Boolean read FDescending;
    property PageSize: Int read FPageSize;
    { quante righe saltare nella query }
    property Offset: Int read GetOffset;
  published
    { <table> con intestazioni, righe e, sotto, i collegamenti alle pagine. }
    function Render: string;
    { Solo i collegamenti alle pagine ('' se la pagina è una). }
    function Pager: string;
    { Il contenuto, già HTML, di una cella: per chi vuole scrivere la tabella a mano. }
    function Cell(Row: Int; const Column: string): string;
    property RowCount: Int read GetRowCount;
    property Total: Int read FTotal write FTotal;
    property Page: Int read GetPage;
    property Pages: Int read GetPages;
    property Caption: string read FCaption write FCaption;
    property CssClass: string read FCssClass write FCssClass;
    property EmptyText: string read FEmptyText write FEmptyText;
  end;

implementation

function Escape(const Text: string): string;
begin
  Result := ReplaceAll(Text, '&', '&amp;');
  Result := ReplaceAll(Result, '<', '&lt;');
  Result := ReplaceAll(Result, '>', '&gt;');
  Result := ReplaceAll(Result, '"', '&quot;');
  Result := ReplaceAll(Result, Chr(39), '&#39;');
end;

constructor TPspTable.Create;
begin
  inherited Create();
  FColumns := TList<TPspTableColumn>.Create();
  FRows := TList<TList<String>>.Create();
  FPage := 1;
  FPageSize := 20;
  FTotal := 0;
  FDescending := False;
  FCssClass := 'tabella';
  FEmptyText := 'Nessuna riga.';
end;

procedure TPspTable.Setup(const Address: string; PageSize: Int);
begin
  if PageSize < 1 then
    raise Exception.Create('TPspTable.Setup: righe per pagina non valide');
  FAddress := Address;
  FPageSize := PageSize;
end;

function TPspTable.ColumnIndex(const Name: string): Int;
var
  Index: Int;
begin
  for Index := 0 to FColumns.Count - 1 do
    if FColumns[Index].Name = Name then
      Exit(Index);
  Result := -1;
end;

procedure TPspTable.AddColumn(const Name, Title: string; Sortable: Boolean; const CssClass: string);
var
  Column: TPspTableColumn;
begin
  if FRows.Count > 0 then
    raise Exception.Create('TPspTable.AddColumn: le colonne si dichiarano prima delle righe');
  if (Name = '') or (ColumnIndex(Name) >= 0) then
    raise Exception.Create('TPspTable.AddColumn: nome mancante o già usato: ' + Name);
  if not PspOnlyChars(Name, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_') then
    raise Exception.Create('TPspTable.AddColumn: nel nome solo lettere, cifre e _: ' + Name);
  Column := TPspTableColumn.Create();
  Column.Name := Name;
  Column.Title := Title;
  Column.Sortable := Sortable;
  Column.CssClass := CssClass;
  FColumns.Add(Column);
end;

procedure TPspTable.ReadRequest(const DefaultSort: string);
var
  Asked: string;
  Position: Int;
  Number: Int64;
begin
  Asked := QueryString('o');
  Position := ColumnIndex(Asked);
  if (Position >= 0) and FColumns[Position].Sortable then
    FSortColumn := Asked
  else
    FSortColumn := DefaultSort;
  FDescending := QueryString('d') = 'giu';
  Asked := QueryString('p');
  Number := 1;
  if (Length(Asked) > 6) or not PspParseInteger(Asked, Number) or (Number < 1) then
    Number := 1;
  FPage := Int(Number);
end;

procedure TPspTable.Choose(const SortColumn: string; Descending: Boolean; Page: Int);
begin
  if ColumnIndex(SortColumn) >= 0 then
    FSortColumn := SortColumn
  else
    FSortColumn := '';
  FDescending := Descending;
  if Page < 1 then
    FPage := 1
  else
    FPage := Page;
end;

function TPspTable.GetPages: Int;
begin
  Result := (FTotal + FPageSize - 1) div FPageSize;
  if Result < 1 then
    Result := 1;
end;

function TPspTable.GetPage: Int;
begin
  Result := FPage;
end;

function TPspTable.GetOffset: Int;
begin
  Result := (FPage - 1) * FPageSize;
end;

function TPspTable.GetRowCount: Int;
begin
  Result := FRows.Count;
end;

function TPspTable.AddRow: Int;
var
  Cells: TList<String>;
  Index: Int;
begin
  Cells := TList<String>.Create();
  for Index := 0 to FColumns.Count - 1 do
    Cells.Add('');
  FRows.Add(Cells);
  Result := FRows.Count - 1;
end;

procedure TPspTable.SetCellHtml(Row: Int; const Column, Html: string);
var
  Position: Int;
begin
  Position := ColumnIndex(Column);
  if (Row < 0) or (Row >= FRows.Count) or (Position < 0) then
    raise Exception.Create('TPspTable: cella inesistente (riga ' + IntToStr(Row) + ', colonna ' + Column + ')');
  FRows[Row][Position] := Html;
end;

procedure TPspTable.SetCell(Row: Int; const Column, Text: string);
begin
  SetCellHtml(Row, Column, Escape(Text));
end;

function TPspTable.Cell(Row: Int; const Column: string): string;
var
  Position: Int;
begin
  Position := ColumnIndex(Column);
  if (Row < 0) or (Row >= FRows.Count) or (Position < 0) then
    Result := ''
  else
    Result := FRows[Row][Position];
end;

function TPspTable.Link(const Column: string; Descending: Boolean; Page: Int): string;
begin
  Result := FAddress;
  if Pos('?', Result) >= 0 then
    Result := Result + '&'
  else
    Result := Result + '?';
  Result := Result + 'o=' + Column;
  if Descending then
    Result := Result + '&d=giu';
  if Page > 1 then
    Result := Result + '&p=' + IntToStr(Page);
  Result := Escape(Result);
end;

function TPspTable.Pager: string;
var
  Number, Last, Distance: Int;
begin
  Result := '';
  Last := GetPages();
  if Last <= 1 then
    Exit;
  Result := '<nav class="pagine" aria-label="Pagine">';
  if FPage > 1 then
    Result := Result + '<a rel="prev" href="' + Link(FSortColumn, FDescending, FPage - 1) + '">‹ Indietro</a> ';
  for Number := 1 to Last do
  begin
    Distance := Number - FPage;
    if Distance < 0 then
      Distance := -Distance;
    { sempre la prima, l'ultima e le vicine a quella corrente }
    if (Number = 1) or (Number = Last) or (Distance <= 2) then
    begin
      if Number = FPage then
        Result := Result + '<a class="qui" aria-current="page" href="' + Link(FSortColumn, FDescending, Number) + '">'
          + IntToStr(Number) + '</a> '
      else
        Result := Result + '<a href="' + Link(FSortColumn, FDescending, Number) + '">' + IntToStr(Number) + '</a> ';
    end
    else if (Number = 2) or (Number = Last - 1) then
      Result := Result + '… ';
  end;
  if FPage < Last then
    Result := Result + '<a rel="next" href="' + Link(FSortColumn, FDescending, FPage + 1) + '">Avanti ›</a>';
  Result := Result + '</nav>';
end;

function TPspTable.Render: string;
var
  Row, Position: Int;
  Column: TPspTableColumn;
  Attributes, Arrow: string;
  Builder: TStringBuilder;
begin
  Builder := TStringBuilder.Create();
  Builder.Append('<table class="' + Escape(FCssClass) + '">');
  if FCaption <> '' then
    Builder.Append('<caption>' + Escape(FCaption) + '</caption>');
  Builder.Append('<thead><tr>');
  for Position := 0 to FColumns.Count - 1 do
  begin
    Column := FColumns[Position];
    Attributes := ' scope="col"';
    if Column.CssClass <> '' then
      Attributes := Attributes + ' class="' + Escape(Column.CssClass) + '"';
    if not Column.Sortable then
      Builder.Append('<th' + Attributes + '>' + Escape(Column.Title) + '</th>')
    else if Column.Name = FSortColumn then
    begin
      { un altro clic sulla colonna in vigore inverte il verso }
      if FDescending then
      begin
        Attributes := Attributes + ' aria-sort="descending"';
        Arrow := ' ▼';
      end
      else
      begin
        Attributes := Attributes + ' aria-sort="ascending"';
        Arrow := ' ▲';
      end;
      Builder.Append('<th' + Attributes + '><a href="' + Link(Column.Name, not FDescending, 1) + '">'
        + Escape(Column.Title) + Arrow + '</a></th>');
    end
    else
      Builder.Append('<th' + Attributes + '><a href="' + Link(Column.Name, False, 1) + '">'
        + Escape(Column.Title) + '</a></th>');
  end;
  Builder.Append('</tr></thead><tbody>');
  if FRows.Count = 0 then
    Builder.Append('<tr><td colspan="' + IntToStr(FColumns.Count) + '">' + Escape(FEmptyText) + '</td></tr>');
  for Row := 0 to FRows.Count - 1 do
  begin
    Builder.Append('<tr>');
    for Position := 0 to FColumns.Count - 1 do
      if FColumns[Position].CssClass <> '' then
        Builder.Append('<td class="' + Escape(FColumns[Position].CssClass) + '">' + FRows[Row][Position] + '</td>')
      else
        Builder.Append('<td>' + FRows[Row][Position] + '</td>');
    Builder.Append('</tr>');
  end;
  Builder.Append('</tbody></table>' + Pager());
  Result := Builder.ToString();
end;

end.
