{ Gli ordini: crearne uno, rileggerlo, cambiarne lo stato. Letture e scritture sono dell'ORM (TOrdine è un'entità, le sue righe
  un legame): un ordine intero arriva con le righe e col suo paese (join fetch), l'elenco dell'area è la pagina di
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
  protected
    { Scala le giacenze, scrive l'ordine con le sue righe e ne dà il codice: tutto o niente. La
      transazione è del motore (in Spring: @Transactional): un'eccezione, EGiacenzaFinita compresa,
      annulla ciò che era stato scritto ed esce a chi ha chiamato. }
    [Transactional]
    function Scrivi(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string;
      SpedizioneCent: Int; const Modo: string): string; virtual;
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
    function CambiaStato(const Codice: string; Stato: TStatoOrdine): Boolean;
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
  try
    { tutto o niente: se Scrivi solleva un'eccezione, la sua transazione è annullata e l'eccezione arriva qui }
    Result := Scrivi(Carrello, Dati, Spedizione, SpedizioneCent, Modo);
  except
    on E: EGiacenzaFinita do
      Result := '';
  end;
end;

function TOrdineDao.Scrivi(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string;
  SpedizioneCent: Int; const Modo: string): string;
var
  Indice, Supplemento, IdOrdine: Int;
  Stato: TStatoOrdine;
  Ordine: TOrdine;
  Voce: TRigaOrdine;
begin
  Supplemento := 0;
  if Modo = 'contrassegno' then
    Supplemento := CONTRASSEGNO_CENT;
  if Modo = 'carta' then
    Stato := soPagato
  else if Modo = 'bonifico' then
    Stato := soAttesaBonifico
  else
    Stato := soAllaConsegna;
  { le giacenze scendono solo se bastano: due clienti non comprano lo stesso ultimo pezzo. È un
    update del linguaggio di query, non un oggetto cambiato: «scendi se basta» è una sola
    istruzione, leggere e poi scrivere no. Execute dice quante righe ha cambiato }
  for Indice := 0 to Carrello.Conta - 1 do
    if Session().CreateQuery('update TProdotto p set p.Giacenza = p.Giacenza - :quanti where p.id = :id and p.Giacenza >= :quanti')
        .SetInteger('quanti', Carrello.Riga(Indice).Quanti).SetInteger('id', Carrello.Riga(Indice).Id).Execute() <> 1 then
      raise EGiacenzaFinita.Create(Carrello.Riga(Indice).Nome);
  { l'ordine e le sue righe sono oggetti dati alla sessione (in Hibernate: persist, con la cascata
    sulla lista): la riga dell'ordine nasce subito e dà il numero, le righe e il codice si scrivono
    alla conferma della transazione }
  Ordine := TOrdine.Create();
  Ordine.Creato := Adesso();
  Ordine.Stato := Stato;
  Ordine.Nome := Dati.Value('nome');
  Ordine.Cognome := Dati.Value('cognome');
  Ordine.Email := Dati.Value('email');
  Ordine.Telefono := Dati.Value('telefono');
  Ordine.Indirizzo := Dati.Value('indirizzo');
  Ordine.Cap := Dati.Value('cap');
  Ordine.Citta := Dati.Value('citta');
  Ordine.Provincia := Dati.Value('provincia');
  Ordine.Paese := Dati.Value('paese');
  Ordine.Note := Dati.Value('note');
  Ordine.Spedizione := Spedizione;
  Ordine.SpedizioneCent := SpedizioneCent;
  Ordine.Pagamento := Modo;
  Ordine.SupplementoCent := Supplemento;
  Ordine.MerceCent := Carrello.Subtotale;
  Ordine.TotaleCent := Carrello.Subtotale + SpedizioneCent + Supplemento;
  Ordine.Voci := TList<TRigaOrdine>.Create();
  for Indice := 0 to Carrello.Conta - 1 do
  begin
    Voce := TRigaOrdine.Create();
    Voce.ProdottoId := Carrello.Riga(Indice).Id;
    Voce.Nome := Carrello.Riga(Indice).Nome;
    Voce.Quanti := Carrello.Riga(Indice).Quanti;
    Voce.PrezzoCent := Carrello.Riga(Indice).Prezzo;
    Ordine.Voci.Add(Voce);
  end;
  IdOrdine := Int(Session().Persist(Ordine));
  Result := 'BT' + IntToStr(Oggi().Year) + '-' + Format('%.5d', [IdOrdine]);
  Ordine.Codice := Result;
end;

function TOrdineDao.Trova(const Codice: string): TOrdine;
begin
  Result := TOrdine(Session().CreateQuery('from TOrdine o left join fetch o.Voci left join fetch o.Nazione where o.Codice = :codice')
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

function TOrdineDao.CambiaStato(const Codice: string; Stato: TStatoOrdine): Boolean;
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
