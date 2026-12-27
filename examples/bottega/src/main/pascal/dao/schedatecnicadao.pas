{ Le caratteristiche di un prodotto, scritte dall'area riservata. Nessun SQL: la scheda si prende
  dalla sessione (Find), la sua lista si carica quando serve (Need), si cambia la lista come una lista
  qualsiasi, e alla fine della transazione la sessione scrive ciò che serve. Il legame è dichiarato
  nel file del sito con cascade="save" orphans="delete": una voce cambiata è una update delle sole
  colonne cambiate, una voce nuova una insert, una voce tolta dalla lista una delete. È l'esempio
  di cascata del sito (in Hibernate: una collezione con cascade="all-delete-orphan"). }
unit schedatecnicadao;

interface

uses
  SysUtils, Generics.Collections, pspbean, pspdao, psporm, schedatecnicamodel, schedamodel;

type
  { Le etichette: un DAO generico e nient'altro, più «quella con questo nome, o una nuova». }
  TEtichettaDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  public
    { L'etichetta con quel nome, seguita dalla sessione; se non c'è la crea (una riga nuova). }
    function ConNome(const Nome: string): TEtichetta;
  end;

  TSchedaTecnicaDao = class(TPspEntityDao)
  private
    FEtichette: TEtichettaDao;
    { i nomi che RiscriviEtichette deve mettere nella lista }
    FNomiEtichette: TList<String>;
    procedure RiscriviEtichette;
    { La scheda di quel prodotto, seguita dalla sessione, con la lista delle etichette caricata. }
    function CaricaEtichette(ProdottoId: Int): TSchedaTecnica;
    { ciò che Riscrivi deve scrivere: InTransaction chiama un metodo senza parametri }
    FScheda: TSchedaTecnica;
    FNomi, FValori: TList<String>;
    procedure Riscrivi;
    { La scheda di quel prodotto, seguita dalla sessione, con la lista caricata; nil se il prodotto non c'è. }
    function Carica(ProdottoId: Int): TSchedaTecnica;
  protected
    function NewEntity: TPspBean; override;
  public
    { Le caratteristiche di un prodotto nella sua scheda del negozio, nell'ordine in cui si mostrano:
      una query con un nome (context.xml) che dà solo nome e valore. }
    procedure Caratteristiche(Scheda: TScheda);
    { Le caratteristiche come le scrive chi amministra: una per riga, «Nome: valore». }
    function Testo(ProdottoId: Int): string;
    { Le riscrive da quel testo: le righe vuote non contano, ciò che sta prima dei primi due punti
      è il nome. Tutte o nessuna. }
    procedure Scrivi(ProdottoId: Int; const Testo: string);
    { Le etichette del prodotto come le scrive chi amministra: i nomi separati da virgole. }
    function TestoEtichette(ProdottoId: Int): string;
    { I nomi delle etichette del prodotto, in ordine. }
    function NomiEtichette(ProdottoId: Int): TList<String>;
    { I numeri dei prodotti che portano quell'etichetta, in ordine di nome del prodotto: la query
      «conEtichetta» del file del sito, che sceglie valori (select) attraverso il legame. }
    function ConEtichetta(const Nome: string): TList<Int>;
    { Le riscrive da quel testo: nomi in minuscolo, senza doppioni; un nome mai visto è
      un'etichetta nuova. Il DAO cambia solo la lista: le righe della tabella di mezzo le aggiunge
      e le toglie la sessione (il legame molti a molti). Tutte o nessuna. }
    procedure ScriviEtichette(ProdottoId: Int; const Testo: string);
  published
    { il DAO delle etichette: lo mette qui il motore (context.xml) }
    property Etichette: TEtichettaDao read FEtichette write FEtichette;
  end;

implementation

function TEtichettaDao.NewEntity: TPspBean;
begin
  Result := TEtichetta.Create();
end;

function TEtichettaDao.ConNome(const Nome: string): TEtichetta;
begin
  Result := TEtichetta(QueryFirst(TPspExample.Create(nil).WhereText('Nome', pcEqual, Nome)));
  if Result <> nil then
    Exit;
  Result := TEtichetta.Create();
  Result.Nome := Nome;
  Persist(Result);
end;

function TSchedaTecnicaDao.CaricaEtichette(ProdottoId: Int): TSchedaTecnica;
begin
  Result := TSchedaTecnica(Find(ProdottoId));
  if Result = nil then
    Exit;
  { solo se non c'è già: la sessione ricorda che cosa ha caricato, anche una lista trovata vuota }
  Need(Result, 'Etichette');
  if Result.Etichette = nil then
    Result.Etichette := TList<TEtichetta>.Create();
end;

function TSchedaTecnicaDao.NomiEtichette(ProdottoId: Int): TList<String>;
var
  Scheda: TSchedaTecnica;
  Indice: Int;
begin
  Result := TList<String>.Create();
  Scheda := CaricaEtichette(ProdottoId);
  if Scheda = nil then
    Exit;
  for Indice := 0 to Scheda.Etichette.Count - 1 do
    Result.Add(Scheda.Etichette[Indice].Nome);
end;

function TSchedaTecnicaDao.TestoEtichette(ProdottoId: Int): string;
var
  Nomi: TList<String>;
  Indice: Int;
begin
  Result := '';
  Nomi := NomiEtichette(ProdottoId);
  for Indice := 0 to Nomi.Count - 1 do
  begin
    if Indice > 0 then
      Result := Result + ', ';
    Result := Result + Nomi[Indice];
  end;
end;

function TSchedaTecnicaDao.ConEtichetta(const Nome: string): TList<Int>;
var
  Righe: TList<TPspRow>;
  Indice: Int;
begin
  Result := TList<Int>.Create();
  Righe := TList<TPspRow>.Create();
  NamedQuery('conEtichetta').SetText('nome', Nome).Rows(Righe);
  for Indice := 0 to Righe.Count - 1 do
    Result.Add(Int(Righe[Indice].AsInteger(0)));
end;

procedure TSchedaTecnicaDao.ScriviEtichette(ProdottoId: Int; const Testo: string);
var
  Resto, Nome: string;
  Virgola: Int;
begin
  FScheda := CaricaEtichette(ProdottoId);
  if FScheda = nil then
    Exit;
  FNomiEtichette := TList<String>.Create();
  Resto := Testo;
  while Resto <> '' do
  begin
    Virgola := Pos(',', Resto);
    if Virgola < 0 then
    begin
      Nome := Resto;
      Resto := '';
    end
    else
    begin
      Nome := Copy(Resto, 0, Virgola);
      Resto := Copy(Resto, Virgola + 1, Length(Resto) - Virgola - 1);
    end;
    Nome := LowerCase(Trim(Nome));
    if (Nome <> '') and (FNomiEtichette.IndexOf(Nome) < 0) then
      FNomiEtichette.Add(Nome);
  end;
  InTransaction(Plan().Database, @RiscriviEtichette);
end;

{ Dentro la transazione la lista diventa quella voluta: alla conferma la sessione confronta con ciò
  che aveva letto, e scrive nella tabella di mezzo una riga per chi è entrato, ne toglie una per chi
  è uscito. Le etichette che restano senza prodotti restano nella loro tabella. }
procedure TSchedaTecnicaDao.RiscriviEtichette;
var
  Indice: Int;
begin
  FScheda.Etichette.Clear();
  for Indice := 0 to FNomiEtichette.Count - 1 do
    FScheda.Etichette.Add(Etichette.ConNome(FNomiEtichette[Indice]));
end;

function TSchedaTecnicaDao.NewEntity: TPspBean;
begin
  Result := TSchedaTecnica.Create();
end;

function TSchedaTecnicaDao.Carica(ProdottoId: Int): TSchedaTecnica;
begin
  Result := TSchedaTecnica(Find(ProdottoId));
  if Result = nil then
    Exit;
  { solo se non c'è già: la sessione ricorda che cosa ha caricato, anche una lista trovata vuota }
  Need(Result, 'Voci');
  if Result.Voci = nil then
    Result.Voci := TList<TCaratteristica>.Create();
end;

procedure TSchedaTecnicaDao.Caratteristiche(Scheda: TScheda);
var
  Righe: TList<TPspRow>;
  Indice: Int;
begin
  Scheda.SvuotaDati();
  Righe := TList<TPspRow>.Create();
  Session().NamedQuery('TCaratteristica', 'diProdotto').SetInteger('prodotto', Scheda.Prodotto().Id).Rows(Righe);
  for Indice := 0 to Righe.Count - 1 do
    Scheda.AggiungiDato(Righe[Indice].AsText(0), Righe[Indice].AsText(1));
end;

function TSchedaTecnicaDao.Testo(ProdottoId: Int): string;
var
  Scheda: TSchedaTecnica;
  Indice: Int;
begin
  Result := '';
  Scheda := Carica(ProdottoId);
  if Scheda = nil then
    Exit;
  for Indice := 0 to Scheda.Voci.Count - 1 do
  begin
    if Indice > 0 then
      Result := Result + #10;
    Result := Result + Scheda.Voci[Indice].Nome + ': ' + Scheda.Voci[Indice].Valore;
  end;
end;

procedure TSchedaTecnicaDao.Scrivi(ProdottoId: Int; const Testo: string);
var
  Resto, Riga: string;
  Fine, DuePunti: Int;
begin
  FScheda := Carica(ProdottoId);
  if FScheda = nil then
    Exit;
  FNomi := TList<String>.Create();
  FValori := TList<String>.Create();
  Resto := Testo;
  while Resto <> '' do
  begin
    Fine := Pos(#10, Resto);
    if Fine < 0 then
    begin
      Riga := Resto;
      Resto := '';
    end
    else
    begin
      Riga := Copy(Resto, 0, Fine);
      Resto := Copy(Resto, Fine + 1, Length(Resto) - Fine - 1);
    end;
    { Trim toglie anche il ritorno a capo dei moduli (CR LF) }
    Riga := Trim(Riga);
    if Riga = '' then
      Continue;
    DuePunti := Pos(':', Riga);
    if DuePunti < 0 then
    begin
      FNomi.Add(Riga);
      FValori.Add('');
    end
    else
    begin
      FNomi.Add(Trim(Copy(Riga, 0, DuePunti)));
      FValori.Add(Trim(Copy(Riga, DuePunti + 1, Length(Riga) - DuePunti - 1)));
    end;
  end;
  InTransaction(Plan().Database, @Riscrivi);
end;

{ Dentro la transazione si cambia solo la lista: a scrivere è la sessione, alla conferma. }
procedure TSchedaTecnicaDao.Riscrivi;
var
  Indice: Int;
  Voce: TCaratteristica;
begin
  for Indice := 0 to FNomi.Count - 1 do
  begin
    if Indice < FScheda.Voci.Count then
      Voce := FScheda.Voci[Indice]
    else
    begin
      { una voce nuova: la chiave la dà la base, il prodotto lo mette la sessione }
      Voce := TCaratteristica.Create();
      FScheda.Voci.Add(Voce);
    end;
    Voce.Ordine := Indice + 1;
    Voce.Nome := FNomi[Indice];
    Voce.Valore := FValori[Indice];
  end;
  { quelle di troppo escono dalla lista: sono righe da togliere (orphans="delete") }
  while FScheda.Voci.Count > FNomi.Count do
    FScheda.Voci.Delete(FScheda.Voci.Count - 1);
end;

end.
