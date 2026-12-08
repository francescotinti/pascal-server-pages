<%!
{ Tipi, variabili e funzioni comuni a tutte le pagine dell'emporio.
  Prezzi e costi sono interi in centesimi, IVA inclusa. La base si chiama "emporio". }
const
  BASE = 'emporio';
  IVA = 22;
  PER_PAGINA = 9;
  CONTRASSEGNO_CENT = 390;
  { prezzo in vigore oggi: quello d'offerta se oggi cade nel periodo dell'offerta (parametro :oggi) }
  PREZZO_ORA = 'case when p.prezzo_offerta is not null and :oggi between p.offerta_dal and p.offerta_al then p.prezzo_offerta else p.prezzo end';
  ISOLE = ' AG CL CT EN ME PA RG SR TP CA NU OR SS SU ';

var
  Titolo: string;
  { indirizzo ufficiale della pagina, per i motori di ricerca: se non è vuoto va nella testata }
  Canonico: string;
  { categorie, caricate dalla testata }
  CatN: Integer;
  CatId: array of Integer;
  CatSlug, CatNome: array of string;
  { carrello e lista dei desideri, letti dalla sessione }
  CarN: Integer;
  CarId, CarQ: array of Integer;
  DesN: Integer;
  DesId: array of Integer;
  { righe del carrello con i dati presi dalla base }
  RigN, Subtotale, PesoTot: Integer;
  RigId, RigQ, RigPrezzo, RigGiac: array of Integer;
  RigUrl: array of string;
  RigNome: array of string;
  { tariffe di spedizione per la zona del cliente }
  TarN: Integer;
  TarCod, TarNome, TarDescr: array of string;
  TarCosto, TarGiorni: array of Integer;

function H(const S: string): string;
begin
  Result := Server.HTMLEncode(S);
end;

function Due(N: Integer): string;
begin
  if N < 10 then Result := '0' + IntToStr(N) else Result := IntToStr(N);
end;

{ 123456 -> "1.234,56 €" }
function Euro(C: Integer): string;
begin
  Result := FormatMoney(C, ',', '.') + ' €';
end;

