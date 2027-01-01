{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit testbeansgen;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, testbeans;

function PspEnumValue_TStatoPratica(Value: TStatoPratica): TPspValue;
begin
  Result := PspEnumValue(TStatoPratica.NameOf(Value), Ord(Value));
end;

function PspEnumOf_TStatoPratica(Args: TList<TPspValue>; Index: Int; const What: string): TStatoPratica;
var
  Number: Int64;
  Name: string;
begin
  Result := Low(TStatoPratica);
  if PspEnumGiven(Args, Index, What, Name, Number) then
  begin
    Result := TStatoPratica(Number);
    if PspEnumValue_TStatoPratica(Result).Text = '' then
      PspEnumRefused(What, IntToStr(Number), 'TStatoPratica');
  end
  else if (Name <> '') and not TStatoPratica.TryFromName(Name, Result) then
    PspEnumRefused(What, Name, 'TStatoPratica');
end;

function PspEnumValue_TUrgenza(Value: TUrgenza): TPspValue;
begin
  Result := PspEnumValue(TUrgenza.NameOf(Value), Ord(Value));
end;

function PspEnumOf_TUrgenza(Args: TList<TPspValue>; Index: Int; const What: string): TUrgenza;
var
  Number: Int64;
  Name: string;
begin
  Result := Low(TUrgenza);
  if PspEnumGiven(Args, Index, What, Name, Number) then
  begin
    Result := TUrgenza(Number);
    if PspEnumValue_TUrgenza(Result).Text = '' then
      PspEnumRefused(What, IntToStr(Number), 'TUrgenza');
  end
  else if (Name <> '') and not TUrgenza.TryFromName(Name, Result) then
    PspEnumRefused(What, Name, 'TUrgenza');
end;

type
  TConNome_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TConNome_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TConNome_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' saluto nome ') >= 0;
end;

function TConNome_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TConNome;
begin
  Result := PspNone();
  Target := TConNome(Bean);
  case Member of
    'saluto':
      begin
        PspBeanReadOnly(IsAssignment, 'TConNome.Saluto');
        PspBeanNeedCount(Args, 0, 'TConNome.Saluto');
        Result := PspText(Target.Saluto());
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConNome.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TConNome.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConNome.Nome');
        Result := PspText(Target.Nome);
      end;
  else
    PspBeanNoMember('TConNome', Member);
  end;
end;

function TConNome_Class.TypeName: string;
begin
  Result := 'TConNome';
end;

function TConNome_Class.NewBean: TPspBean;
begin
  Result := TConNome.Create();
end;

function TConNome_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TConNome_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TConNome';
end;

function TConNome_Class.Declarations: string;
begin
  Result := ''
    + 'function Saluto: string;' + #10
    + 'property Nome: string read write;' + #10
    ;
end;

type
  TPunto_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TPunto_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TPunto_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' sposta distanza copia nessuno somma fallisce dallapagina insessione dasessione ascissa ordinata attivo grande saluto nome ') >= 0;
end;

