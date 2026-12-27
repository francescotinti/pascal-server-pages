{ Gli ordini: crearne uno, rileggerlo, cambiarne lo stato. Letture e scritture sono dell'ORM (TOrdine è un'entità, le sue righe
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
var
  Indice, Supplemento, IdOrdine: Int;
  Stato: string;
  Ordine: TOrdine;
  Voce: TRigaOrdine;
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
  { le giacenze scendono solo se bastano: due clienti non comprano lo stesso ultimo pezzo. Resta
    una update scritta: «scendi se basta» è una sola istruzione, leggere e poi scrivere no }
  for Indice := 0 to FCarrello.Conta - 1 do
  begin
    Db().Prepare(BASE, 'update prodotti set giacenza = giacenza - :q where id = :id and giacenza >= :q2');
    Db().ParamInteger('q', FCarrello.Riga(Indice).Quanti);
    Db().ParamInteger('q2', FCarrello.Riga(Indice).Quanti);
    Db().ParamInteger('id', FCarrello.Riga(Indice).Id);
    if Db().Execute() <> 1 then
      raise EGiacenzaFinita.Create(FCarrello.Riga(Indice).Nome);
  end;
  { l'ordine e le sue righe sono oggetti dati alla sessione (in Hibernate: persist, con la cascata
    sulla lista): la riga dell'ordine nasce subito e dà il numero, le righe e il codice si scrivono
    alla conferma della transazione }
  Ordine := TOrdine.Create();
  Ordine.Creato := Adesso();
  Ordine.Stato := Stato;
  Ordine.Nome := FDati.Value('nome');
  Ordine.Cognome := FDati.Value('cognome');
  Ordine.Email := FDati.Value('email');
  Ordine.Telefono := FDati.Value('telefono');
  Ordine.Indirizzo := FDati.Value('indirizzo');
  Ordine.Cap := FDati.Value('cap');
  Ordine.Citta := FDati.Value('citta');
  Ordine.Provincia := FDati.Value('provincia');
  Ordine.Paese := FDati.Value('paese');
  Ordine.Note := FDati.Value('note');
  Ordine.Spedizione := FSpedizione;
  Ordine.SpedizioneCent := FSpedizioneCent;
  Ordine.Pagamento := FModo;
  Ordine.SupplementoCent := Supplemento;
  Ordine.MerceCent := FCarrello.Subtotale;
  Ordine.TotaleCent := FCarrello.Subtotale + FSpedizioneCent + Supplemento;
  Ordine.Voci := TList<TRigaOrdine>.Create();
  for Indice := 0 to FCarrello.Conta - 1 do
  begin
    Voce := TRigaOrdine.Create();
    Voce.ProdottoId := FCarrello.Riga(Indice).Id;
    Voce.Nome := FCarrello.Riga(Indice).Nome;
    Voce.Quanti := FCarrello.Riga(Indice).Quanti;
    Voce.PrezzoCent := FCarrello.Riga(Indice).Prezzo;
    Ordine.Voci.Add(Voce);
  end;
  IdOrdine := Int(Session().Persist(Ordine));
  FCodice := 'BT' + IntToStr(Oggi().Year) + '-' + Format('%.5d', [IdOrdine]);
  Ordine.Codice := FCodice;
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
var
  Ordine: TOrdine;
begin
  Ordine := TOrdine(Session().CreateQuery('from TOrdine o where o.Codice = :codice').SetText('codice', Codice).First());
  Result := Ordine <> nil;
  if not Result then
    Exit;
  { l'oggetto è seguito: Flush scrive la sola colonna cambiata }
  Ordine.Stato := Stato;
  Session().Flush();
end;

end.
