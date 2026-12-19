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
  NumeroCategorie: Integer;
  IdCategorie: array of Integer;
  SlugCategorie, NomiCategorie: array of string;
  { carrello e lista dei desideri, letti dalla sessione }
  VociCarrello: Integer;
  IdCarrello, QuantitaCarrello: array of Integer;
  VociDesideri: Integer;
  IdDesideri: array of Integer;
  { righe del carrello con i dati presi dalla base }
  NumeroRighe, Subtotale, PesoTotale: Integer;
  IdRighe, QuantitaRighe, PrezziRighe, GiacenzeRighe: array of Integer;
  IndirizziRighe: array of string;
  NomiRighe: array of string;
  { tariffe di spedizione per la zona del cliente }
  NumeroTariffe: Integer;
  CodiciTariffe, NomiTariffe, DescrizioniTariffe: array of string;
  CostiTariffe, GiorniTariffe: array of Integer;

function Html(const Testo: string): string;
begin
  Result := Server.HTMLEncode(Testo);
end;

function Due(Numero: Integer): string;
begin
  if Numero < 10 then Result := '0' + IntToStr(Numero) else Result := IntToStr(Numero);
end;

{ 123456 -> "1.234,56 €" }
function Euro(Centesimi: Integer): string;
begin
  Result := FormatMoney(Centesimi, ',', '.') + ' €';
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
  Result := LocalNow(SystemOffset()).Date.ToString();
end;

{ La parte di IVA contenuta in un importo che la comprende. }
function IvaInclusa(Centesimi: Integer): Integer;
begin
  Result := Centesimi - Round(Centesimi * 100.0 / (100 + IVA));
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
  NumeroCategorie := 0;
  DB.Prepare(BASE, 'select id, slug, nome from categorie order by ordine');
  while not DB.EOF do
  begin
    NumeroCategorie := NumeroCategorie + 1;
    SetLength(IdCategorie, NumeroCategorie); SetLength(SlugCategorie, NumeroCategorie); SetLength(NomiCategorie, NumeroCategorie);
    IdCategorie[NumeroCategorie - 1] := DB.FieldInt('id');
    SlugCategorie[NumeroCategorie - 1] := DB.Field('slug');
    NomiCategorie[NumeroCategorie - 1] := DB.Field('nome');
    DB.Next;
  end;
end;

{ ---------- carrello: nella sessione come "id=quanti;id=quanti;" ---------- }

procedure LeggiCarrello;
var
  Testo, Pezzo: string;
  Separatore, Uguale, Id, Quantita: Integer;
begin
  VociCarrello := 0;
  SetLength(IdCarrello, 0); SetLength(QuantitaCarrello, 0);
  Testo := Session['carrello'];
  Separatore := Pos(';', Testo);
  while Separatore > 0 do
  begin
    Pezzo := Copy(Testo, 1, Separatore - 1);
    Delete(Testo, 1, Separatore);
    Uguale := Pos('=', Pezzo);
    Id := StrToIntDef(Copy(Pezzo, 1, Uguale - 1), 0);
    Quantita := StrToIntDef(Copy(Pezzo, Uguale + 1, 10), 0);
    if (Id > 0) and (Quantita > 0) and (VociCarrello < 50) then
    begin
      VociCarrello := VociCarrello + 1;
      SetLength(IdCarrello, VociCarrello); SetLength(QuantitaCarrello, VociCarrello);
      IdCarrello[VociCarrello - 1] := Id;
      QuantitaCarrello[VociCarrello - 1] := Quantita;
    end;
    Separatore := Pos(';', Testo);
  end;
end;

procedure ScriviCarrello;
var
  Testo: string;
  Posizione: Integer;
begin
  Testo := '';
  for Posizione := 0 to VociCarrello - 1 do
    if QuantitaCarrello[Posizione] > 0 then
      Testo := Testo + IntToStr(IdCarrello[Posizione]) + '=' + IntToStr(QuantitaCarrello[Posizione]) + ';';
  Session['carrello'] := Testo;
end;

function CarrelloPezzi: Integer;
var
  Posizione: Integer;
begin
  Result := 0;
  for Posizione := 0 to VociCarrello - 1 do
    Result := Result + QuantitaCarrello[Posizione];
