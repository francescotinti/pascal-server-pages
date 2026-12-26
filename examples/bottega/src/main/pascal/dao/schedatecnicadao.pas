{ Le caratteristiche di un prodotto, scritte dall'area riservata. Nessun SQL: la scheda si prende
  dalla sessione (Find), la sua lista si carica (LoadChildren), si cambia la lista come una lista
  qualsiasi, e alla fine della transazione la sessione scrive ciò che serve. Il legame è dichiarato
  nel file del sito con cascade="save" orphans="delete": una voce cambiata è una update delle sole
  colonne cambiate, una voce nuova una insert, una voce tolta dalla lista una delete. È l'esempio
  di cascata del sito (in Hibernate: una collezione con cascade="all-delete-orphan"). }
unit schedatecnicadao;

interface

uses
  SysUtils, Generics.Collections, pspbean, pspdao, psporm, schedatecnicamodel;

type
  TSchedaTecnicaDao = class(TPspEntityDao)
  private
    { ciò che Riscrivi deve scrivere: InTransaction chiama un metodo senza parametri }
    FScheda: TSchedaTecnica;
    FNomi, FValori: TList<String>;
    procedure Riscrivi;
    { La scheda di quel prodotto, seguita dalla sessione, con la lista caricata; nil se il prodotto non c'è. }
    function Carica(ProdottoId: Int): TSchedaTecnica;
  protected
    function NewEntity: TPspBean; override;
  public
    { Le caratteristiche come le scrive chi amministra: una per riga, «Nome: valore». }
    function Testo(ProdottoId: Int): string;
    { Le riscrive da quel testo: le righe vuote non contano, ciò che sta prima dei primi due punti
      è il nome. Tutte o nessuna. }
    procedure Scrivi(ProdottoId: Int; const Testo: string);
  end;

implementation

function TSchedaTecnicaDao.NewEntity: TPspBean;
begin
  Result := TSchedaTecnica.Create();
end;

function TSchedaTecnicaDao.Carica(ProdottoId: Int): TSchedaTecnica;
begin
  Result := TSchedaTecnica(Find(ProdottoId));
  if Result = nil then
    Exit;
  { una volta per richiesta: una lista già piena non si ricarica }
  if (Result.Voci = nil) or (Result.Voci.Count = 0) then
    LoadChildren(Result, 'Voci');
  if Result.Voci = nil then
    Result.Voci := TList<TCaratteristica>.Create();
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