{ Dove porta il collegamento a un prodotto: all'indirizzo salvato nella base (categoria/nome). Un
  prodotto che non lo ha ancora (inserito dopo l'avvio da qualcosa che non lo ha calcolato) resta
  raggiungibile col suo numero. Chi inserisce prodotti deve calcolarlo con UrlSlug, come fa
  global.psp. }
function DoveProdotto(const Salvato: string; Id: Integer): string;
begin
  if Salvato <> '' then Result := Salvato
  else Result := 'prodotto/' + IntToStr(Id);
end;

{ 4700 grammi -> "4,7": FormatFloat userebbe il punto. }
function InChili(Grammi: Integer): string;
var
  Decimi: Integer;
begin
  Decimi := (Grammi + 50) div 100;
  Result := IntToStr(Decimi div 10) + ',' + IntToStr(Decimi mod 10);
end;

function Oggi: string;
begin
  Result := FormatDateTime('yyyy-mm-dd', Now);
end;

{ La parte di IVA contenuta in un importo che la comprende. }
function IvaInclusa(C: Integer): Integer;
begin
  Result := C - Round(C * 100.0 / (100 + IVA));
end;

function CampoToken: string;
begin
  Result := '<input type="hidden" name="token" value="' + Session.CsrfToken + '">';
end;

function InviatoConPost: Boolean;
begin
  Result := Request.ServerVariables('REQUEST_METHOD') = 'POST';
end;

{ Ogni modulo che modifica qualcosa porta il token della sessione. }
procedure ControllaToken;
begin
  if not Session.CheckCsrf(Request.Form('token')) then
  begin
    Response.Clear;
    Response.Status := '403 Forbidden';
    Write('Richiesta non valida: ricarica la pagina e riprova.');
    Response.Finish;
  end;
end;

procedure CaricaCategorie;
begin
  CatN := 0;
  DB.Prepare(BASE, 'select id, slug, nome from categorie order by ordine');
  while not DB.EOF do
  begin
    CatN := CatN + 1;
    SetLength(CatId, CatN); SetLength(CatSlug, CatN); SetLength(CatNome, CatN);
    CatId[CatN - 1] := DB.FieldInt('id');
    CatSlug[CatN - 1] := DB.Field('slug');
    CatNome[CatN - 1] := DB.Field('nome');
    DB.Next;
  end;
end;

{ ---------- carrello: nella sessione come "id=quanti;id=quanti;" ---------- }

procedure LeggiCarrello;
var
  S, Pezzo: string;
  P, U, Id, Q: Integer;
begin
  CarN := 0;
  SetLength(CarId, 0); SetLength(CarQ, 0);
  S := Session['carrello'];
  P := Pos(';', S);
  while P > 0 do
  begin
    Pezzo := Copy(S, 1, P - 1);
    Delete(S, 1, P);
    U := Pos('=', Pezzo);
    Id := StrToIntDef(Copy(Pezzo, 1, U - 1), 0);
    Q := StrToIntDef(Copy(Pezzo, U + 1, 10), 0);
    if (Id > 0) and (Q > 0) and (CarN < 50) then
    begin
      CarN := CarN + 1;
      SetLength(CarId, CarN); SetLength(CarQ, CarN);
      CarId[CarN - 1] := Id;
      CarQ[CarN - 1] := Q;
    end;
    P := Pos(';', S);
  end;
end;

procedure ScriviCarrello;
var
  S: string;
  I: Integer;
begin
  S := '';
  for I := 0 to CarN - 1 do
    if CarQ[I] > 0 then
      S := S + IntToStr(CarId[I]) + '=' + IntToStr(CarQ[I]) + ';';
  Session['carrello'] := S;
end;

function CarrelloPezzi: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to CarN - 1 do
    Result := Result + CarQ[I];
end;

{ Somma = vero: aggiunge Q a ciò che c'è; falso: la quantità diventa Q (0 toglie la riga). }
procedure CarrelloMetti(Id, Q: Integer; Somma: Boolean);
var
  I, Dove: Integer;
begin
  Dove := -1;
  for I := 0 to CarN - 1 do
    if CarId[I] = Id then Dove := I;
  if Dove < 0 then
  begin
    if (Q <= 0) or (CarN >= 50) then Exit;
    CarN := CarN + 1;
    SetLength(CarId, CarN); SetLength(CarQ, CarN);
    Dove := CarN - 1;
    CarId[Dove] := Id;
    CarQ[Dove] := 0;
  end;
  if Somma then CarQ[Dove] := CarQ[Dove] + Q else CarQ[Dove] := Q;
  if CarQ[Dove] > 99 then CarQ[Dove] := 99;
  if CarQ[Dove] < 0 then CarQ[Dove] := 0;
  ScriviCarrello;
  LeggiCarrello;
end;

{ ---------- lista dei desideri: nella sessione come "id;id;" ---------- }

procedure LeggiDesideri;
var
  S: string;
  P, Id: Integer;
begin
  DesN := 0;
  SetLength(DesId, 0);
  S := Session['desideri'];
  P := Pos(';', S);
  while P > 0 do
  begin
    Id := StrToIntDef(Copy(S, 1, P - 1), 0);
    Delete(S, 1, P);
    if (Id > 0) and (DesN < 100) then
    begin
      DesN := DesN + 1;
      SetLength(DesId, DesN);
      DesId[DesN - 1] := Id;
    end;
    P := Pos(';', S);
  end;
end;

function NeiDesideri(Id: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to DesN - 1 do
    if DesId[I] = Id then Result := True;
end;

procedure DesideriCambia(Id: Integer; Metti: Boolean);
var
  S: string;
  I: Integer;
begin
  S := '';
  for I := 0 to DesN - 1 do
    if DesId[I] <> Id then S := S + IntToStr(DesId[I]) + ';';
  if Metti then S := S + IntToStr(Id) + ';';
  Session['desideri'] := S;
  LeggiDesideri;
end;

{ ---------- righe del carrello con nomi, prezzi di oggi e giacenze presi dalla base ----------
  I prezzi non si tengono mai nella sessione: si rileggono ogni volta. }

procedure CaricaRighe;
var
  I: Integer;
begin
  LeggiCarrello;
  RigN := 0; Subtotale := 0; PesoTot := 0;
  SetLength(RigId, 0); SetLength(RigQ, 0); SetLength(RigPrezzo, 0); SetLength(RigGiac, 0); SetLength(RigNome, 0); SetLength(RigUrl, 0);
  for I := 0 to CarN - 1 do
  begin
    DB.Prepare(BASE, 'select p.nome, p.indirizzo, p.peso_g, p.giacenza, ' + PREZZO_ORA + ' as ora from prodotti p where p.id = :id');
    DB.Param('oggi', Oggi);
    DB.Param('id', CarId[I]);
    if not DB.EOF then
    begin
      RigN := RigN + 1;
      SetLength(RigId, RigN); SetLength(RigQ, RigN); SetLength(RigPrezzo, RigN); SetLength(RigGiac, RigN); SetLength(RigNome, RigN); SetLength(RigUrl, RigN);
      RigUrl[RigN - 1] := DoveProdotto(DB.Field('indirizzo'), CarId[I]);
      RigId[RigN - 1] := CarId[I];
      RigQ[RigN - 1] := CarQ[I];
      RigNome[RigN - 1] := DB.Field('nome');
      RigPrezzo[RigN - 1] := DB.FieldInt('ora');
      RigGiac[RigN - 1] := DB.FieldInt('giacenza');
      Subtotale := Subtotale + CarQ[I] * DB.FieldInt('ora');
      PesoTot := PesoTot + CarQ[I] * DB.FieldInt('peso_g');
    end;
  end;
end;

{ ---------- spedizione ---------- }

{ Zona di consegna: dal paese, e per l'Italia dalla provincia (le isole hanno tariffe proprie).
  Stringa vuota se il paese non è servito. }
function ZonaDi(const Paese, Provincia: string): string;
begin
  Result := '';
  DB.Prepare(BASE, 'select zona from paesi where codice = :c');
  DB.Param('c', Paese);
  if not DB.EOF then
    Result := DB.Field('zona');
  if (Result = 'IT') and (Length(Provincia) = 2) and (Pos(' ' + UpperCase(Provincia) + ' ', ISOLE) > 0) then
    Result := 'IT-ISOLE';
end;

{ Le tariffe della zona, con il costo già calcolato per questo carrello: base, più un tanto per
  ogni chilo oltre il primo, gratis sopra una soglia di spesa. Vuole CaricaRighe già chiamata. }
procedure CaricaTariffe(const Zona: string);
var
  Chili, Costo: Integer;
begin
  TarN := 0;
  SetLength(TarCod, 0); SetLength(TarNome, 0); SetLength(TarDescr, 0); SetLength(TarCosto, 0); SetLength(TarGiorni, 0);
  Chili := (PesoTot + 999) div 1000;
  DB.Prepare(BASE, 'select codice, nome, descrizione, base_cent, kg_cent, gratis_da_cent, giorni from tariffe where zona = :z order by base_cent');
  DB.Param('z', Zona);
  while not DB.EOF do
  begin
    Costo := DB.FieldInt('base_cent');
    if Chili > 1 then Costo := Costo + (Chili - 1) * DB.FieldInt('kg_cent');
    if (DB.FieldInt('gratis_da_cent') > 0) and (Subtotale >= DB.FieldInt('gratis_da_cent')) then Costo := 0;
    TarN := TarN + 1;
    SetLength(TarCod, TarN); SetLength(TarNome, TarN); SetLength(TarDescr, TarN); SetLength(TarCosto, TarN); SetLength(TarGiorni, TarN);
    TarCod[TarN - 1] := DB.Field('codice');
    TarNome[TarN - 1] := DB.Field('nome');
    TarDescr[TarN - 1] := DB.Field('descrizione');
    TarCosto[TarN - 1] := Costo;
    TarGiorni[TarN - 1] := DB.FieldInt('giorni');
    DB.Next;
  end;
end;

function TariffaScelta: Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to TarN - 1 do
    if TarCod[I] = Session['sped'] then Result := I;
end;

{ ---------- pezzi di pagina ---------- }

procedure Scheda(Id: Integer; const Indirizzo, Nome: string; Prezzo, Ora: Integer);
begin
  Write('<a class="scheda" href="' + H(DoveProdotto(Indirizzo, Id)) + '">');
  Write('<img src="foto.psp?p=' + IntToStr(Id) + '&amp;n=1" alt="" width="300" height="300" loading="lazy">');
  Write('<span class="nome">' + H(Nome) + '</span>');
  if Ora < Prezzo then
    Write('<span class="prezzo"><s>' + Euro(Prezzo) + '</s> <b class="offerta">' + Euro(Ora) + '</b></span>')
  else
    Write('<span class="prezzo">' + Euro(Prezzo) + '</span>');
  Write('</a>');
end;

{ I passi dell'acquisto, con quello corrente evidenziato. }
procedure Passi(Corrente: Integer);
var
  I: Integer;
  Nomi: array of string;
begin
  SetLength(Nomi, 5);
  Nomi[0] := 'Carrello'; Nomi[1] := 'I tuoi dati'; Nomi[2] := 'Spedizione'; Nomi[3] := 'Pagamento'; Nomi[4] := 'Fatto';
  Write('<ol class="passi">');
  for I := 0 to 4 do
    if I + 1 = Corrente then Write('<li class="qui">' + Nomi[I] + '</li>') else Write('<li>' + Nomi[I] + '</li>');
  Write('</ol>');
end;
%>