end;

{ Somma = vero: aggiunge Q a ciò che c'è; falso: la quantità diventa Q (0 toglie la riga). }
procedure CarrelloMetti(Id, Quantita: Integer; Somma: Boolean);
var
  Posizione, Dove: Integer;
begin
  Dove := -1;
  for Posizione := 0 to VociCarrello - 1 do
    if IdCarrello[Posizione] = Id then Dove := Posizione;
  if Dove < 0 then
  begin
    if (Quantita <= 0) or (VociCarrello >= 50) then Exit;
    VociCarrello := VociCarrello + 1;
    SetLength(IdCarrello, VociCarrello); SetLength(QuantitaCarrello, VociCarrello);
    Dove := VociCarrello - 1;
    IdCarrello[Dove] := Id;
    QuantitaCarrello[Dove] := 0;
  end;
  if Somma then QuantitaCarrello[Dove] := QuantitaCarrello[Dove] + Quantita else QuantitaCarrello[Dove] := Quantita;
  if QuantitaCarrello[Dove] > 99 then QuantitaCarrello[Dove] := 99;
  if QuantitaCarrello[Dove] < 0 then QuantitaCarrello[Dove] := 0;
  ScriviCarrello;
  LeggiCarrello;
end;

{ ---------- lista dei desideri: nella sessione come "id;id;" ---------- }

procedure LeggiDesideri;
var
  Testo: string;
  Separatore, Id: Integer;
begin
  VociDesideri := 0;
  SetLength(IdDesideri, 0);
  Testo := Session['desideri'];
  Separatore := Pos(';', Testo);
  while Separatore > 0 do
  begin
    Id := StrToIntDef(Copy(Testo, 1, Separatore - 1), 0);
    Delete(Testo, 1, Separatore);
    if (Id > 0) and (VociDesideri < 100) then
    begin
      VociDesideri := VociDesideri + 1;
      SetLength(IdDesideri, VociDesideri);
      IdDesideri[VociDesideri - 1] := Id;
    end;
    Separatore := Pos(';', Testo);
  end;
end;

function NeiDesideri(Id: Integer): Boolean;
var
  Posizione: Integer;
begin
  Result := False;
  for Posizione := 0 to VociDesideri - 1 do
    if IdDesideri[Posizione] = Id then Result := True;
end;

procedure DesideriCambia(Id: Integer; Metti: Boolean);
var
  Testo: string;
  Posizione: Integer;
begin
  Testo := '';
  for Posizione := 0 to VociDesideri - 1 do
    if IdDesideri[Posizione] <> Id then Testo := Testo + IntToStr(IdDesideri[Posizione]) + ';';
  if Metti then Testo := Testo + IntToStr(Id) + ';';
  Session['desideri'] := Testo;
  LeggiDesideri;
end;

{ ---------- righe del carrello con nomi, prezzi di oggi e giacenze presi dalla base ----------
  I prezzi non si tengono mai nella sessione: si rileggono ogni volta. }

procedure CaricaRighe;
var
  Posizione: Integer;
begin
  LeggiCarrello;
  NumeroRighe := 0; Subtotale := 0; PesoTotale := 0;
  SetLength(IdRighe, 0); SetLength(QuantitaRighe, 0); SetLength(PrezziRighe, 0); SetLength(GiacenzeRighe, 0); SetLength(NomiRighe, 0); SetLength(IndirizziRighe, 0);
  for Posizione := 0 to VociCarrello - 1 do
  begin
    DB.Prepare(BASE, 'select p.nome, p.indirizzo, p.peso_g, p.giacenza, ' + PREZZO_ORA + ' as ora from prodotti p where p.id = :id');
    DB.Param('oggi', Oggi);
    DB.Param('id', IdCarrello[Posizione]);
    if not DB.EOF then
    begin
      NumeroRighe := NumeroRighe + 1;
      SetLength(IdRighe, NumeroRighe); SetLength(QuantitaRighe, NumeroRighe); SetLength(PrezziRighe, NumeroRighe); SetLength(GiacenzeRighe, NumeroRighe); SetLength(NomiRighe, NumeroRighe); SetLength(IndirizziRighe, NumeroRighe);
      IndirizziRighe[NumeroRighe - 1] := DoveProdotto(DB.Field('indirizzo'), IdCarrello[Posizione]);
      IdRighe[NumeroRighe - 1] := IdCarrello[Posizione];
      QuantitaRighe[NumeroRighe - 1] := QuantitaCarrello[Posizione];
      NomiRighe[NumeroRighe - 1] := DB.Field('nome');
      PrezziRighe[NumeroRighe - 1] := DB.FieldInt('ora');
      GiacenzeRighe[NumeroRighe - 1] := DB.FieldInt('giacenza');
      Subtotale := Subtotale + QuantitaCarrello[Posizione] * DB.FieldInt('ora');
      PesoTotale := PesoTotale + QuantitaCarrello[Posizione] * DB.FieldInt('peso_g');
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
  NumeroTariffe := 0;
  SetLength(CodiciTariffe, 0); SetLength(NomiTariffe, 0); SetLength(DescrizioniTariffe, 0); SetLength(CostiTariffe, 0); SetLength(GiorniTariffe, 0);
  Chili := (PesoTotale + 999) div 1000;
  DB.Prepare(BASE, 'select codice, nome, descrizione, base_cent, kg_cent, gratis_da_cent, giorni from tariffe where zona = :z order by base_cent');
  DB.Param('z', Zona);
  while not DB.EOF do
  begin
    Costo := DB.FieldInt('base_cent');
    if Chili > 1 then Costo := Costo + (Chili - 1) * DB.FieldInt('kg_cent');
    if (DB.FieldInt('gratis_da_cent') > 0) and (Subtotale >= DB.FieldInt('gratis_da_cent')) then Costo := 0;
    NumeroTariffe := NumeroTariffe + 1;
    SetLength(CodiciTariffe, NumeroTariffe); SetLength(NomiTariffe, NumeroTariffe); SetLength(DescrizioniTariffe, NumeroTariffe); SetLength(CostiTariffe, NumeroTariffe); SetLength(GiorniTariffe, NumeroTariffe);
    CodiciTariffe[NumeroTariffe - 1] := DB.Field('codice');
    NomiTariffe[NumeroTariffe - 1] := DB.Field('nome');
    DescrizioniTariffe[NumeroTariffe - 1] := DB.Field('descrizione');
    CostiTariffe[NumeroTariffe - 1] := Costo;
    GiorniTariffe[NumeroTariffe - 1] := DB.FieldInt('giorni');
    DB.Next;
  end;
end;

function TariffaScelta: Integer;
var
  Posizione: Integer;
begin
  Result := -1;
  for Posizione := 0 to NumeroTariffe - 1 do
    if CodiciTariffe[Posizione] = Session['sped'] then Result := Posizione;
end;

{ ---------- pezzi di pagina ---------- }

procedure Scheda(Id: Integer; const Indirizzo, Nome: string; Prezzo, PrezzoAttuale: Integer);
begin
  Write('<a class="scheda" href="' + Html(DoveProdotto(Indirizzo, Id)) + '">');
  Write('<img src="foto.psp?p=' + IntToStr(Id) + '&amp;n=1" alt="" width="300" height="300" loading="lazy">');
  Write('<span class="nome">' + Html(Nome) + '</span>');
  if PrezzoAttuale < Prezzo then
    Write('<span class="prezzo"><s>' + Euro(Prezzo) + '</s> <b class="offerta">' + Euro(PrezzoAttuale) + '</b></span>')
  else
    Write('<span class="prezzo">' + Euro(Prezzo) + '</span>');
  Write('</a>');
end;

{ I passi dell'acquisto, con quello corrente evidenziato. }
procedure Passi(Corrente: Integer);
var
  Posizione: Integer;
  Nomi: array of string;
begin
  SetLength(Nomi, 5);
  Nomi[0] := 'Carrello'; Nomi[1] := 'I tuoi dati'; Nomi[2] := 'Spedizione'; Nomi[3] := 'Pagamento'; Nomi[4] := 'Fatto';
  Write('<ol class="passi">');
  for Posizione := 0 to 4 do
    if Posizione + 1 = Corrente then Write('<li class="qui">' + Nomi[Posizione] + '</li>') else Write('<li>' + Nomi[Posizione] + '</li>');
  Write('</ol>');
end;
%>
