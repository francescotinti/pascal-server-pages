{ Gli ordini: crearne uno, rileggerlo. Le letture sono dell'ORM (TOrdine è un'entità, le sue righe
  un legame): un ordine intero arriva con le righe (join fetch), l'elenco dell'area è la pagina di
  una tabella (FindForTable). }
unit ordinedao;

interface

uses
  SysUtils, Generics.Collections, DateUtils, pspbean, pspform, pspdao, psporm, psptable, basedao, carrellomodel, ordinemodel;

type
  { Un prodotto del carrello non basta più: l'ordine non si può creare. }
  EGiacenzaFinita = class(Exception);

  TOrdineDao = class(TPspEntityDao)
  private
    function Oggi: TDate;
    function Adesso: TDateTime;
    { ciò che Scrivi deve scrivere: InTransaction chiama un metodo senza parametri }
    FCarrello: TCarrello;
    FDati: TPspForm;
    FSpedizione, FModo, FCodice: string;
    FSpedizioneCent: Int;
    procedure Scrivi;
  protected
    function NewEntity: TPspBean; override;
    { le colonne della tabella dell'area hanno nomi loro: qui la proprietà che le ordina }
    function SortProperty(const Column: string): string; override;
  public
    { Crea l'ordine in una transazione, scalando le giacenze solo se bastano. Restituisce il
      codice dell'ordine, oppure '' se nel frattempo un prodotto è finito (nulla è stato scritto). }
    function Crea(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string;
      SpedizioneCent: Int; const Modo: string): string;
    { L'ordine che ha quel codice, con le sue righe; nil se non c'è. }
    function Trova(const Codice: string): TOrdine;
    { Per l'amministrazione: una pagina per la tabella dell'area, che ha già letto la richiesta
      (oggetti TOrdine senza righe; il totale va nella tabella), e il cambio di stato. }
    procedure PerTabella(Tabella: TPspTable; Righe: TList<TPspBean>);
    function CambiaStato(const Codice, Stato: string): Boolean;
  end;

implementation

uses
  modelbase;

function TOrdineDao.NewEntity: TPspBean;
begin
  Result := TOrdine.Create();
end;

function TOrdineDao.Oggi: TDate;
begin
  Result := LocalNow(SystemOffset()).Date;
end;

function TOrdineDao.Adesso: TDateTime;
begin
  { senza frazioni di secondo: nella base resta «2026-12-19 18:05:09» }
  Result := LocalNow(SystemOffset());
  Result.Time.Nanosecond := 0;
end;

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
  Db().ParamDateTime('creato', Adesso());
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
  FCodice := 'BT' + IntToStr(Oggi().Year) + '-' + Format('%.5d', [IdOrdine]);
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

function TOrdineDao.Trova(const Codice: string): TOrdine;
begin
  Result := TOrdine(Session().CreateQuery('from TOrdine o left join fetch o.Voci where o.Codice = :codice')
    .SetText('codice', Codice).First());
end;

function TOrdineDao.SortProperty(const Column: string): string;
begin
  if Column = 'codice' then
    Result := 'Id'
  else if Column = 'stato' then
    Result := 'Stato'
  else if Column = 'totale' then
    Result := 'TotaleCent'
  else
    Result := 'Creato';
end;

procedure TOrdineDao.PerTabella(Tabella: TPspTable; Righe: TList<TPspBean>);
begin
  { un ordine senza codice non è mai stato concluso }
  FindForTable(TPspExample.Create(nil).WhereNotNull('Codice').OrderBy('Id'), Tabella, Righe);
end;

function TOrdineDao.CambiaStato(const Codice, Stato: string): Boolean;
begin
  Db().Prepare(BASE, 'update ordini set stato = :s where codice = :c');
  Db().ParamText('s', Stato);
  Db().ParamText('c', Codice);
  Result := Db().Execute() = 1;
end;

end.
