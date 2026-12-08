unit psptable;

{ Una tabella di dati con intestazioni che ordinano e collegamenti alle pagine, sul modello di
  DisplayTag: il controller dice colonne e righe, la vista scrive <%= Tabella.Render %>.

  Nel controller:
      Tabella := TPspTable(Bean('Tabella'));
      Tabella.Setup('/listino', 20);
      Tabella.AddColumn('nome', 'Prodotto', True);
      Tabella.AddColumn('prezzo', 'Prezzo', True);
      Tabella.ReadRequest('nome');                 // ?o=colonna&d=giu&p=3, ricontrollati
      // il DAO ordina per Tabella.SortColumn (un nome fra quelli dichiarati ordinabili: non
      // arriva mai testo del visitatore nell'SQL), salta Tabella.Offset righe, ne prende PageSize
      Tabella.Total := QuantiInTutto;
      Riga := Tabella.AddRow;
      Tabella.SetCell(Riga, 'nome', 'Pane');       // testo: esce protetto
      Tabella.SetCellHtml(Riga, 'prezzo', '<b>3,00 €</b>');

  Registrazione:  PspBeans.Add('Tabella', TPspTable, TypeInfo(IPspTable)); }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, pspbean;

type
  {$M+}
  IPspTable = interface
    ['{6B5C1D0E-7A0B-4E0C-9C11-1F3D2A4B5C02}']
    function Render: string;
    function Pager: string;
    function Cell(Row: Integer; const Column: string): string;
  end;
  {$M-}

  TPspTableColumn = record
    Name, Title, CssClass: string;
    Sortable: Boolean;
  end;

  TPspTable = class(TPspBean, IPspTable)
  private
    FColumns: array of TPspTableColumn;
    FRows: array of array of string;
    FAddress, FSortColumn, FCssClass, FCaption, FEmptyText: string;
    FDescending: Boolean;
    FPage, FPageSize, FTotal: Integer;
    function ColumnIndex(const Name: string): Integer;
    function GetPages: Integer;
    function GetOffset: Integer;
    function GetRowCount: Integer;
    function GetPage: Integer;
    function Link(const Column: string; Descending: Boolean; Page: Integer): string;
  public
    constructor Create; override;
    { Address è l'indirizzo dell'elenco, anche con altri parametri (/listino?c=cucina). }
    procedure Setup(const Address: string; APageSize: Integer);
    procedure AddColumn(const Name, Title: string; Sortable: Boolean; const CssClass: string = '');
    { Legge o (colonna), d (giu = decrescente), p (pagina). Una colonna non ordinabile o
      sconosciuta diventa DefaultSort; una pagina non valida diventa 1. }
    procedure ReadRequest(const DefaultSort: string);
    function AddRow: Integer;
    procedure SetCell(Row: Integer; const Column, Text: string);
    procedure SetCellHtml(Row: Integer; const Column, Html: string);
    property SortColumn: string read FSortColumn;
    property Descending: Boolean read FDescending;
    property PageSize: Integer read FPageSize;
    { quante righe saltare nella query }
    property Offset: Integer read GetOffset;
  published
    { <table> con intestazioni, righe e, sotto, i collegamenti alle pagine. }
    function Render: string;
    { Solo i collegamenti alle pagine ('' se la pagina è una). }
    function Pager: string;
    { Il contenuto, già HTML, di una cella: per chi vuole scrivere la tabella a mano. }
    function Cell(Row: Integer; const Column: string): string;
    property RowCount: Integer read GetRowCount;
    property Total: Integer read FTotal write FTotal;
    property Page: Integer read GetPage;
    property Pages: Integer read GetPages;
    property Caption: string read FCaption write FCaption;
    property CssClass: string read FCssClass write FCssClass;
    property EmptyText: string read FEmptyText write FEmptyText;
  end;

implementation

