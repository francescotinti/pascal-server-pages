unit OrdineModel;

{ Un ordine: come nasce e come si rilegge per la pagina di ringraziamento. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, pspbean, pspdb, CarrelloModel, ModuloModel;

const
  { i dati del cliente raccolti dal checkout }
  CAMPI_CLIENTE: array[0..9] of string = ('nome', 'cognome', 'email', 'telefono', 'indirizzo', 'cap', 'citta',
    'provincia', 'paese', 'note');

type
  {$M+}
  IOrdine = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A08}']
    function RigaNome(I: Integer): string;
    function RigaQuanti(I: Integer): Integer;
    function RigaImporto(I: Integer): Integer;
  end;
  {$M-}

  { Un ordine concluso, per la pagina di ringraziamento. }
  TOrdine = class(TPspBean, IOrdine)
  private
    FCodice, FStato, FDestinatario, FRecapito, FEmail, FSpedizione, FPagamento: string;
    FSpedizioneCent, FSupplementoCent, FMerceCent, FTotaleCent: Integer;
    FNomi: TStringList;
    FQuanti, FImporti: array of Integer;
    function GetRighe: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    function Carica(const ACodice: string): Boolean;
  published
    function RigaNome(I: Integer): string;
    function RigaQuanti(I: Integer): Integer;
    function RigaImporto(I: Integer): Integer;
    property Righe: Integer read GetRighe;
    property Codice: string read FCodice;
    property Stato: string read FStato;
    property Destinatario: string read FDestinatario;
    property Recapito: string read FRecapito;
    property Email: string read FEmail;
    property Spedizione: string read FSpedizione;
    property Pagamento: string read FPagamento;
    property SpedizioneCent: Integer read FSpedizioneCent;
    property SupplementoCent: Integer read FSupplementoCent;
    property MerceCent: Integer read FMerceCent;
    property TotaleCent: Integer read FTotaleCent;
  end;

