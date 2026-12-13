{ Gli ordini: crearne uno, rileggerlo. }
unit ordinedao;

interface

uses
  SysUtils, Generics.Collections, pspformat, pspform, basedao, carrellomodel, ordinemodel;

type
  { Un prodotto del carrello non basta più: l'ordine non si può creare. }
  EGiacenzaFinita = class(Exception);

  TOrdineDao = class(TBaseDao)
  private
    { ciò che Scrivi deve scrivere: InTransaction chiama un metodo senza parametri }
    FCarrello: TCarrello;
    FDati: TPspForm;
    FSpedizione, FModo, FCodice: string;
    FSpedizioneCent: Int;
    procedure Scrivi;
  public
    { Crea l'ordine in una transazione, scalando le giacenze solo se bastano. Restituisce il
      codice dell'ordine, oppure '' se nel frattempo un prodotto è finito (nulla è stato scritto). }
    function Crea(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string;
      SpedizioneCent: Int; const Modo: string): string;
    { Riempie Ordine con l'ordine che ha quel codice. Falso se non c'è. }
    function Trova(const Codice: string; Ordine: TOrdine): Boolean;
    { Per l'amministrazione: quanti sono, una pagina dell'elenco (oggetti TOrdine senza righe:
      la lista è di chi chiama), e il cambio di stato. Colonna è una fra codice, creato,
      stato, totale: ogni altra parola diventa creato. }
    function Quanti: Int;
    function Elenco(const Colonna: string; Discendente: Boolean; Salta, Righe: Int): TList<TOrdine>;
    function CambiaStato(const Codice, Stato: string): Boolean;
  end;

implementation

uses
  modelbase;

function TOrdineDao.Crea(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string;
  SpedizioneCent: Int; const Modo: string): string;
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
  Indice, Supplemento, IdOrdine: Int;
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
    Db().Prepare(BASE, 'update prodotti set giacenza = giacenza - :q where id = :id and giacenza >= :q2');
    Db().ParamInteger('q', FCarrello.Riga(Indice).Quanti);
    Db().ParamInteger('q2', FCarrello.Riga(Indice).Quanti);
    Db().ParamInteger('id', FCarrello.Riga(Indice).Id);
    if Db().Execute() <> 1 then
      raise EGiacenzaFinita.Create(FCarrello.Riga(Indice).Nome);
  end;
  Db().Prepare(BASE, 'insert into ordini (creato, stato, nome, cognome, email, telefono, indirizzo, cap, citta, provincia, paese, note, ' +
    'spedizione, spedizione_cent, pagamento, supplemento_cent, merce_cent, totale_cent) values ' +
    '(:creato, :stato, :nome, :cognome, :email, :telefono, :indirizzo, :cap, :citta, :provincia, :paese, :note, ' +
    ':sped, :spedc, :pag, :supp, :merce, :tot)');
  Db().ParamText('creato', PspFormatDateTime('yyyy-mm-dd hh:nn', PspNow()));
  Db().ParamText('stato', Stato);
  for Indice := 0 to High(CAMPI) do
    Db().ParamText(CAMPI[Indice], FDati.Value(CAMPI[Indice]));
  Db().ParamText('sped', FSpedizione);
  Db().ParamInteger('spedc', FSpedizioneCent);
  Db().ParamText('pag', FModo);
  Db().ParamInteger('supp', Supplemento);
  Db().ParamInteger('merce', FCarrello.Subtotale);
  Db().ParamInteger('tot', FCarrello.Subtotale + FSpedizioneCent + Supplemento);
  Db().Execute();
  IdOrdine := Int(Db().LastId(BASE));
  FCodice := 'BT' + PspFormatDateTime('yyyy', PspNow()) + '-' + Format('%.5d', [IdOrdine]);
  Db().Prepare(BASE, 'update ordini set codice = :c where id = :id');
  Db().ParamText('c', FCodice);
  Db().ParamInteger('id', IdOrdine);
  Db().Execute();
  for Indice := 0 to FCarrello.Conta - 1 do
  begin
    Db().Prepare(BASE, 'insert into ordini_righe (ordine_id, prodotto_id, nome, quanti, prezzo_cent) values (:o, :p, :n, :q, :c)');
    Db().ParamInteger('o', IdOrdine);
    Db().ParamInteger('p', FCarrello.Riga(Indice).Id);
    Db().ParamText('n', FCarrello.Riga(Indice).Nome);
    Db().ParamInteger('q', FCarrello.Riga(Indice).Quanti);
    Db().ParamInteger('c', FCarrello.Riga(Indice).Prezzo);
    Db().Execute();
  end;
end;

function TOrdineDao.Trova(const Codice: string; Ordine: TOrdine): Boolean;
var
  IdOrdine: Int;
  Recapito: string;
begin
  Db().Prepare(BASE, 'select o.*, coalesce(p.nome, o.paese) as paese_nome from ordini o left join paesi p on p.codice = o.paese where o.codice = :c');
  Db().ParamText('c', Codice);
  Result := not Db().EOF();
  if not Result then
    Exit;
  IdOrdine := Int(Db().FieldInt('id'));
  { codice, stato, email, spedizione, pagamento e gli importi: colonne con il nome delle proprietà }
  MapRow(Ordine);
  Ordine.Destinatario := Db().Field('nome') + ' ' + Db().Field('cognome');
  Recapito := Db().Field('indirizzo') + ', ' + Db().Field('cap') + ' ' + Db().Field('citta');
  if Db().Field('provincia') <> '' then
    Recapito := Recapito + ' (' + Db().Field('provincia') + ')';
  Ordine.Recapito := Recapito + ', ' + Db().Field('paese_nome');
  Db().Prepare(BASE, 'select nome, quanti, prezzo_cent from ordini_righe where ordine_id = :o order by id');
  Db().ParamInteger('o', IdOrdine);
  while not Db().EOF() do
  begin
    Ordine.AggiungiRiga(Db().Field('nome'), Int(Db().FieldInt('quanti')), Int(Db().FieldInt('quanti')) * Int(Db().FieldInt('prezzo_cent')));
    Db().Next();
  end;
end;

function TOrdineDao.Quanti: Int;
begin
  Db().Prepare(BASE, 'select count(*) as n from ordini where codice is not null');
  Result := Int(Db().FieldInt('n'));
end;

function TOrdineDao.Elenco(const Colonna: string; Discendente: Boolean; Salta, Righe: Int): TList<TOrdine>;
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
  Result := TList<TOrdine>.Create();
  begin
    Db().Prepare(BASE, 'select codice, creato, stato, nome, cognome, totale_cent from ordini where codice is not null ' +
      'order by ' + Ordinamento + ', id limit :n offset :da');
    Db().ParamInteger('n', Righe);
    Db().ParamInteger('da', Salta);
    while not Db().EOF() do
    begin
      Ordine := TOrdine.Create();
      Result.Add(Ordine);
      MapRow(Ordine);
      Ordine.Destinatario := Db().Field('nome') + ' ' + Db().Field('cognome');
      Db().Next();
    end;
  end;
end;

function TOrdineDao.CambiaStato(const Codice, Stato: string): Boolean;
begin
  Db().Prepare(BASE, 'update ordini set stato = :s where codice = :c');
  Db().ParamText('s', Stato);
  Db().ParamText('c', Codice);
  Result := Db().Execute() = 1;
end;

end.
