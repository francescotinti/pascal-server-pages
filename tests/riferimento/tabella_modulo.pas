{ Riferimento per la versione Blaise: ciò che TPspTable e TPspForm della versione per Free Pascal
  producono con ingressi fissati. L'uscita è in tabella-modulo.txt, e i test di blaise/ (Controller.Tests)
  vogliono dalla loro versione lo stesso testo, byte per byte. blaise/confronta.sh ricompila questo
  programma e controlla che il file sia ancora ciò che produce. Per rifarlo a mano:

      fpc -Fusrc -Fu~/.cache/psp/pascalscript/Source -Fi~/.cache/psp/pascalscript/Source \
          -Fusrc/fpc-webp -Fisrc/fpc-webp -FE~/.cache/psp/build/riferimento tests/riferimento/tabella_modulo.pas
      ~/.cache/psp/build/riferimento/tabella_modulo > tests/riferimento/tabella-modulo.txt

  Se si cambia uno scenario qui, va cambiato uguale in blaise/src/test/pascal/testcontrollers.pas. }
program tabella_modulo;
{$mode objfpc}{$H+}
uses SysUtils, Classes, Variants, pspbean, pspdb, psptable, pspform;
type
  TFinta = class(TPspPageAccess)
  public
    Ordine, Verso, Pagina: string;
    function QueryString(const Name: string): string; override;
    function Form(const Name: string): string; override;
  end;
  {$M+}
  TArticolo = class(TPspBean)
  private
    FId, FPrezzoCent: Integer; FNome: string; FAttivo: Boolean; FPeso: Double; FGrande: Int64;
    function GetDoppio: Integer;
  published
    property Id: Integer read FId write FId;
    property Nome: string read FNome write FNome;
    property PrezzoCent: Integer read FPrezzoCent write FPrezzoCent;
    property Peso: Double read FPeso write FPeso;
    property Attivo: Boolean read FAttivo write FAttivo;
    property Grande: Int64 read FGrande write FGrande;
    property Doppio: Integer read GetDoppio;
  end;
function TArticolo.GetDoppio: Integer; begin Result := FId * 2; end;
function TFinta.QueryString(const Name: string): string;
begin
  if Name = 'o' then Result := Ordine else if Name = 'd' then Result := Verso else if Name = 'p' then Result := Pagina else Result := '';
end;
function TFinta.Form(const Name: string): string;
begin
  if Name = 'nome' then Result := '  Ada  ' else if Name = 'id' then Result := '42' else if Name = 'prezzocent' then Result := 'dodici'
  else if Name = 'attivo' then Result := 'ON' else if Name = 'grande' then Result := '12345678901' else Result := '';
end;
var F: TFinta; Tab: TPspTable; M: TPspForm; A: TArticolo; R: Integer;
procedure Tabella(const O, D, P: string; Totale, Righe: Integer);
begin
  F.Ordine := O; F.Verso := D; F.Pagina := P;
  Tab := TPspTable.Create;
  Tab.Setup('/listino?c=cucina&x="1"', 10);
  Tab.AddColumn('nome', 'Nome <b>', True);
  Tab.AddColumn('prezzo', 'Prezzo', True, 'numero');
  Tab.AddColumn('note', 'Note', False);
  Tab.ReadRequest('nome');
  Tab.Total := Totale;
  Tab.Caption := 'Listino & co';
  for R := 1 to Righe do
  begin
    Tab.AddRow;
    Tab.SetCell(R - 1, 'nome', 'Tè <' + IntToStr(R) + '>');
    Tab.SetCellHtml(R - 1, 'prezzo', '<b>' + IntToStr(R) + '</b>');
  end;
  WriteLn('[', O, '|', D, '|', P, '|', Totale, '] ', Tab.SortColumn, ' ', Tab.Descending, ' ', Tab.Page, ' ', Tab.Pages, ' ', Tab.Offset, ' ', Tab.RowCount);
  WriteLn(Tab.Render);
  WriteLn(Tab.Cell(0, 'nome'), '|', Tab.Cell(9, 'nome'), '|', Tab.Cell(0, 'manca'));
  Tab.Free;
end;
begin
  F := TFinta.Create;
  PspSetCurrentPage(F);
  Tabella('prezzo', 'giu', '3', 95, 2);
  Tabella('note', '', '0', 0, 0);
  Tabella('', 'su', '1234567', 25, 1);
  Tabella('nome', '', '7', 200, 1);
  M := TPspForm.Create;
  M.Bind(['nome', 'id', 'prezzocent', 'attivo', 'grande', 'vuoto']);
  M.SetValue('email', 'non-valida'); M.SetValue('cap', '2010'); M.SetValue('sigla', 'M1'); M.SetValue('scelta', 'blu'); M.SetValue('lungo', 'èèèèè😀');
  M.Required('nome', 'manca il nome'); M.Required('vuoto', 'manca vuoto'); M.Required('vuoto', 'secondo errore');
  M.Email('email', 'email no'); M.Email('vuoto', 'non conta'); M.Digits('cap', 5, 'cap no'); M.Letters('sigla', 2, 'sigla no');
  M.OneOf('scelta', ['rosso', 'verde'], 'scelta no'); M.MaxLength('lungo', 6, 'lungo no'); M.MaxLength('nome', 3, 'nome ok');
  A := TArticolo.Create;
  A.Peso := 1.5;
  M.CopyTo(A, 'numero no');
  WriteLn(M.Valid, ' ', M.ErrorCount, ' [', M.Value('nome'), '] [', M.Value('NOME'), '] ', M.Error('vuoto'), '|', M.Error('email'), '|', M.Error('cap'), '|', M.Error('sigla'), '|', M.Error('scelta'), '|', M.Error('lungo'), '|', M.Error('nome'), '|', M.Error('prezzocent'), '|', M.Error('grande'), '|', M.Error('id'));
  WriteLn(A.Id, ' [', A.Nome, '] ', A.PrezzoCent, ' ', A.Attivo, ' ', A.Grande, ' ', A.Doppio);
end.