{ Crea l'ordine in una transazione, scalando le giacenze solo se bastano. Restituisce il codice
  dell'ordine, oppure '' se nel frattempo un prodotto è finito (nulla è stato scritto). }
function CreaOrdine(Db: TPspDbSession; Carrello: TCarrello; Dati: TModulo; const Spedizione: string;
  SpedizioneCent: Integer; const Modo: string): string;

implementation

uses
  ModelBase;

constructor TOrdine.Create;
begin
  inherited;
  FNomi := TStringList.Create;
end;

destructor TOrdine.Destroy;
begin
  FNomi.Free;
  inherited;
end;

function TOrdine.GetRighe: Integer;
begin
  Result := FNomi.Count;
end;

function TOrdine.RigaNome(I: Integer): string;
begin
  Result := FNomi[I];
end;

function TOrdine.RigaQuanti(I: Integer): Integer;
begin
  Result := FQuanti[I];
end;

function TOrdine.RigaImporto(I: Integer): Integer;
begin
  Result := FImporti[I];
end;

function TOrdine.Carica(const ACodice: string): Boolean;
var
  Id, N: Integer;
begin
  Db.Prepare(BASE, 'select o.*, coalesce(p.nome, o.paese) as paese_nome from ordini o left join paesi p on p.codice = o.paese where o.codice = :c');
  Db.Param('c', ACodice);
  Result := not Db.EOF;
  if not Result then
    Exit;
  Id := Db.FieldInt('id');
  FCodice := Db.Field('codice');
  FStato := Db.Field('stato');
  FDestinatario := Db.Field('nome') + ' ' + Db.Field('cognome');
  FRecapito := Db.Field('indirizzo') + ', ' + Db.Field('cap') + ' ' + Db.Field('citta');
  if Db.Field('provincia') <> '' then
    FRecapito := FRecapito + ' (' + Db.Field('provincia') + ')';
  FRecapito := FRecapito + ', ' + Db.Field('paese_nome');
  FEmail := Db.Field('email');
  FSpedizione := Db.Field('spedizione');
  FPagamento := Db.Field('pagamento');
  FSpedizioneCent := Db.FieldInt('spedizione_cent');
  FSupplementoCent := Db.FieldInt('supplemento_cent');
  FMerceCent := Db.FieldInt('merce_cent');
  FTotaleCent := Db.FieldInt('totale_cent');
  FNomi.Clear;
  N := 0;
  Db.Prepare(BASE, 'select nome, quanti, prezzo_cent from ordini_righe where ordine_id = :o order by id');
  Db.Param('o', Id);
  while not Db.EOF do
  begin
    FNomi.Add(Db.Field('nome'));
    Inc(N);
    SetLength(FQuanti, N);
    SetLength(FImporti, N);
    FQuanti[N - 1] := Db.FieldInt('quanti');
    FImporti[N - 1] := Db.FieldInt('quanti') * Db.FieldInt('prezzo_cent');
    Db.Next;
  end;
end;

function CreaOrdine(Db: TPspDbSession; Carrello: TCarrello; Dati: TModulo; const Spedizione: string;
  SpedizioneCent: Integer; const Modo: string): string;
var
  I, Supplemento, Id: Integer;
  Stato: string;
begin
  Result := '';
  Supplemento := 0;
  if Modo = 'contrassegno' then
    Supplemento := CONTRASSEGNO_CENT;
  if Modo = 'carta' then
    Stato := 'pagato'
  else if Modo = 'bonifico' then
    Stato := 'in attesa del bonifico'
  else
    Stato := 'da pagare alla consegna';
  Db.BeginTransaction(BASE);
  try
    { le giacenze scendono solo se bastano: due clienti non comprano lo stesso ultimo pezzo }
    for I := 0 to Carrello.Conta - 1 do
    begin
      Db.Prepare(BASE, 'update prodotti set giacenza = giacenza - :q where id = :id and giacenza >= :q2');
      Db.Param('q', Carrello.Riga(I).Quanti);
      Db.Param('q2', Carrello.Riga(I).Quanti);
      Db.Param('id', Carrello.Riga(I).Id);
      if Db.Execute <> 1 then
      begin
        Db.Rollback(BASE);
        Exit;
      end;
    end;
    Db.Prepare(BASE, 'insert into ordini (creato, stato, nome, cognome, email, telefono, indirizzo, cap, citta, provincia, paese, note, ' +
      'spedizione, spedizione_cent, pagamento, supplemento_cent, merce_cent, totale_cent) values ' +
      '(:creato, :stato, :nome, :cognome, :email, :telefono, :indirizzo, :cap, :citta, :provincia, :paese, :note, ' +
      ':sped, :spedc, :pag, :supp, :merce, :tot)');
    Db.Param('creato', FormatDateTime('yyyy-mm-dd hh:nn', Now));
    Db.Param('stato', Stato);
    Db.Param('nome', Dati.Valore('nome'));
    Db.Param('cognome', Dati.Valore('cognome'));
    Db.Param('email', Dati.Valore('email'));
    Db.Param('telefono', Dati.Valore('telefono'));
    Db.Param('indirizzo', Dati.Valore('indirizzo'));
    Db.Param('cap', Dati.Valore('cap'));
    Db.Param('citta', Dati.Valore('citta'));
    Db.Param('provincia', Dati.Valore('provincia'));
    Db.Param('paese', Dati.Valore('paese'));
    Db.Param('note', Dati.Valore('note'));
    Db.Param('sped', Spedizione);
    Db.Param('spedc', SpedizioneCent);
    Db.Param('pag', Modo);
    Db.Param('supp', Supplemento);
    Db.Param('merce', Carrello.Subtotale);
    Db.Param('tot', Carrello.Subtotale + SpedizioneCent + Supplemento);
    Db.Execute;
    Id := Db.LastId(BASE);
    Result := 'BT' + FormatDateTime('yyyy', Now) + '-' + Format('%.5d', [Id]);
    Db.Prepare(BASE, 'update ordini set codice = :c where id = :id');
    Db.Param('c', Result);
    Db.Param('id', Id);
    Db.Execute;
    for I := 0 to Carrello.Conta - 1 do
    begin
      Db.Prepare(BASE, 'insert into ordini_righe (ordine_id, prodotto_id, nome, quanti, prezzo_cent) values (:o, :p, :n, :q, :c)');
      Db.Param('o', Id);
      Db.Param('p', Carrello.Riga(I).Id);
      Db.Param('n', Carrello.Riga(I).Nome);
      Db.Param('q', Carrello.Riga(I).Quanti);
      Db.Param('c', Carrello.Riga(I).Prezzo);
      Db.Execute;
    end;
    Db.Commit(BASE);
  except
    try
      Db.Rollback(BASE);
    except
    end;
    raise;
  end;
end;

end.