function Escape(const Text: string): string;
begin
  Result := StringReplace(Text, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&#39;', [rfReplaceAll]);
end;

constructor TPspTable.Create;
begin
  inherited;
  FPage := 1;
  FPageSize := 20;
  FCssClass := 'tabella';
  FEmptyText := 'Nessuna riga.';
end;

procedure TPspTable.Setup(const Address: string; APageSize: Integer);
begin
  if APageSize < 1 then
    raise Exception.Create('TPspTable.Setup: righe per pagina non valide');
  FAddress := Address;
  FPageSize := APageSize;
end;

function TPspTable.ColumnIndex(const Name: string): Integer;
begin
  for Result := 0 to High(FColumns) do
    if FColumns[Result].Name = Name then
      Exit;
  Result := -1;
end;

procedure TPspTable.AddColumn(const Name, Title: string; Sortable: Boolean; const CssClass: string);
var
  Position: Integer;
begin
  if Length(FRows) > 0 then
    raise Exception.Create('TPspTable.AddColumn: le colonne si dichiarano prima delle righe');
  if (Name = '') or (ColumnIndex(Name) >= 0) then
    raise Exception.Create('TPspTable.AddColumn: nome mancante o già usato: ' + Name);
  for Position := 1 to Length(Name) do
    if not (Name[Position] in ['a'..'z', 'A'..'Z', '0'..'9', '_']) then
      raise Exception.Create('TPspTable.AddColumn: nel nome solo lettere, cifre e _: ' + Name);
  SetLength(FColumns, Length(FColumns) + 1);
  FColumns[High(FColumns)].Name := Name;
  FColumns[High(FColumns)].Title := Title;
  FColumns[High(FColumns)].Sortable := Sortable;
  FColumns[High(FColumns)].CssClass := CssClass;
end;

procedure TPspTable.ReadRequest(const DefaultSort: string);
var
  Asked: string;
  Position: Integer;
begin
  Asked := QueryString('o');
  Position := ColumnIndex(Asked);
  if (Position >= 0) and FColumns[Position].Sortable then
    FSortColumn := Asked
  else
    FSortColumn := DefaultSort;
  FDescending := QueryString('d') = 'giu';
  Asked := QueryString('p');
  if Length(Asked) > 6 then
    Asked := '';
  FPage := StrToIntDef(Asked, 1);
  if FPage < 1 then
    FPage := 1;
end;

function TPspTable.GetPages: Integer;
begin
  Result := (FTotal + FPageSize - 1) div FPageSize;
  if Result < 1 then
    Result := 1;
end;

function TPspTable.GetPage: Integer;
begin
  Result := FPage;
end;

function TPspTable.GetOffset: Integer;
begin
  Result := (FPage - 1) * FPageSize;
end;

function TPspTable.GetRowCount: Integer;
begin
  Result := Length(FRows);
end;

function TPspTable.AddRow: Integer;
begin
  SetLength(FRows, Length(FRows) + 1);
  Result := High(FRows);
  SetLength(FRows[Result], Length(FColumns));
end;

procedure TPspTable.SetCellHtml(Row: Integer; const Column, Html: string);
var
  Position: Integer;
begin
  Position := ColumnIndex(Column);
  if (Row < 0) or (Row > High(FRows)) or (Position < 0) then
    raise Exception.CreateFmt('TPspTable: cella inesistente (riga %d, colonna %s)', [Row, Column]);
  FRows[Row][Position] := Html;
end;

procedure TPspTable.SetCell(Row: Integer; const Column, Text: string);
begin
  SetCellHtml(Row, Column, Escape(Text));
end;

function TPspTable.Cell(Row: Integer; const Column: string): string;
var
  Position: Integer;
begin
  Position := ColumnIndex(Column);
  if (Row < 0) or (Row > High(FRows)) or (Position < 0) then
    Result := ''
  else
    Result := FRows[Row][Position];
end;

function TPspTable.Link(const Column: string; Descending: Boolean; Page: Integer): string;
begin
  Result := FAddress;
  if Pos('?', Result) > 0 then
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
  Number: Integer;
begin
  Result := '';
  if Pages <= 1 then
    Exit;
  Result := '<nav class="pagine" aria-label="Pagine">';
  if FPage > 1 then
    Result := Result + '<a rel="prev" href="' + Link(FSortColumn, FDescending, FPage - 1) + '">‹ Indietro</a> ';
  for Number := 1 to Pages do
    { sempre la prima, l'ultima e le vicine a quella corrente }
    if (Number = 1) or (Number = Pages) or (Abs(Number - FPage) <= 2) then
    begin
      if Number = FPage then
        Result := Result + '<a class="qui" aria-current="page" href="' + Link(FSortColumn, FDescending, Number) + '">' +
          IntToStr(Number) + '</a> '
      else
        Result := Result + '<a href="' + Link(FSortColumn, FDescending, Number) + '">' + IntToStr(Number) + '</a> ';
    end
    else if (Number = 2) or (Number = Pages - 1) then
      Result := Result + '… ';
  if FPage < Pages then
    Result := Result + '<a rel="next" href="' + Link(FSortColumn, FDescending, FPage + 1) + '">Avanti ›</a>';
  Result := Result + '</nav>';
end;

function TPspTable.Render: string;
var
  Row, Position: Integer;
  Column: TPspTableColumn;
  Attributes, Arrow: string;
begin
  Result := '<table class="' + Escape(FCssClass) + '">';
  if FCaption <> '' then
    Result := Result + '<caption>' + Escape(FCaption) + '</caption>';
  Result := Result + '<thead><tr>';
  for Position := 0 to High(FColumns) do
  begin
    Column := FColumns[Position];
    Attributes := ' scope="col"';
    if Column.CssClass <> '' then
      Attributes := Attributes + ' class="' + Escape(Column.CssClass) + '"';
    if not Column.Sortable then
      Result := Result + '<th' + Attributes + '>' + Escape(Column.Title) + '</th>'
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
      Result := Result + '<th' + Attributes + '><a href="' + Link(Column.Name, not FDescending, 1) + '">' +
        Escape(Column.Title) + Arrow + '</a></th>';
    end
    else
      Result := Result + '<th' + Attributes + '><a href="' + Link(Column.Name, False, 1) + '">' +
        Escape(Column.Title) + '</a></th>';
  end;
  Result := Result + '</tr></thead><tbody>';
  if Length(FRows) = 0 then
    Result := Result + '<tr><td colspan="' + IntToStr(Length(FColumns)) + '">' + Escape(FEmptyText) + '</td></tr>';
  for Row := 0 to High(FRows) do
  begin
    Result := Result + '<tr>';
    for Position := 0 to High(FColumns) do
      if FColumns[Position].CssClass <> '' then
        Result := Result + '<td class="' + Escape(FColumns[Position].CssClass) + '">' + FRows[Row][Position] + '</td>'
      else
        Result := Result + '<td>' + FRows[Row][Position] + '</td>';
    Result := Result + '</tr>';
  end;
  Result := Result + '</tbody></table>' + Pager;
end;

end.