function TPunto_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TPunto;
begin
  Result := PspNone();
  Target := TPunto(Bean);
  case Member of
    'sposta':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Sposta');
        PspBeanNeedCount(Args, 2, 'TPunto.Sposta');
        Target.Sposta(PspBeanFloat(Args, 0, 'TPunto.Sposta'), PspBeanFloat(Args, 1, 'TPunto.Sposta'));
      end;
    'distanza':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Distanza');
        PspBeanNeedCount(Args, 1, 'TPunto.Distanza');
        Result := PspFloat(Target.Distanza(TPunto(PspBeanInstance(Args, 0, 'TPunto', 'TPunto.Distanza'))));
      end;
    'copia':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Copia');
        PspBeanNeedCount(Args, 0, 'TPunto.Copia');
        Result := PspBeanResult(Bean, Target.Copia(), 'TPunto');
      end;
    'nessuno':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Nessuno');
        PspBeanNeedCount(Args, 0, 'TPunto.Nessuno');
        Result := PspBeanResult(Bean, Target.Nessuno(), 'TPunto');
      end;
    'somma':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Somma');
        PspBeanNeedCount(Args, 4, 'TPunto.Somma');
        Result := PspText(Target.Somma(Int(PspBeanInteger(Args, 0, 'TPunto.Somma')), Int64(PspBeanInteger(Args, 1, 'TPunto.Somma')), PspBeanText(Args, 2, 'TPunto.Somma'), PspBeanBoolean(Args, 3, 'TPunto.Somma')));
      end;
    'fallisce':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Fallisce');
        PspBeanNeedCount(Args, 1, 'TPunto.Fallisce');
        Target.Fallisce(PspBeanText(Args, 0, 'TPunto.Fallisce'));
      end;
    'dallapagina':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.DallaPagina');
        PspBeanNeedCount(Args, 1, 'TPunto.DallaPagina');
        Result := PspText(Target.DallaPagina(PspBeanText(Args, 0, 'TPunto.DallaPagina')));
      end;
    'insessione':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.InSessione');
        PspBeanNeedCount(Args, 2, 'TPunto.InSessione');
        Target.InSessione(PspBeanText(Args, 0, 'TPunto.InSessione'), PspBeanText(Args, 1, 'TPunto.InSessione'));
      end;
    'dasessione':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.DaSessione');
        PspBeanNeedCount(Args, 1, 'TPunto.DaSessione');
        Result := PspText(Target.DaSessione(PspBeanText(Args, 0, 'TPunto.DaSessione')));
      end;
    'ascissa':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPunto.Ascissa');
        Target.Ascissa := PspBeanFloat(Args, 0, 'TPunto.Ascissa');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPunto.Ascissa');
        Result := PspFloat(Target.Ascissa);
      end;
    'ordinata':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Ordinata');
        PspBeanNeedCount(Args, 0, 'TPunto.Ordinata');
        Result := PspFloat(Target.Ordinata);
      end;
    'attivo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPunto.Attivo');
        Target.Attivo := PspBeanBoolean(Args, 0, 'TPunto.Attivo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPunto.Attivo');
        Result := PspBoolean(Target.Attivo);
      end;
    'grande':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPunto.Grande');
        Target.Grande := Int64(PspBeanInteger(Args, 0, 'TPunto.Grande'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPunto.Grande');
        Result := PspInteger(Int64(Target.Grande));
      end;
    'saluto':
      begin
        PspBeanReadOnly(IsAssignment, 'TPunto.Saluto');
        PspBeanNeedCount(Args, 0, 'TPunto.Saluto');
        Result := PspText(Target.Saluto());
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPunto.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TPunto.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPunto.Nome');
        Result := PspText(Target.Nome);
      end;
  else
    PspBeanNoMember('TPunto', Member);
  end;
end;

function TPunto_Class.TypeName: string;
begin
  Result := 'TPunto';
end;

function TPunto_Class.NewBean: TPspBean;
begin
  Result := TPunto.Create();
end;

function TPunto_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TPunto_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TPunto';
end;

function TPunto_Class.Declarations: string;
begin
  Result := ''
    + 'procedure Sposta(DeltaAscissa: Float64; DeltaOrdinata: Float64);' + #10
    + 'function Distanza(Altro: TPunto): Float64;' + #10
    + 'function Copia: TPunto;' + #10
    + 'function Nessuno: TPunto;' + #10
    + 'function Somma(Primo: Int; Secondo: Int64; Etichetta: string; Doppio: Boolean): string;' + #10
    + 'procedure Fallisce(Motivo: string);' + #10
    + 'function DallaPagina(Campo: string): string;' + #10
    + 'procedure InSessione(Chiave: string; Valore: string);' + #10
    + 'function DaSessione(Chiave: string): string;' + #10
    + 'property Ascissa: Float64 read write;' + #10
    + 'property Ordinata: Float64 read;' + #10
    + 'property Attivo: Boolean read write;' + #10
    + 'property Grande: Int64 read write;' + #10
    + 'function Saluto: string;' + #10
    + 'property Nome: string read write;' + #10
    ;
end;

type
  TArticolo_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TArticolo_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TArticolo_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id nome prezzocent peso attivo grande doppio ') >= 0;
end;

function TArticolo_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TArticolo;
begin
  Result := PspNone();
  Target := TArticolo(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticolo.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TArticolo.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticolo.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticolo.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TArticolo.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticolo.Nome');
        Result := PspText(Target.Nome);
      end;
    'prezzocent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticolo.PrezzoCent');
        Target.PrezzoCent := Int(PspBeanInteger(Args, 0, 'TArticolo.PrezzoCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticolo.PrezzoCent');
        Result := PspInteger(Int64(Target.PrezzoCent));
      end;
    'peso':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticolo.Peso');
        Target.Peso := PspBeanFloat(Args, 0, 'TArticolo.Peso');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticolo.Peso');
        Result := PspFloat(Target.Peso);
      end;
    'attivo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticolo.Attivo');
        Target.Attivo := PspBeanBoolean(Args, 0, 'TArticolo.Attivo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticolo.Attivo');
        Result := PspBoolean(Target.Attivo);
      end;
    'grande':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticolo.Grande');
        Target.Grande := Int64(PspBeanInteger(Args, 0, 'TArticolo.Grande'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticolo.Grande');
        Result := PspInteger(Int64(Target.Grande));
      end;
    'doppio':
      begin
        PspBeanReadOnly(IsAssignment, 'TArticolo.Doppio');
        PspBeanNeedCount(Args, 0, 'TArticolo.Doppio');
        Result := PspInteger(Int64(Target.Doppio));
      end;
  else
    PspBeanNoMember('TArticolo', Member);
  end;
end;

function TArticolo_Class.TypeName: string;
begin
  Result := 'TArticolo';
end;

function TArticolo_Class.NewBean: TPspBean;
begin
  Result := TArticolo.Create();
end;

function TArticolo_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TArticolo_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TArticolo';
end;

function TArticolo_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property PrezzoCent: Int read write;' + #10
    + 'property Peso: Float64 read write;' + #10
    + 'property Attivo: Boolean read write;' + #10
    + 'property Grande: Int64 read write;' + #10
    + 'property Doppio: Int read;' + #10
    ;
end;

type
  TScadenza_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TScadenza_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TScadenza_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' domani giornia insieme unoradopo giorno alle quando visto ') >= 0;
end;

function TScadenza_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TScadenza;
begin
  Result := PspNone();
  Target := TScadenza(Bean);
  case Member of
    'domani':
      begin
        PspBeanReadOnly(IsAssignment, 'TScadenza.Domani');
        PspBeanNeedCount(Args, 0, 'TScadenza.Domani');
        Result := PspFromDate(Target.Domani());
      end;
    'giornia':
      begin
        PspBeanReadOnly(IsAssignment, 'TScadenza.GiorniA');
        PspBeanNeedCount(Args, 1, 'TScadenza.GiorniA');
        Result := PspInteger(Int64(Target.GiorniA(PspToDate(Args[0], 'TScadenza.GiorniA'))));
      end;
    'insieme':
      begin
        PspBeanReadOnly(IsAssignment, 'TScadenza.Insieme');
        PspBeanNeedCount(Args, 2, 'TScadenza.Insieme');
        Result := PspFromDateTime(Target.Insieme(PspToDate(Args[0], 'TScadenza.Insieme'), PspToTime(Args[1], 'TScadenza.Insieme')));
      end;
    'unoradopo':
      begin
        PspBeanReadOnly(IsAssignment, 'TScadenza.UnOraDopo');
        PspBeanNeedCount(Args, 1, 'TScadenza.UnOraDopo');
        Result := PspFromInstant(Target.UnOraDopo(PspToInstant(Args[0], 'TScadenza.UnOraDopo')));
      end;
    'giorno':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TScadenza.Giorno');
        Target.Giorno := PspToDate(Args[0], 'TScadenza.Giorno');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TScadenza.Giorno');
        Result := PspFromDate(Target.Giorno);
      end;
    'alle':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TScadenza.Alle');
        Target.Alle := PspToTime(Args[0], 'TScadenza.Alle');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TScadenza.Alle');
        Result := PspFromTime(Target.Alle);
      end;
    'quando':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TScadenza.Quando');
        Target.Quando := PspToDateTime(Args[0], 'TScadenza.Quando');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TScadenza.Quando');
        Result := PspFromDateTime(Target.Quando);
      end;
    'visto':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TScadenza.Visto');
        Target.Visto := PspToInstant(Args[0], 'TScadenza.Visto');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TScadenza.Visto');
        Result := PspFromInstant(Target.Visto);
      end;
  else
    PspBeanNoMember('TScadenza', Member);
  end;
end;

function TScadenza_Class.TypeName: string;
begin
  Result := 'TScadenza';
end;

function TScadenza_Class.NewBean: TPspBean;
begin
  Result := TScadenza.Create();
end;

function TScadenza_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TScadenza_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TScadenza';
end;

function TScadenza_Class.Declarations: string;
begin
  Result := ''
    + 'function Domani: TDate;' + #10
    + 'function GiorniA(Altro: TDate): Int;' + #10
    + 'function Insieme(Giorno: TDate; Ora: TTime): TDateTime;' + #10
    + 'function UnOraDopo(Momento: TInstant): TInstant;' + #10
    + 'property Giorno: TDate read write;' + #10
    + 'property Alle: TTime read write;' + #10
    + 'property Quando: TDateTime read write;' + #10
    + 'property Visto: TInstant read write;' + #10
    ;
end;

type
  TConsegna_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TConsegna_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TConsegna_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id titolo nota giorno alle quando visto ') >= 0;
end;

function TConsegna_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TConsegna;
begin
  Result := PspNone();
  Target := TConsegna(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConsegna.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TConsegna.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConsegna.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConsegna.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TConsegna.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConsegna.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'nota':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConsegna.Nota');
        Target.Nota := PspBeanText(Args, 0, 'TConsegna.Nota');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConsegna.Nota');
        Result := PspText(Target.Nota);
      end;
    'giorno':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConsegna.Giorno');
        Target.Giorno := PspToDate(Args[0], 'TConsegna.Giorno');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConsegna.Giorno');
        Result := PspFromDate(Target.Giorno);
      end;
    'alle':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConsegna.Alle');
        Target.Alle := PspToTime(Args[0], 'TConsegna.Alle');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConsegna.Alle');
        Result := PspFromTime(Target.Alle);
      end;
    'quando':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConsegna.Quando');
        Target.Quando := PspToDateTime(Args[0], 'TConsegna.Quando');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConsegna.Quando');
        Result := PspFromDateTime(Target.Quando);
      end;
    'visto':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConsegna.Visto');
        Target.Visto := PspToInstant(Args[0], 'TConsegna.Visto');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConsegna.Visto');
        Result := PspFromInstant(Target.Visto);
      end;
  else
    PspBeanNoMember('TConsegna', Member);
  end;
end;

function TConsegna_Class.TypeName: string;
begin
  Result := 'TConsegna';
end;

function TConsegna_Class.NewBean: TPspBean;
begin
  Result := TConsegna.Create();
end;

function TConsegna_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TConsegna_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TConsegna';
end;

function TConsegna_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Nota: string read write;' + #10
    + 'property Giorno: TDate read write;' + #10
    + 'property Alle: TTime read write;' + #10
    + 'property Quando: TDateTime read write;' + #10
    + 'property Visto: TInstant read write;' + #10
    ;
end;

type
  TArticoloLegato_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TArticoloLegato_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Nested: string; override;
    function Child(Bean: TPspBean; const Name: string): TPspBean; override;
    procedure SetChild(Bean: TPspBean; const Name: string; Value: TPspBean); override;
    function ItemCount(Bean: TPspBean; const Name: string): Int; override;
    function Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean; override;
    procedure AddItem(Bean: TPspBean; const Name: string; Value: TPspBean); override;
  end;

function TArticoloLegato_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id nome repartoid posto ') >= 0;
end;

function TArticoloLegato_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TArticoloLegato;
begin
  Result := PspNone();
  Target := TArticoloLegato(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticoloLegato.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TArticoloLegato.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticoloLegato.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticoloLegato.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TArticoloLegato.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticoloLegato.Nome');
        Result := PspText(Target.Nome);
      end;
    'repartoid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticoloLegato.RepartoId');
        Target.RepartoId := Int(PspBeanInteger(Args, 0, 'TArticoloLegato.RepartoId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticoloLegato.RepartoId');
        Result := PspInteger(Int64(Target.RepartoId));
      end;
    'posto':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TArticoloLegato.Posto');
        Target.Posto := Int(PspBeanInteger(Args, 0, 'TArticoloLegato.Posto'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TArticoloLegato.Posto');
        Result := PspInteger(Int64(Target.Posto));
      end;
  else
    PspBeanNoMember('TArticoloLegato', Member);
  end;
end;

function TArticoloLegato_Class.TypeName: string;
begin
  Result := 'TArticoloLegato';
end;

function TArticoloLegato_Class.NewBean: TPspBean;
begin
  Result := TArticoloLegato.Create();
end;

function TArticoloLegato_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TArticoloLegato_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TArticoloLegato';
end;

function TArticoloLegato_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property RepartoId: Int read write;' + #10
    + 'property Posto: Int read write;' + #10
    ;
end;

function TArticoloLegato_Class.Nested: string;
begin
  Result := ''
    + 'Reparto=object:TReparto write' + #10
    + 'Vicini=list:TArticoloLegato write' + #10
    ;
end;

function TArticoloLegato_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
  if Name = 'reparto' then
    Result := TArticoloLegato(Bean).Reparto;
end;

procedure TArticoloLegato_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'reparto' then
    TArticoloLegato(Bean).Reparto := TReparto(Value);
end;

function TArticoloLegato_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
  if (Name = 'vicini') and (TArticoloLegato(Bean).Vicini <> nil) then
    Result := TArticoloLegato(Bean).Vicini.Count;
end;

function TArticoloLegato_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
  if Name = 'vicini' then
    Result := TArticoloLegato(Bean).Vicini[Index];
end;

procedure TArticoloLegato_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'vicini' then
  begin
    if TArticoloLegato(Bean).Vicini = nil then
      TArticoloLegato(Bean).Vicini := TList<TArticoloLegato>.Create();
    TArticoloLegato(Bean).Vicini.Add(TArticoloLegato(Value));
  end;
end;

type
  TReparto_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TReparto_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Nested: string; override;
    function Child(Bean: TPspBean; const Name: string): TPspBean; override;
    procedure SetChild(Bean: TPspBean; const Name: string; Value: TPspBean); override;
    function ItemCount(Bean: TPspBean; const Name: string): Int; override;
    function Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean; override;
    procedure AddItem(Bean: TPspBean; const Name: string; Value: TPspBean); override;
  end;

function TReparto_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id nome ') >= 0;
end;

function TReparto_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TReparto;
begin
  Result := PspNone();
  Target := TReparto(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TReparto.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TReparto.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TReparto.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TReparto.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TReparto.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TReparto.Nome');
        Result := PspText(Target.Nome);
      end;
  else
    PspBeanNoMember('TReparto', Member);
  end;
end;

function TReparto_Class.TypeName: string;
begin
  Result := 'TReparto';
end;

function TReparto_Class.NewBean: TPspBean;
begin
  Result := TReparto.Create();
end;

function TReparto_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TReparto_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TReparto';
end;

function TReparto_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    ;
end;

function TReparto_Class.Nested: string;
begin
  Result := ''
    + 'Articoli=list:TArticoloLegato write' + #10
    ;
end;

function TReparto_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
end;

procedure TReparto_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

function TReparto_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
  if (Name = 'articoli') and (TReparto(Bean).Articoli <> nil) then
    Result := TReparto(Bean).Articoli.Count;
end;

function TReparto_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
  if Name = 'articoli' then
    Result := TReparto(Bean).Articoli[Index];
end;

procedure TReparto_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'articoli' then
  begin
    if TReparto(Bean).Articoli = nil then
      TReparto(Bean).Articoli := TList<TArticoloLegato>.Create();
    TReparto(Bean).Articoli.Add(TArticoloLegato(Value));
  end;
end;

type
  TTessera_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TTessera_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Nested: string; override;
    function Child(Bean: TPspBean; const Name: string): TPspBean; override;
    procedure SetChild(Bean: TPspBean; const Name: string; Value: TPspBean); override;
    function ItemCount(Bean: TPspBean; const Name: string): Int; override;
    function Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean; override;
    procedure AddItem(Bean: TPspBean; const Name: string; Value: TPspBean); override;
  end;

function TTessera_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id codice titolare repartoid ') >= 0;
end;

function TTessera_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TTessera;
begin
  Result := PspNone();
  Target := TTessera(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTessera.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TTessera.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTessera.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'codice':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTessera.Codice');
        Target.Codice := PspBeanText(Args, 0, 'TTessera.Codice');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTessera.Codice');
        Result := PspText(Target.Codice);
      end;
    'titolare':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTessera.Titolare');
        Target.Titolare := PspBeanText(Args, 0, 'TTessera.Titolare');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTessera.Titolare');
        Result := PspText(Target.Titolare);
      end;
    'repartoid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTessera.RepartoId');
        Target.RepartoId := Int(PspBeanInteger(Args, 0, 'TTessera.RepartoId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTessera.RepartoId');
        Result := PspInteger(Int64(Target.RepartoId));
      end;
  else
    PspBeanNoMember('TTessera', Member);
  end;
end;

function TTessera_Class.TypeName: string;
begin
  Result := 'TTessera';
end;

function TTessera_Class.NewBean: TPspBean;
begin
  Result := TTessera.Create();
end;

function TTessera_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TTessera_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TTessera';
end;

function TTessera_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Codice: string read write;' + #10
    + 'property Titolare: string read write;' + #10
    + 'property RepartoId: Int read write;' + #10
    ;
end;

function TTessera_Class.Nested: string;
begin
  Result := ''
    + 'Reparto=object:TReparto write' + #10
    ;
end;

function TTessera_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
  if Name = 'reparto' then
    Result := TTessera(Bean).Reparto;
end;

procedure TTessera_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'reparto' then
    TTessera(Bean).Reparto := TReparto(Value);
end;

function TTessera_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
end;

function TTessera_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
end;

procedure TTessera_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

type
  TConto_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TConto_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Nested: string; override;
    function Child(Bean: TPspBean; const Name: string): TPspBean; override;
    procedure SetChild(Bean: TPspBean; const Name: string; Value: TPspBean); override;
    function ItemCount(Bean: TPspBean; const Name: string): Int; override;
    function Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean; override;
    procedure AddItem(Bean: TPspBean; const Name: string; Value: TPspBean); override;
    function Stored: string; override;
    function StoredGet(Bean: TPspBean; const Name: string): TPspValue; override;
    procedure StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>); override;
  end;

function TConto_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id titolare ') >= 0;
end;

function TConto_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TConto;
begin
  Result := PspNone();
  Target := TConto(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConto.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TConto.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConto.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'titolare':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TConto.Titolare');
        Target.Titolare := PspBeanText(Args, 0, 'TConto.Titolare');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TConto.Titolare');
        Result := PspText(Target.Titolare);
      end;
  else
    PspBeanNoMember('TConto', Member);
  end;
end;

function TConto_Class.TypeName: string;
begin
  Result := 'TConto';
end;

function TConto_Class.NewBean: TPspBean;
begin
  Result := TConto.Create();
end;

function TConto_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TConto_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TConto';
end;

function TConto_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Titolare: string read write;' + #10
    ;
end;

function TConto_Class.Nested: string;
begin
  Result := ''
    + 'Movimenti=list:TArticoloLegato write hidden' + #10
    ;
end;

function TConto_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
end;

procedure TConto_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

function TConto_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
  if (Name = 'movimenti') and (TConto(Bean).Movimenti <> nil) then
    Result := TConto(Bean).Movimenti.Count;
end;

function TConto_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
  if Name = 'movimenti' then
    Result := TConto(Bean).Movimenti[Index];
end;

procedure TConto_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'movimenti' then
  begin
    if TConto(Bean).Movimenti = nil then
      TConto(Bean).Movimenti := TList<TArticoloLegato>.Create();
    TConto(Bean).Movimenti.Add(TArticoloLegato(Value));
  end;
end;

function TConto_Class.Stored: string;
begin
  Result := ''
    + 'property Impronta: string read write;' + #10
    + 'property Tentativi: Int read write;' + #10
    + 'property Scadenza: TDate read write;' + #10
    ;
end;

function TConto_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  case Name of
    'impronta': Result := PspText(TConto(Bean).Impronta);
    'tentativi': Result := PspInteger(Int64(TConto(Bean).Tentativi));
    'scadenza': Result := PspFromDate(TConto(Bean).Scadenza);
  else
    PspBeanNoMember('TConto', Name);
  end;
end;

procedure TConto_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  case Name of
    'impronta': TConto(Bean).Impronta := PspBeanText(Args, 0, 'TConto.Impronta');
    'tentativi': TConto(Bean).Tentativi := Int(PspBeanInteger(Args, 0, 'TConto.Tentativi'));
    'scadenza': TConto(Bean).Scadenza := PspToDate(Args[0], 'TConto.Scadenza');
  else
    PspBeanNoMember('TConto', Name);
  end;
end;

type
  TPratica_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TPratica_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Enums: string; override;
    function Stored: string; override;
    function StoredGet(Bean: TPspBean; const Name: string): TPspValue; override;
    procedure StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>); override;
  end;

function TPratica_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' prossimo porta id titolo stato ') >= 0;
end;

function TPratica_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TPratica;
begin
  Result := PspNone();
  Target := TPratica(Bean);
  case Member of
    'prossimo':
      begin
        PspBeanReadOnly(IsAssignment, 'TPratica.Prossimo');
        PspBeanNeedCount(Args, 0, 'TPratica.Prossimo');
        Result := PspEnumValue_TStatoPratica(Target.Prossimo());
      end;
    'porta':
      begin
        PspBeanReadOnly(IsAssignment, 'TPratica.Porta');
        PspBeanNeedCount(Args, 1, 'TPratica.Porta');
        Target.Porta(PspEnumOf_TStatoPratica(Args, 0, 'TPratica.Porta'));
      end;
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPratica.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TPratica.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPratica.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPratica.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TPratica.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPratica.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'stato':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPratica.Stato');
        Target.Stato := PspEnumOf_TStatoPratica(Args, 0, 'TPratica.Stato');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPratica.Stato');
        Result := PspEnumValue_TStatoPratica(Target.Stato);
      end;
  else
    PspBeanNoMember('TPratica', Member);
  end;
end;

function TPratica_Class.TypeName: string;
begin
  Result := 'TPratica';
end;

function TPratica_Class.NewBean: TPspBean;
begin
  Result := TPratica.Create();
end;

function TPratica_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TPratica_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TPratica';
end;

function TPratica_Class.Declarations: string;
begin
  Result := ''
    + 'function Prossimo: string;' + #10
    + 'procedure Porta(Verso: string);' + #10
    + 'property Id: Int read write;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Stato: string read write;' + #10
    ;
end;

function TPratica_Class.Enums: string;
begin
  Result := ' stato urgenza ';
end;

function TPratica_Class.Stored: string;
begin
  Result := ''
    + 'property Urgenza: string read write;' + #10
    ;
end;

function TPratica_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  case Name of
    'urgenza': Result := PspEnumValue_TUrgenza(TPratica(Bean).Urgenza);
  else
    PspBeanNoMember('TPratica', Name);
  end;
end;

procedure TPratica_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  case Name of
    'urgenza': TPratica(Bean).Urgenza := PspEnumOf_TUrgenza(Args, 0, 'TPratica.Urgenza');
  else
    PspBeanNoMember('TPratica', Name);
  end;
end;

type
  TContatore_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TContatore_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TContatore_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' avanti modulo valore ') >= 0;
end;

function TContatore_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TContatore;
begin
  Result := PspNone();
  Target := TContatore(Bean);
  case Member of
    'avanti':
      begin
        PspBeanReadOnly(IsAssignment, 'TContatore.Avanti');
        PspBeanNeedCount(Args, 0, 'TContatore.Avanti');
        Result := PspInteger(Int64(Target.Avanti()));
      end;
    'modulo':
      begin
        PspBeanReadOnly(IsAssignment, 'TContatore.Modulo');
        PspBeanNeedCount(Args, 0, 'TContatore.Modulo');
        Result := PspText(Target.Modulo());
      end;
    'valore':
      begin
        PspBeanReadOnly(IsAssignment, 'TContatore.Valore');
        PspBeanNeedCount(Args, 0, 'TContatore.Valore');
        Result := PspInteger(Int64(Target.Valore));
      end;
  else
    PspBeanNoMember('TContatore', Member);
  end;
end;

function TContatore_Class.TypeName: string;
begin
  Result := 'TContatore';
end;

function TContatore_Class.NewBean: TPspBean;
begin
  Result := TContatore.Create();
end;

function TContatore_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TContatore_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TContatore';
end;

function TContatore_Class.Declarations: string;
begin
  Result := ''
    + 'function Avanti: Int;' + #10
    + 'function Modulo: string;' + #10
    + 'property Valore: Int read;' + #10
    ;
end;

initialization
  PspBeans().Provide(TConNome_Class.Create());
  PspBeans().Provide(TPunto_Class.Create());
  PspBeans().Provide(TArticolo_Class.Create());
  PspBeans().Provide(TScadenza_Class.Create());
  PspBeans().Provide(TConsegna_Class.Create());
  PspBeans().Provide(TArticoloLegato_Class.Create());
  PspBeans().Provide(TReparto_Class.Create());
  PspBeans().Provide(TTessera_Class.Create());
  PspBeans().Provide(TConto_Class.Create());
  PspBeans().Provide(TPratica_Class.Create());
  PspBeans().Provide(TContatore_Class.Create());

end.
