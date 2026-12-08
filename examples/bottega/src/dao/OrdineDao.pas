unit OrdineDao;

{ Gli ordini: crearne uno, rileggerlo. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Contnrs, pspform, BaseDao, CarrelloModel, OrdineModel;

type
  { Un prodotto del carrello non basta più: l'ordine non si può creare. }
  EGiacenzaFinita = class(Exception);

  TOrdineDao = class(TBaseDao)
  private
    { ciò che Scrivi deve scrivere: InTransaction chiama un metodo senza parametri }
    FCarrello: TCarrello;
    FDati: TPspForm;
    FSpedizione, FModo, FCodice: string;
    FSpedizioneCent: Integer;
    procedure Scrivi;
  public
    { Crea l'ordine in una transazione, scalando le giacenze solo se bastano. Restituisce il
      codice dell'ordine, oppure '' se nel frattempo un prodotto è finito (nulla è stato scritto). }
    function Crea(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string;
      SpedizioneCent: Integer; const Modo: string): string;
    { Riempie Ordine con l'ordine che ha quel codice. Falso se non c'è. }
    function Trova(const Codice: string; Ordine: TOrdine): Boolean;
    { Per l'amministrazione: quanti sono, una pagina dell'elenco (oggetti TOrdine senza righe:
      la lista è di chi chiama), e il cambio di stato. Colonna è una fra codice, creato,
      stato, totale: ogni altra parola diventa creato. }
    function Quanti: Integer;
    function Elenco(const Colonna: string; Discendente: Boolean; Salta, Righe: Integer): TObjectList;
    function CambiaStato(const Codice, Stato: string): Boolean;
  end;

implementation

uses
  ModelBase;

function TOrdineDao.Crea(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string;
  SpedizioneCent: Integer; const Modo: string): string;
begin
  FCarrello := Carrello;
  FDati := Dati;
  FSpedizione := Spedizione;
  FSpedizioneCent := SpedizioneCent;
  FModo := Modo;
  FCodice := '';
  try
    { tutto o niente: se Scrivi solleva un'eccezione, InTransaction annulla e la rilancia }
    InTransaction(BASE, @Scrivi);
    Result := FCodice;
  except
    on E: EGiacenzaFinita do
      Result := '';
  end;
end;

procedure TOrdineDao.Scrivi;
const
  CAMPI: array[0..9] of string = ('nome', 'cognome', 'email', 'telefono', 'indirizzo', 'cap', 'citta',
    'provincia', 'paese', 'note');
var
  Indice, Supplemento, IdOrdine: Integer;
  Stato: string;
begin
  Supplemento := 0;
  if FModo = 'contrassegno' then
    Supplemento := CONTRASSEGNO_CENT;
  if FModo = 'carta' then
    Stato := 'pagato'
  else if FModo = 'bonifico' then
    Stato := 'in attesa del bonifico'
  else
    Stato := 'da pagare alla consegna';
  { le giacenze scendono solo se bastano: due clienti non comprano lo stesso ultimo pezzo }
  for Indice := 0 to FCarrello.Conta - 1 do
  begin
    Db.Prepare(BASE, 'update prodotti set giacenza = giacenza - :q where id = :id and giacenza >= :q2');
    Db.Param('q', FCarrello.Riga(Indice).Quanti);
    Db.Param('q2', FCarrello.Riga(Indice).Quanti);
    Db.Param('id', FCarrello.Riga(Indice).Id);
    if Db.Execute <> 1 then
      raise EGiacenzaFinita.Create(FCarrello.Riga(Indice).Nome);
  end;
  Db.Prepare(BASE, 'insert into ordini (creato, stato, nome, cognome, email, telefono, indirizzo, cap, citta, provincia, paese, note, ' +
    'spedizione, spedizione_cent, pagamento, supplemento_cent, merce_cent, totale_cent) values ' +
    '(:creato, :stato, :nome, :cognome, :email, :telefono, :indirizzo, :cap, :citta, :provincia, :paese, :note, ' +
    ':sped, :spedc, :pag, :supp, :merce, :tot)');
  Db.Param('creato', FormatDateTime('yyyy-mm-dd hh:nn', Now));
  Db.Param('stato', Stato);
  for Indice := 0 to High(CAMPI) do
    Db.Param(CAMPI[Indice], FDati.Value(CAMPI[Indice]));
  Db.Param('sped', FSpedizione);
  Db.Param('spedc', FSpedizioneCent);
  Db.Param('pag', FModo);
  Db.Param('supp', Supplemento);
  Db.Param('merce', FCarrello.Subtotale);
  Db.Param('tot', FCarrello.Subtotale + FSpedizioneCent + Supplemento);
  Db.Execute;
  IdOrdine := Db.LastId(BASE);
  FCodice := 'BT' + FormatDateTime('yyyy', Now) + '-' + Format('%.5d', [IdOrdine]);
  Db.Prepare(BASE, 'update ordini set codice = :c where id = :id');
  Db.Param('c', FCodice);
  Db.Param('id', IdOrdine);
  Db.Execute;
  for Indice := 0 to FCarrello.Conta - 1 do
  begin
    Db.Prepare(BASE, 'insert into ordini_righe (ordine_id, prodotto_id, nome, quanti, prezzo_cent) values (:o, :p, :n, :q, :c)');
    Db.Param('o', IdOrdine);
    Db.Param('p', FCarrello.Riga(Indice).Id);
    Db.Param('n', FCarrello.Riga(Indice).Nome);
    Db.Param('q', FCarrello.Riga(Indice).Quanti);
    Db.Param('c', FCarrello.Riga(Indice).Prezzo);
    Db.Execute;
  end;
end;

function TOrdineDao.Trova(const Codice: string; Ordine: TOrdine): Boolean;
var
  IdOrdine: Integer;
  Recapito: string;
begin
  Db.Prepare(BASE, 'select o.*, coalesce(p.nome, o.paese) as paese_nome from ordini o left join paesi p on p.codice = o.paese where o.codice = :c');
  Db.Param('c', Codice);
  Result := not Db.EOF;
  if not Result then
    Exit;
  IdOrdine := Db.FieldInt('id');
  { codice, stato, email, spedizione, pagamento e gli importi: colonne con il nome delle proprietà }
  MapRow(Ordine);
  Ordine.Destinatario := Db.Field('nome') + ' ' + Db.Field('cognome');
  Recapito := Db.Field('indirizzo') + ', ' + Db.Field('cap') + ' ' + Db.Field('citta');
  if Db.Field('provincia') <> '' then
    Recapito := Recapito + ' (' + Db.Field('provincia') + ')';
  Ordine.Recapito := Recapito + ', ' + Db.Field('paese_nome');
  Db.Prepare(BASE, 'select nome, quanti, prezzo_cent from ordini_righe where ordine_id = :o order by id');
  Db.Param('o', IdOrdine);
  while not Db.EOF do
  begin
    Ordine.AggiungiRiga(Db.Field('nome'), Db.FieldInt('quanti'), Db.FieldInt('quanti') * Db.FieldInt('prezzo_cent'));
    Db.Next;
  end;
end;

function TOrdineDao.Quanti: Integer;
begin
  Db.Prepare(BASE, 'select count(*) as n from ordini where codice is not null');
  Result := Db.FieldInt('n');
end;

function TOrdineDao.Elenco(const Colonna: string; Discendente: Boolean; Salta, Righe: Integer): TObjectList;
var
  Ordinamento: string;
  Ordine: TOrdine;
begin
  if Colonna = 'codice' then
    Ordinamento := 'id'
  else if Colonna = 'stato' then
    Ordinamento := 'stato'
  else if Colonna = 'totale' then
    Ordinamento := 'totale_cent'
  else
    Ordinamento := 'creato';
  if Discendente then
    Ordinamento := Ordinamento + ' desc';
  Result := TObjectList.Create(True);
  try
    Db.Prepare(BASE, 'select codice, creato, stato, nome, cognome, totale_cent from ordini where codice is not null ' +
      'order by ' + Ordinamento + ', id limit :n offset :da');
    Db.Param('n', Righe);
    Db.Param('da', Salta);
    while not Db.EOF do
    begin
      Ordine := TOrdine.Create;
      Result.Add(Ordine);
      MapRow(Ordine);
      Ordine.Destinatario := Db.Field('nome') + ' ' + Db.Field('cognome');
      Db.Next;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TOrdineDao.CambiaStato(const Codice, Stato: string): Boolean;
begin
  Db.Prepare(BASE, 'update ordini set stato = :s where codice = :c');
  Db.Param('s', Stato);
  Db.Param('c', Codice);
  Result := Db.Execute = 1;
end;

end.
