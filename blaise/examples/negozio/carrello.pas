{ Esempio di oggetti del sito per la versione Blaise (vedi doc/OGGETTI.md): un carrello che vive
  nella sessione del visitatore e un listino condiviso da tutto il server. È examples/negozio
  portato in Blaise: le pagine sono le stesse (examples/negozio/www).

  I metodi e le proprietà che le pagine possono usare stanno nella sezione published: da lì
  tools/pspbeans scrive il collegamento (negoziobeans.pas, rifatta a ogni build). }
unit carrello;

interface

uses
  SysUtils, StrUtils, Generics.Collections, psplock, pspscript, pspbean;

type
  { Un oggetto che un altro oggetto restituisce: Carrello.Riga(I). }
  TRiga = class(TPspBean)
  private
    FArticolo: string;
    FQuanti: Int;
    FPrezzo: Float64;
  published
    function Importo: Float64;
    property Articolo: string read FArticolo;
    property Quanti: Int read FQuanti;
    property Prezzo: Float64 read FPrezzo;
  end;

  { Uno per ogni esecuzione di pagina: il contenuto sta nella sessione, da cui viene riletto. }
  TCarrello = class(TPspBean)
  private
    FArticoli: TList<String>;
    FQuantita: TList<Int>;
    procedure Carica;
    procedure Salva;
    function GetPezzi: Int;
  public
    constructor Create; override;
  published
    procedure Aggiungi(const Articolo: string; Quanti: Int);
    procedure Svuota;
    function Conta: Int;
    function Riga(Numero: Int): TRiga;
    { legge da sé i campi «articolo» e «quanti» del modulo inviato; falso se l'articolo non esiste }
    function AggiungiDalModulo: Boolean;
    { le proprietà published diventano proprietà nelle pagine, senza altro da scrivere }
    property Pezzi: Int read GetPezzi;
  end;

  { Uno solo per tutto il server, chiamato da più richieste insieme: si protegge con un blocco. }
  TListino = class(TPspBean)
  private
    FArticoli: TList<String>;
    FPrezzi: TList<Float64>;
    FLock: TPspLock;
    FValuta: string;
    function Posto(const Articolo: string): Int;
  public
    constructor Create; override;
  published
    function Prezzo(const Articolo: string): Float64;
    function Esiste(const Articolo: string): Boolean;
    procedure Imposta(const Articolo: string; Valore: Float64);
    property Valuta: string read FValuta write FValuta;
  end;

{ Le registrazioni del negozio, da chiamare prima di avviare il server. }
procedure RegistraNegozio;

implementation

const
  Chiave = 'carrello';

var
  IlListino: TListino;

procedure RegistraNegozio;
begin
  IlListino := TListino.Create();
  { la classe delle righe, che le pagine incontrano solo come risultato di Carrello.Riga }
  PspBeans().AddClass('TRiga');
  { un Carrello nuovo per ogni pagina; un solo Listino per tutto il server }
  PspBeans().Add('Carrello', 'TCarrello');
  PspBeans().AddShared('Listino', 'TListino', IlListino);
end;

function TRiga.Importo: Float64;
begin
  Result := FQuanti * FPrezzo;
end;

constructor TCarrello.Create;
begin
  inherited Create();
  FArticoli := TList<String>.Create();
  FQuantita := TList<Int>.Create();
end;

{ Il contenuto si rilegge dalla sessione a ogni uso: l'oggetto nasce e muore con la pagina. In
  sessione sta come testo, una riga «articolo=quantità» per articolo. }
procedure TCarrello.Carica;
var
  Testo, RigaDiTesto: string;
  Inizio, Fine, Uguale: Int;
begin
  FArticoli.Clear();
  FQuantita.Clear();
  Testo := SessionText(Chiave);
  Inizio := 0;
  while Inizio < Length(Testo) do
  begin
    Fine := Inizio;
    while (Fine < Length(Testo)) and (Testo[Fine] <> 10) do
      Fine := Fine + 1;
    RigaDiTesto := Copy(Testo, Inizio, Fine - Inizio);
    Uguale := Pos('=', RigaDiTesto);
    if Uguale > 0 then
    begin
      FArticoli.Add(Copy(RigaDiTesto, 0, Uguale));
      FQuantita.Add(StrToIntDef(Copy(RigaDiTesto, Uguale + 1, Length(RigaDiTesto) - Uguale - 1), 0));
    end;
    Inizio := Fine + 1;
  end;
end;

procedure TCarrello.Salva;
var
  Testo: string;
  Indice: Int;
begin
  Testo := '';
  for Indice := 0 to FArticoli.Count - 1 do
    Testo := Testo + FArticoli[Indice] + '=' + IntToStr(FQuantita[Indice]) + #10;
  SetSession(Chiave, PspText(Testo));
end;

procedure TCarrello.Aggiungi(const Articolo: string; Quanti: Int);
var
  Indice, Trovato: Int;
begin
  if (Quanti < 1) or (Quanti > 1000) then
    raise Exception.Create('quantità non valida');
  if (Articolo = '') or (Pos('=', Articolo) >= 0) or (Pos(#10, Articolo) >= 0) or (Pos(#13, Articolo) >= 0) then
    raise Exception.Create('articolo non valido');
  Carica();
  Trovato := -1;
  for Indice := 0 to FArticoli.Count - 1 do
    if FArticoli[Indice] = Articolo then
      Trovato := Indice;
  if Trovato >= 0 then
    FQuantita[Trovato] := FQuantita[Trovato] + Quanti
  else
  begin
    FArticoli.Add(Articolo);
    FQuantita.Add(Quanti);
  end;
  Salva();
end;

procedure TCarrello.Svuota;
begin
  FArticoli.Clear();
  FQuantita.Clear();
  Salva();
end;

function TCarrello.Conta: Int;
begin
  Carica();
  Result := FArticoli.Count;
end;

function TCarrello.Riga(Numero: Int): TRiga;
begin
  Carica();
  if (Numero < 1) or (Numero > FArticoli.Count) then
    raise Exception.Create('nessuna riga ' + IntToStr(Numero) + ' nel carrello');
  Result := TRiga.Create();
  Result.FArticolo := FArticoli[Numero - 1];
  Result.FQuanti := FQuantita[Numero - 1];
  Result.FPrezzo := IlListino.Prezzo(Result.FArticolo);
end;

function TCarrello.AggiungiDalModulo: Boolean;
begin
  Result := IlListino.Esiste(Form('articolo'));
  if Result then
    Aggiungi(Form('articolo'), StrToIntDef(Form('quanti'), 1));
end;

function TCarrello.GetPezzi: Int;
var
  Indice: Int;
begin
  Result := 0;
  Carica();
  for Indice := 0 to FQuantita.Count - 1 do
    Result := Result + FQuantita[Indice];
end;

constructor TListino.Create;
begin
  inherited Create();
  FArticoli := TList<String>.Create();
  FPrezzi := TList<Float64>.Create();
  FLock := TPspLock.Create();
  FValuta := 'EUR';
end;

{ Dove sta l'articolo nell'elenco, o -1. Va chiamata dentro il blocco. }
function TListino.Posto(const Articolo: string): Int;
var
  Indice: Int;
begin
  Result := -1;
  for Indice := 0 to FArticoli.Count - 1 do
    if FArticoli[Indice] = Articolo then
      Result := Indice;
end;

function TListino.Prezzo(const Articolo: string): Float64;
var
  Trovato: Int;
begin
  Result := 0;
  FLock.Lock();
  try
    Trovato := Posto(Articolo);
    if Trovato >= 0 then
      Result := FPrezzi[Trovato];
  finally
    FLock.Unlock();
  end;
end;

function TListino.Esiste(const Articolo: string): Boolean;
begin
  FLock.Lock();
  try
    Result := Posto(Articolo) >= 0;
  finally
    FLock.Unlock();
  end;
end;

procedure TListino.Imposta(const Articolo: string; Valore: Float64);
var
  Trovato: Int;
begin
  FLock.Lock();
  try
    Trovato := Posto(Articolo);
    if Trovato >= 0 then
      FPrezzi[Trovato] := Valore
    else
    begin
      FArticoli.Add(Articolo);
      FPrezzi.Add(Valore);
    end;
  finally
    FLock.Unlock();
  end;
end;

end.
