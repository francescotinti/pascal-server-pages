{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit testactionsgen;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, testcontrollers, pspdao, StrUtils, pspdispatch, pspform, psptable, pspjson, pspcontext, pspauth, pspoidc, psppassword, testbeans;

type
  TRigaDiProva_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TRigaDiProva_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TRigaDiProva_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' prodotto quanti ') >= 0;
end;

function TRigaDiProva_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TRigaDiProva;
begin
  Result := PspNone();
  Target := TRigaDiProva(Bean);
  case Member of
    'prodotto':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaDiProva.Prodotto');
        Target.Prodotto := Int(PspBeanInteger(Args, 0, 'TRigaDiProva.Prodotto'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaDiProva.Prodotto');
        Result := PspInteger(Int64(Target.Prodotto));
      end;
    'quanti':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaDiProva.Quanti');
        Target.Quanti := Int(PspBeanInteger(Args, 0, 'TRigaDiProva.Quanti'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaDiProva.Quanti');
        Result := PspInteger(Int64(Target.Quanti));
      end;
  else
    PspBeanNoMember('TRigaDiProva', Member);
  end;
end;

function TRigaDiProva_Class.TypeName: string;
begin
  Result := 'TRigaDiProva';
end;

function TRigaDiProva_Class.NewBean: TPspBean;
begin
  Result := TRigaDiProva.Create();
end;

function TRigaDiProva_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TRigaDiProva_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TRigaDiProva';
end;

function TRigaDiProva_Class.Declarations: string;
begin
  Result := ''
    + 'property Prodotto: Int read write;' + #10
    + 'property Quanti: Int read write;' + #10
    ;
end;

type
  TIndirizzoDiProva_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TIndirizzoDiProva_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TIndirizzoDiProva_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' via citta ') >= 0;
end;

function TIndirizzoDiProva_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TIndirizzoDiProva;
begin
  Result := PspNone();
  Target := TIndirizzoDiProva(Bean);
  case Member of
    'via':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TIndirizzoDiProva.Via');
        Target.Via := PspBeanText(Args, 0, 'TIndirizzoDiProva.Via');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TIndirizzoDiProva.Via');
        Result := PspText(Target.Via);
      end;
    'citta':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TIndirizzoDiProva.Citta');
        Target.Citta := PspBeanText(Args, 0, 'TIndirizzoDiProva.Citta');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TIndirizzoDiProva.Citta');
        Result := PspText(Target.Citta);
      end;
  else
    PspBeanNoMember('TIndirizzoDiProva', Member);
  end;
end;

function TIndirizzoDiProva_Class.TypeName: string;
begin
  Result := 'TIndirizzoDiProva';
end;

function TIndirizzoDiProva_Class.NewBean: TPspBean;
begin
  Result := TIndirizzoDiProva.Create();
end;

function TIndirizzoDiProva_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TIndirizzoDiProva_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TIndirizzoDiProva';
end;

function TIndirizzoDiProva_Class.Declarations: string;
begin
  Result := ''
    + 'property Via: string read write;' + #10
    + 'property Citta: string read write;' + #10
    ;
end;

type
  TOrdineDiProva_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TOrdineDiProva_Class = class(TPspBeanClass)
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

function TOrdineDiProva_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' cliente ') >= 0;
end;

function TOrdineDiProva_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TOrdineDiProva;
begin
  Result := PspNone();
  Target := TOrdineDiProva(Bean);
  case Member of
    'cliente':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdineDiProva.Cliente');
        Target.Cliente := PspBeanText(Args, 0, 'TOrdineDiProva.Cliente');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdineDiProva.Cliente');
        Result := PspText(Target.Cliente);
      end;
  else
    PspBeanNoMember('TOrdineDiProva', Member);
  end;
end;

function TOrdineDiProva_Class.TypeName: string;
begin
  Result := 'TOrdineDiProva';
end;

function TOrdineDiProva_Class.NewBean: TPspBean;
begin
  Result := TOrdineDiProva.Create();
end;

function TOrdineDiProva_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TOrdineDiProva_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TOrdineDiProva';
end;

function TOrdineDiProva_Class.Declarations: string;
begin
  Result := ''
    + 'property Cliente: string read write;' + #10
    ;
end;

function TOrdineDiProva_Class.Nested: string;
begin
  Result := ''
    + 'Indirizzo=object:TIndirizzoDiProva write' + #10
    + 'Righe=list:TRigaDiProva write' + #10
    + 'Archiviate=list:TRigaDiProva' + #10
    ;
end;

function TOrdineDiProva_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
  if Name = 'indirizzo' then
    Result := TOrdineDiProva(Bean).Indirizzo;
end;

procedure TOrdineDiProva_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'indirizzo' then
    TOrdineDiProva(Bean).Indirizzo := TIndirizzoDiProva(Value);
end;

function TOrdineDiProva_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
  if (Name = 'righe') and (TOrdineDiProva(Bean).Righe <> nil) then
    Result := TOrdineDiProva(Bean).Righe.Count;
  if (Name = 'archiviate') and (TOrdineDiProva(Bean).Archiviate <> nil) then
    Result := TOrdineDiProva(Bean).Archiviate.Count;
end;

function TOrdineDiProva_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
  if Name = 'righe' then
    Result := TOrdineDiProva(Bean).Righe[Index];
  if Name = 'archiviate' then
    Result := TOrdineDiProva(Bean).Archiviate[Index];
end;

procedure TOrdineDiProva_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'righe' then
  begin
    if TOrdineDiProva(Bean).Righe = nil then
      TOrdineDiProva(Bean).Righe := TList<TRigaDiProva>.Create();
    TOrdineDiProva(Bean).Righe.Add(TRigaDiProva(Value));
  end;
end;

type
  TDatiDiProva_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TDatiDiProva_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TDatiDiProva_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nome quanti attivo prezzo ruolo ') >= 0;
end;

function TDatiDiProva_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TDatiDiProva;
begin
  Result := PspNone();
  Target := TDatiDiProva(Bean);
  case Member of
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TDatiDiProva.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Nome');
        Result := PspText(Target.Nome);
      end;
    'quanti':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Quanti');
        Target.Quanti := Int(PspBeanInteger(Args, 0, 'TDatiDiProva.Quanti'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Quanti');
        Result := PspInteger(Int64(Target.Quanti));
      end;
    'attivo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Attivo');
        Target.Attivo := PspBeanBoolean(Args, 0, 'TDatiDiProva.Attivo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Attivo');
        Result := PspBoolean(Target.Attivo);
      end;
    'prezzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Prezzo');
        Target.Prezzo := PspBeanFloat(Args, 0, 'TDatiDiProva.Prezzo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Prezzo');
        Result := PspFloat(Target.Prezzo);
      end;
    'ruolo':
      begin
        PspBeanReadOnly(IsAssignment, 'TDatiDiProva.Ruolo');
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Ruolo');
        Result := PspText(Target.Ruolo);
      end;
  else
    PspBeanNoMember('TDatiDiProva', Member);
  end;
end;

function TDatiDiProva_Class.TypeName: string;
begin
  Result := 'TDatiDiProva';
end;

function TDatiDiProva_Class.NewBean: TPspBean;
begin
  Result := TDatiDiProva.Create();
end;

function TDatiDiProva_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TDatiDiProva_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TDatiDiProva';
end;

function TDatiDiProva_Class.Declarations: string;
begin
  Result := ''
    + 'property Nome: string read write;' + #10
    + 'property Quanti: Int read write;' + #10
    + 'property Attivo: Boolean read write;' + #10
    + 'property Prezzo: Float64 read write;' + #10
    + 'property Ruolo: string read;' + #10
    ;
end;

type
  TDateDiProva_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TDateDiProva_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TDateDiProva_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nascita sveglia quando ') >= 0;
end;

function TDateDiProva_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TDateDiProva;
begin
  Result := PspNone();
  Target := TDateDiProva(Bean);
  case Member of
    'nascita':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDateDiProva.Nascita');
        Target.Nascita := PspToDate(Args[0], 'TDateDiProva.Nascita');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDateDiProva.Nascita');
        Result := PspFromDate(Target.Nascita);
      end;
    'sveglia':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDateDiProva.Sveglia');
        Target.Sveglia := PspToTime(Args[0], 'TDateDiProva.Sveglia');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDateDiProva.Sveglia');
        Result := PspFromTime(Target.Sveglia);
      end;
    'quando':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDateDiProva.Quando');
        Target.Quando := PspToDateTime(Args[0], 'TDateDiProva.Quando');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDateDiProva.Quando');
        Result := PspFromDateTime(Target.Quando);
      end;
  else
    PspBeanNoMember('TDateDiProva', Member);
  end;
end;

function TDateDiProva_Class.TypeName: string;
begin
  Result := 'TDateDiProva';
end;

function TDateDiProva_Class.NewBean: TPspBean;
begin
  Result := TDateDiProva.Create();
end;

function TDateDiProva_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TDateDiProva_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TDateDiProva';
end;

function TDateDiProva_Class.Declarations: string;
begin
  Result := ''
    + 'property Nascita: TDate read write;' + #10
    + 'property Sveglia: TTime read write;' + #10
    + 'property Quando: TDateTime read write;' + #10
    ;
end;

type
  TCtlAzioni_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TCtlAzioni_Actions.TypeName: string;
begin
  Result := 'TCtlAzioni';
end;

function TCtlAzioni_Actions.NewController: TPspController;
begin
  Result := TCtlAzioni.Create();
end;

function TCtlAzioni_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda salva togli cerca registra corpo esiti ordina pagina prenota ') >= 0);
end;

procedure TCtlAzioni_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TCtlAzioni;
begin
  Target := TCtlAzioni(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'salva':
      Target.Salva(Int(PspActionInteger(Controller, 'Id')), PspActionText(Controller, 'Campo'));
    'togli':
      Target.Togli(Int(PspActionInteger(Controller, 'Id')));
    'cerca':
      Target.Cerca(PspActionText(Controller, 'Testo'), Int(PspActionInteger(Controller, 'Pagina')), PspActionBoolean(Controller, 'Solo'), PspActionFloat(Controller, 'Prezzo'));
    'registra':
      Target.Registra(Int(PspActionInteger(Controller, 'Id')), TDatiDiProva(PspActionObject(Controller, TDatiDiProva.Create())));
    'corpo':
      Target.Corpo(PspActionText(Controller, 'Righe'));
    'esiti':
      Target.Esiti(PspActionText(Controller, 'Quale'));
    'ordina':
      Target.Ordina(TOrdineDiProva(PspActionObject(Controller, TOrdineDiProva.Create())));
    'pagina':
      Target.Pagina(Int(PspActionInteger(Controller, 'Numero')));
    'prenota':
      Target.Prenota(PspActionDate(Controller, 'Giorno'), PspActionTime(Controller, 'Alle'), PspActionDateTime(Controller, 'Entro'), TDateDiProva(PspActionObject(Controller, TDateDiProva.Create())));
  else
    PspBeanNoMember('TCtlAzioni', Action);
  end;
end;

type
  TCtlAzioniChiuse_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TCtlAzioniChiuse_Actions.TypeName: string;
begin
  Result := 'TCtlAzioniChiuse';
end;

function TCtlAzioniChiuse_Actions.NewController: TPspController;
begin
  Result := TCtlAzioniChiuse.Create();
end;

function TCtlAzioniChiuse_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda salva togli cerca registra corpo esiti ordina pagina prenota ') >= 0);
end;

procedure TCtlAzioniChiuse_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TCtlAzioniChiuse;
begin
  Target := TCtlAzioniChiuse(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'salva':
      Target.Salva(Int(PspActionInteger(Controller, 'Id')), PspActionText(Controller, 'Campo'));
    'togli':
      Target.Togli(Int(PspActionInteger(Controller, 'Id')));
    'cerca':
      Target.Cerca(PspActionText(Controller, 'Testo'), Int(PspActionInteger(Controller, 'Pagina')), PspActionBoolean(Controller, 'Solo'), PspActionFloat(Controller, 'Prezzo'));
    'registra':
      Target.Registra(Int(PspActionInteger(Controller, 'Id')), TDatiDiProva(PspActionObject(Controller, TDatiDiProva.Create())));
    'corpo':
      Target.Corpo(PspActionText(Controller, 'Righe'));
    'esiti':
      Target.Esiti(PspActionText(Controller, 'Quale'));
    'ordina':
      Target.Ordina(TOrdineDiProva(PspActionObject(Controller, TOrdineDiProva.Create())));
    'pagina':
      Target.Pagina(Int(PspActionInteger(Controller, 'Numero')));
    'prenota':
      Target.Prenota(PspActionDate(Controller, 'Giorno'), PspActionTime(Controller, 'Alle'), PspActionDateTime(Controller, 'Entro'), TDateDiProva(PspActionObject(Controller, TDateDiProva.Create())));
  else
    PspBeanNoMember('TCtlAzioniChiuse', Action);
  end;
end;

type
  TCtlApi_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TCtlApi_Actions.TypeName: string;
begin
  Result := 'TCtlApi';
end;

function TCtlApi_Actions.NewController: TPspController;
begin
  Result := TCtlApi.Create();
end;

function TCtlApi_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' crea stato ') >= 0);
end;

procedure TCtlApi_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TCtlApi;
begin
  Target := TCtlApi(Controller);
  case Action of
    'crea':
      Target.Crea(TRigaDiProva(PspActionObject(Controller, TRigaDiProva.Create())));
    'stato':
      Target.Stato();
  else
    PspBeanNoMember('TCtlApi', Action);
  end;
end;

type
  TCtlAccesso_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TCtlAccesso_Actions.TypeName: string;
begin
  Result := 'TCtlAccesso';
end;

function TCtlAccesso_Actions.NewController: TPspController;
begin
  Result := TCtlAccesso.Create();
end;

function TCtlAccesso_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' entra daicodice avvia indirizzo conferma fattore spegni riserva ricontrolla riparti rientra attesa parti dalfornitore partenzavecchia chi esci tieni modulo invio monouso guarda usa lascia invecchia pulisci ricorda torna prepara gettone gettoni revoca scade ') >= 0);
end;

procedure TCtlAccesso_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TCtlAccesso;
begin
  Target := TCtlAccesso(Controller);
  case Action of
    'entra':
      Target.Entra(PspActionText(Controller, 'Nome'), PspActionText(Controller, 'Parola'));
    'daicodice':
      Target.DaiCodice(PspActionText(Controller, 'Codice'));
    'avvia':
      Target.Avvia();
    'indirizzo':
      Target.Indirizzo();
    'conferma':
      Target.Conferma(PspActionText(Controller, 'Codice'));
    'fattore':
      Target.Fattore();
    'spegni':
      Target.Spegni(PspActionText(Controller, 'Chi'));
    'riserva':
      Target.Riserva();
    'ricontrolla':
      Target.Ricontrolla(PspActionText(Controller, 'Codice'));
    'riparti':
      Target.Riparti();
    'rientra':
      Target.Rientra();
    'attesa':
      Target.Attesa();
    'parti':
      Target.Parti();
    'dalfornitore':
      Target.DalFornitore(PspActionText(Controller, 'Codice'), PspActionText(Controller, 'Stato'));
    'partenzavecchia':
      Target.PartenzaVecchia();
    'chi':
      Target.Chi();
    'esci':
      Target.Esci();
    'tieni':
      Target.Tieni();
    'modulo':
      Target.Modulo();
    'invio':
      Target.Invio();
    'monouso':
      Target.Monouso(PspActionText(Controller, 'Scopo'), PspActionText(Controller, 'Carico'), Int(PspActionInteger(Controller, 'Minuti')));
    'guarda':
      Target.Guarda(PspActionText(Controller, 'Scopo'), PspActionText(Controller, 'Valore'));
    'usa':
      Target.Usa(PspActionText(Controller, 'Scopo'), PspActionText(Controller, 'Valore'));
    'lascia':
      Target.Lascia(PspActionText(Controller, 'Scopo'), PspActionText(Controller, 'Carico'));
    'invecchia':
      Target.Invecchia();
    'pulisci':
      Target.Pulisci();
    'ricorda':
      Target.Ricorda(PspActionText(Controller, 'Dove'));
    'torna':
      Target.Torna();
    'prepara':
      Target.Prepara();
    'gettone':
      Target.Gettone(PspActionText(Controller, 'Nome'), PspActionText(Controller, 'Ambito'), Int(PspActionInteger(Controller, 'Giorni')));
    'gettoni':
      Target.Gettoni();
    'revoca':
      Target.Revoca(PspActionText(Controller, 'Quale'));
    'scade':
      Target.Scade(PspActionText(Controller, 'Quale'));
  else
    PspBeanNoMember('TCtlAccesso', Action);
  end;
end;

function TCtlProva_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlProva.Create();
end;

procedure TCtlProva_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlProva_Wiring.TypeName: string;
begin
  Result := 'TCtlProva';
end;

function TCtlProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlProva_Wiring.Lineage: string;
begin
  Result := ' tctlprova tpspcontroller ';
end;

function TCtlProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlProva_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlProva_Create;
end;

function TCtlProva_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlProva_Assign;
end;

function TCtlProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlProva_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlProva;
end;

function TCtlSoloGet_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlSoloGet.Create();
end;

procedure TCtlSoloGet_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlSoloGet_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlSoloGet_Wiring.TypeName: string;
begin
  Result := 'TCtlSoloGet';
end;

function TCtlSoloGet_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlSoloGet_Wiring.Lineage: string;
begin
  Result := ' tctlsologet tpspcontroller ';
end;

function TCtlSoloGet_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlSoloGet_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlSoloGet_Create;
end;

function TCtlSoloGet_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlSoloGet_Assign;
end;

function TCtlSoloGet_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlSoloGet_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlSoloGet;
end;

function TCtlSenzaToken_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlSenzaToken.Create();
end;

procedure TCtlSenzaToken_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlSenzaToken_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlSenzaToken_Wiring.TypeName: string;
begin
  Result := 'TCtlSenzaToken';
end;

function TCtlSenzaToken_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlSenzaToken_Wiring.Lineage: string;
begin
  Result := ' tctlsenzatoken tpspcontroller ';
end;

function TCtlSenzaToken_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlSenzaToken_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlSenzaToken_Create;
end;

function TCtlSenzaToken_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlSenzaToken_Assign;
end;

function TCtlSenzaToken_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlSenzaToken_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlSenzaToken;
end;

function TCtlTutto_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlTutto.Create();
end;

procedure TCtlTutto_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlTutto_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlTutto_Wiring.TypeName: string;
begin
  Result := 'TCtlTutto';
end;

function TCtlTutto_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlTutto_Wiring.Lineage: string;
begin
  Result := ' tctltutto tpspcontroller ';
end;

function TCtlTutto_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlTutto_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlTutto_Create;
end;

function TCtlTutto_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlTutto_Assign;
end;

function TCtlTutto_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlTutto_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlTutto;
end;

function TCtlAiuti_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlAiuti.Create();
end;

procedure TCtlAiuti_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlAiuti_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlAiuti_Wiring.TypeName: string;
begin
  Result := 'TCtlAiuti';
end;

function TCtlAiuti_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlAiuti_Wiring.Lineage: string;
begin
  Result := ' tctlaiuti tpspcontroller ';
end;

function TCtlAiuti_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlAiuti_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlAiuti_Create;
end;

function TCtlAiuti_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlAiuti_Assign;
end;

function TCtlAiuti_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAiuti_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlAiuti;
end;

function TGuardiaProva_Create(Session: TPspDbSession): TObject;
begin
  Result := TGuardiaProva.Create();
end;

procedure TGuardiaProva_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TGuardiaProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function InterceptorClass: TPspInterceptorClass; override;
  end;

function TGuardiaProva_Wiring.TypeName: string;
begin
  Result := 'TGuardiaProva';
end;

function TGuardiaProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TGuardiaProva_Wiring.Lineage: string;
begin
  Result := ' tguardiaprova tpspinterceptor ';
end;

function TGuardiaProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TGuardiaProva_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TGuardiaProva_Create;
end;

function TGuardiaProva_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TGuardiaProva_Assign;
end;

function TGuardiaProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGuardiaProva_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TGuardiaProva;
end;

function TGuardiaZona_Create(Session: TPspDbSession): TObject;
begin
  Result := TGuardiaZona.Create();
end;

procedure TGuardiaZona_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TGuardiaZona_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function InterceptorClass: TPspInterceptorClass; override;
  end;

function TGuardiaZona_Wiring.TypeName: string;
begin
  Result := 'TGuardiaZona';
end;

function TGuardiaZona_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TGuardiaZona_Wiring.Lineage: string;
begin
  Result := ' tguardiazona tpspinterceptor ';
end;

function TGuardiaZona_Wiring.Properties: string;
begin
  Result := '';
end;

function TGuardiaZona_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TGuardiaZona_Create;
end;

function TGuardiaZona_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TGuardiaZona_Assign;
end;

function TGuardiaZona_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGuardiaZona_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TGuardiaZona;
end;

function TDaoProva_Create(Session: TPspDbSession): TObject;
begin
  Result := TDaoProva.Create(Session);
end;

procedure TDaoProva_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TDaoProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TDaoProva_Wiring.TypeName: string;
begin
  Result := 'TDaoProva';
end;

function TDaoProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TDaoProva_Wiring.Lineage: string;
begin
  Result := ' tdaoprova tpspdao ';
end;

function TDaoProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TDaoProva_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TDaoProva_Create;
end;

function TDaoProva_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TDaoProva_Assign;
end;

function TDaoProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TDaoDichiarato_Transactional = class(TDaoDichiarato)
  public
    procedure DueDichiarate(const Primo, Secondo: string); override;
    procedure UnoPoiGuasto(const Nome: string); override;
    function UnoEConta(const Nome: string): Int; override;
    function ContaInLettura: Int; override;
    procedure ScriveInLettura(const Nome: string); override;
    procedure UnoSullaBase(const Nome: string); override;
    procedure SuUnaBaseCheManca; override;
    procedure UnoAParte(const Nome: string); override;
  end;

procedure TDaoDichiarato_Transactional.DueDichiarate(const Primo, Secondo: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.DueDichiarate', '');
    inherited DueDichiarate(Primo, Secondo);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TDaoDichiarato_Transactional.UnoPoiGuasto(const Nome: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.UnoPoiGuasto', '');
    inherited UnoPoiGuasto(Nome);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TDaoDichiarato_Transactional.UnoEConta(const Nome: string): Int;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.UnoEConta', '');
    Result := inherited UnoEConta(Nome);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TDaoDichiarato_Transactional.ContaInLettura: Int;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.ContaInLettura', 'read-only');
    Result := inherited ContaInLettura();
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TDaoDichiarato_Transactional.ScriveInLettura(const Nome: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.ScriveInLettura', 'read-only');
    inherited ScriveInLettura(Nome);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TDaoDichiarato_Transactional.UnoSullaBase(const Nome: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.UnoSullaBase', 'db=prova');
    inherited UnoSullaBase(Nome);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TDaoDichiarato_Transactional.SuUnaBaseCheManca;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.SuUnaBaseCheManca', 'read-only, db=manca');
    inherited SuUnaBaseCheManca();
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TDaoDichiarato_Transactional.UnoAParte(const Nome: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TDaoDichiarato.UnoAParte', 'requires-new');
    inherited UnoAParte(Nome);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TDaoDichiarato_Create(Session: TPspDbSession): TObject;
begin
  Result := TDaoDichiarato_Transactional.Create(Session);
end;

procedure TDaoDichiarato_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TDaoDichiarato_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TDaoDichiarato_Wiring.TypeName: string;
begin
  Result := 'TDaoDichiarato';
end;

function TDaoDichiarato_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TDaoDichiarato_Wiring.Lineage: string;
begin
  Result := ' tdaodichiarato tpspdao ';
end;

function TDaoDichiarato_Wiring.Properties: string;
begin
  Result := '';
end;

function TDaoDichiarato_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TDaoDichiarato_Create;
end;

function TDaoDichiarato_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TDaoDichiarato_Assign;
end;

function TDaoDichiarato_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TServizioDichiarato_Transactional = class(TServizioDichiarato)
  protected
    function Dentro: Boolean; override;
  public
    procedure TreInsieme(const Primo, Secondo, Terzo: string); override;
    procedure TaceIlGuasto(const Nome: string); override;
    procedure UnoAParteEGuasto(const Nome: string); override;
  end;

function TServizioDichiarato_Transactional.Dentro: Boolean;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), '', 'TServizioDichiarato.Dentro', '');
    Result := inherited Dentro();
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TServizioDichiarato_Transactional.TreInsieme(const Primo, Secondo, Terzo: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), '', 'TServizioDichiarato.TreInsieme', '');
    inherited TreInsieme(Primo, Secondo, Terzo);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TServizioDichiarato_Transactional.TaceIlGuasto(const Nome: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), '', 'TServizioDichiarato.TaceIlGuasto', '');
    inherited TaceIlGuasto(Nome);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TServizioDichiarato_Transactional.UnoAParteEGuasto(const Nome: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), '', 'TServizioDichiarato.UnoAParteEGuasto', '');
    inherited UnoAParteEGuasto(Nome);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TServizioDichiarato_Create(Session: TPspDbSession): TObject;
begin
  Result := TServizioDichiarato_Transactional.Create();
end;

procedure TServizioDichiarato_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TServizioDichiarato(Target).Dao := TDaoDichiarato(Value);
  end;
end;

type
  TServizioDichiarato_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TServizioDichiarato_Wiring.TypeName: string;
begin
  Result := 'TServizioDichiarato';
end;

function TServizioDichiarato_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TServizioDichiarato_Wiring.Lineage: string;
begin
  Result := ' tserviziodichiarato tpspservice ';
end;

function TServizioDichiarato_Wiring.Properties: string;
begin
  Result := 'Dao=object:TDaoDichiarato' + #10 + '';
end;

function TServizioDichiarato_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TServizioDichiarato_Create;
end;

function TServizioDichiarato_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TServizioDichiarato_Assign;
end;

function TServizioDichiarato_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlDichiarato_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlDichiarato.Create();
end;

procedure TCtlDichiarato_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TCtlDichiarato(Target).Dao := TDaoDichiarato(Value);
    1: TCtlDichiarato(Target).Servizio := TServizioDichiarato(Value);
  end;
end;

type
  TCtlDichiarato_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlDichiarato_Wiring.TypeName: string;
begin
  Result := 'TCtlDichiarato';
end;

function TCtlDichiarato_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlDichiarato_Wiring.Lineage: string;
begin
  Result := ' tctldichiarato tpspcontroller ';
end;

function TCtlDichiarato_Wiring.Properties: string;
begin
  Result := 'Dao=object:TDaoDichiarato' + #10 + 'Servizio=object:TServizioDichiarato' + #10 + '';
end;

function TCtlDichiarato_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlDichiarato_Create;
end;

function TCtlDichiarato_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlDichiarato_Assign;
end;

function TCtlDichiarato_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlDichiarato_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlDichiarato;
end;

function TCtlAzioni_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlAzioni.Create();
end;

procedure TCtlAzioni_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlAzioni_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlAzioni_Wiring.TypeName: string;
begin
  Result := 'TCtlAzioni';
end;

function TCtlAzioni_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlAzioni_Wiring.Lineage: string;
begin
  Result := ' tctlazioni tpspcontroller ';
end;

function TCtlAzioni_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlAzioni_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlAzioni_Create;
end;

function TCtlAzioni_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlAzioni_Assign;
end;

function TCtlAzioni_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAzioni_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlAzioni;
end;

function TCtlAzioniChiuse_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlAzioniChiuse.Create();
end;

procedure TCtlAzioniChiuse_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlAzioniChiuse_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlAzioniChiuse_Wiring.TypeName: string;
begin
  Result := 'TCtlAzioniChiuse';
end;

function TCtlAzioniChiuse_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlAzioniChiuse_Wiring.Lineage: string;
begin
  Result := ' tctlazionichiuse tctlazioni tpspcontroller ';
end;

function TCtlAzioniChiuse_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlAzioniChiuse_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlAzioniChiuse_Create;
end;

function TCtlAzioniChiuse_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlAzioniChiuse_Assign;
end;

function TCtlAzioniChiuse_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAzioniChiuse_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlAzioniChiuse;
end;

function TErroriDiProva_Create(Session: TPspDbSession): TObject;
begin
  Result := TErroriDiProva.Create();
end;

procedure TErroriDiProva_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TErroriDiProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ErrorHandlerClass: TPspErrorHandlerClass; override;
  end;

function TErroriDiProva_Wiring.TypeName: string;
begin
  Result := 'TErroriDiProva';
end;

function TErroriDiProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkErrorHandler;
end;

function TErroriDiProva_Wiring.Lineage: string;
begin
  Result := ' terroridiprova tpsperrorhandler ';
end;

function TErroriDiProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TErroriDiProva_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TErroriDiProva_Create;
end;

function TErroriDiProva_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TErroriDiProva_Assign;
end;

function TErroriDiProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TErroriDiProva_Wiring.ErrorHandlerClass: TPspErrorHandlerClass;
begin
  Result := TErroriDiProva;
end;

function TContatoreProva_Create(Session: TPspDbSession): TObject;
begin
  Result := TContatoreProva.Create();
end;

procedure TContatoreProva_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TContatoreProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TContatoreProva_Wiring.TypeName: string;
begin
  Result := 'TContatoreProva';
end;

function TContatoreProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TContatoreProva_Wiring.Lineage: string;
begin
  Result := ' tcontatoreprova tpspservice ';
end;

function TContatoreProva_Wiring.Properties: string;
begin
  Result := 'Nome=text' + #10 + 'Passo=integer' + #10 + 'Attivo=boolean' + #10 + 'Peso=float' + #10 + '';
end;

function TContatoreProva_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TContatoreProva_Create;
end;

function TContatoreProva_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TContatoreProva_Assign;
end;

function TContatoreProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'nome': TContatoreProva(Target).Nome := Text;
    'passo': TContatoreProva(Target).Passo := Int(PspWiringInteger(Text));
    'attivo': TContatoreProva(Target).Attivo := PspWiringBoolean(Text);
    'peso': TContatoreProva(Target).Peso := PspWiringFloat(Text);
  else
    Result := False;
  end;
end;

function TContatoreDoppio_Create(Session: TPspDbSession): TObject;
begin
  Result := TContatoreDoppio.Create();
end;

procedure TContatoreDoppio_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TContatoreDoppio_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TContatoreDoppio_Wiring.TypeName: string;
begin
  Result := 'TContatoreDoppio';
end;

function TContatoreDoppio_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TContatoreDoppio_Wiring.Lineage: string;
begin
  Result := ' tcontatoredoppio tcontatoreprova tpspservice ';
end;

function TContatoreDoppio_Wiring.Properties: string;
begin
  Result := 'Nome=text' + #10 + 'Passo=integer' + #10 + 'Attivo=boolean' + #10 + 'Peso=float' + #10 + '';
end;

function TContatoreDoppio_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TContatoreDoppio_Create;
end;

function TContatoreDoppio_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TContatoreDoppio_Assign;
end;

function TContatoreDoppio_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'nome': TContatoreDoppio(Target).Nome := Text;
    'passo': TContatoreDoppio(Target).Passo := Int(PspWiringInteger(Text));
    'attivo': TContatoreDoppio(Target).Attivo := PspWiringBoolean(Text);
    'peso': TContatoreDoppio(Target).Peso := PspWiringFloat(Text);
  else
    Result := False;
  end;
end;

function TContatoreLegato_Create(Session: TPspDbSession): TObject;
begin
  Result := TContatoreLegato.Create();
end;

procedure TContatoreLegato_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TContatoreLegato(Target).Archivio := TArchivioProva(Value);
  end;
end;

type
  TContatoreLegato_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TContatoreLegato_Wiring.TypeName: string;
begin
  Result := 'TContatoreLegato';
end;

function TContatoreLegato_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TContatoreLegato_Wiring.Lineage: string;
begin
  Result := ' tcontatorelegato tcontatoreprova tpspservice ';
end;

function TContatoreLegato_Wiring.Properties: string;
begin
  Result := 'Archivio=object:TArchivioProva' + #10 + 'Nome=text' + #10 + 'Passo=integer' + #10 + 'Attivo=boolean' + #10 + 'Peso=float' + #10 + '';
end;

function TContatoreLegato_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TContatoreLegato_Create;
end;

function TContatoreLegato_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TContatoreLegato_Assign;
end;

function TContatoreLegato_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'nome': TContatoreLegato(Target).Nome := Text;
    'passo': TContatoreLegato(Target).Passo := Int(PspWiringInteger(Text));
    'attivo': TContatoreLegato(Target).Attivo := PspWiringBoolean(Text);
    'peso': TContatoreLegato(Target).Peso := PspWiringFloat(Text);
  else
    Result := False;
  end;
end;

function TArchivioProva_Create(Session: TPspDbSession): TObject;
begin
  Result := TArchivioProva.Create();
end;

procedure TArchivioProva_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TArchivioProva(Target).Dao := TDaoProva(Value);
    1: TArchivioProva(Target).Contatore := TContatoreProva(Value);
  end;
end;

type
  TArchivioProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TArchivioProva_Wiring.TypeName: string;
begin
  Result := 'TArchivioProva';
end;

function TArchivioProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TArchivioProva_Wiring.Lineage: string;
begin
  Result := ' tarchivioprova tpspservice ';
end;

function TArchivioProva_Wiring.Properties: string;
begin
  Result := 'Dao=object:TDaoProva' + #10 + 'Contatore=object:TContatoreProva' + #10 + '';
end;

function TArchivioProva_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TArchivioProva_Create;
end;

function TArchivioProva_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TArchivioProva_Assign;
end;

function TArchivioProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function THealthProbe_Create(Session: TPspDbSession): TObject;
begin
  Result := THealthProbe.Create();
end;

procedure THealthProbe_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  THealthProbe_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function THealthProbe_Wiring.TypeName: string;
begin
  Result := 'THealthProbe';
end;

function THealthProbe_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function THealthProbe_Wiring.Lineage: string;
begin
  Result := ' thealthprobe tpsphealthcheck ';
end;

function THealthProbe_Wiring.Properties: string;
begin
  Result := 'Problem=text' + #10 + '';
end;

function THealthProbe_Wiring.Creator: TPspCreateFunction;
begin
  Result := @THealthProbe_Create;
end;

function THealthProbe_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @THealthProbe_Assign;
end;

function THealthProbe_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'problem': THealthProbe(Target).Problem := Text;
  else
    Result := False;
  end;
end;

function TJobProbe_Create(Session: TPspDbSession): TObject;
begin
  Result := TJobProbe.Create();
end;

procedure TJobProbe_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TJobProbe(Target).Dao := TDaoProva(Value);
  end;
end;

type
  TJobProbe_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TJobProbe_Wiring.TypeName: string;
begin
  Result := 'TJobProbe';
end;

function TJobProbe_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TJobProbe_Wiring.Lineage: string;
begin
  Result := ' tjobprobe tpspjob ';
end;

function TJobProbe_Wiring.Properties: string;
begin
  Result := 'Dao=object:TDaoProva' + #10 + 'Mode=text' + #10 + '';
end;

function TJobProbe_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TJobProbe_Create;
end;

function TJobProbe_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TJobProbe_Assign;
end;

function TJobProbe_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'mode': TJobProbe(Target).Mode := Text;
  else
    Result := False;
  end;
end;

function TCtlIniettato_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlIniettato.Create();
end;

procedure TCtlIniettato_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TCtlIniettato(Target).Dao := TDaoProva(Value);
    1: TCtlIniettato(Target).Contatore := TContatoreProva(Value);
    2: TCtlIniettato(Target).Archivio := TArchivioProva(Value);
  end;
end;

type
  TCtlIniettato_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlIniettato_Wiring.TypeName: string;
begin
  Result := 'TCtlIniettato';
end;

function TCtlIniettato_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlIniettato_Wiring.Lineage: string;
begin
  Result := ' tctliniettato tpspcontroller ';
end;

function TCtlIniettato_Wiring.Properties: string;
begin
  Result := 'Dao=object:TDaoProva' + #10 + 'Contatore=object:TContatoreProva' + #10 + 'Archivio=object:TArchivioProva' + #10 + '';
end;

function TCtlIniettato_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlIniettato_Create;
end;

function TCtlIniettato_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlIniettato_Assign;
end;

function TCtlIniettato_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlIniettato_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlIniettato;
end;

function TGuardiaIniettata_Create(Session: TPspDbSession): TObject;
begin
  Result := TGuardiaIniettata.Create();
end;

procedure TGuardiaIniettata_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TGuardiaIniettata(Target).Contatore := TContatoreProva(Value);
    1: TGuardiaIniettata(Target).Archivio := TArchivioProva(Value);
  end;
end;

type
  TGuardiaIniettata_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function InterceptorClass: TPspInterceptorClass; override;
  end;

function TGuardiaIniettata_Wiring.TypeName: string;
begin
  Result := 'TGuardiaIniettata';
end;

function TGuardiaIniettata_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TGuardiaIniettata_Wiring.Lineage: string;
begin
  Result := ' tguardiainiettata tpspinterceptor ';
end;

function TGuardiaIniettata_Wiring.Properties: string;
begin
  Result := 'Contatore=object:TContatoreProva' + #10 + 'Archivio=object:TArchivioProva' + #10 + '';
end;

function TGuardiaIniettata_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TGuardiaIniettata_Create;
end;

function TGuardiaIniettata_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TGuardiaIniettata_Assign;
end;

function TGuardiaIniettata_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGuardiaIniettata_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TGuardiaIniettata;
end;

function TCtlApi_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlApi.Create();
end;

procedure TCtlApi_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCtlApi_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlApi_Wiring.TypeName: string;
begin
  Result := 'TCtlApi';
end;

function TCtlApi_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlApi_Wiring.Lineage: string;
begin
  Result := ' tctlapi tpspcontroller ';
end;

function TCtlApi_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlApi_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlApi_Create;
end;

function TCtlApi_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlApi_Assign;
end;

function TCtlApi_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlApi_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlApi;
end;

function TGuardiaApi_Create(Session: TPspDbSession): TObject;
begin
  Result := TGuardiaApi.Create();
end;

procedure TGuardiaApi_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TGuardiaApi_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function InterceptorClass: TPspInterceptorClass; override;
  end;

function TGuardiaApi_Wiring.TypeName: string;
begin
  Result := 'TGuardiaApi';
end;

function TGuardiaApi_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TGuardiaApi_Wiring.Lineage: string;
begin
  Result := ' tguardiaapi tpspinterceptor ';
end;

function TGuardiaApi_Wiring.Properties: string;
begin
  Result := '';
end;

function TGuardiaApi_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TGuardiaApi_Create;
end;

function TGuardiaApi_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TGuardiaApi_Assign;
end;

function TGuardiaApi_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGuardiaApi_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TGuardiaApi;
end;

function TAccessoProva_Create(Session: TPspDbSession): TObject;
begin
  Result := TAccessoProva.Create();
end;

procedure TAccessoProva_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TAccessoProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TAccessoProva_Wiring.TypeName: string;
begin
  Result := 'TAccessoProva';
end;

function TAccessoProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TAccessoProva_Wiring.Lineage: string;
begin
  Result := ' taccessoprova tpspauth ';
end;

function TAccessoProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TAccessoProva_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAccessoProva_Create;
end;

function TAccessoProva_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAccessoProva_Assign;
end;

function TAccessoProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAccesso_Create(Session: TPspDbSession): TObject;
begin
  Result := TCtlAccesso.Create();
end;

procedure TCtlAccesso_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TCtlAccesso(Target).Accesso := TAccessoProva(Value);
  end;
end;

type
  TCtlAccesso_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlAccesso_Wiring.TypeName: string;
begin
  Result := 'TCtlAccesso';
end;

function TCtlAccesso_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlAccesso_Wiring.Lineage: string;
begin
  Result := ' tctlaccesso tpspcontroller ';
end;

function TCtlAccesso_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccessoProva' + #10 + '';
end;

function TCtlAccesso_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCtlAccesso_Create;
end;

function TCtlAccesso_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCtlAccesso_Assign;
end;

function TCtlAccesso_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAccesso_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlAccesso;
end;

initialization
  PspBeans().Provide(TRigaDiProva_Class.Create());
  PspBeans().Provide(TIndirizzoDiProva_Class.Create());
  PspBeans().Provide(TOrdineDiProva_Class.Create());
  PspBeans().Provide(TDatiDiProva_Class.Create());
  PspBeans().Provide(TDateDiProva_Class.Create());
  PspBeans().ProvideActions(TCtlAzioni_Actions.Create());
  PspBeans().ProvideActions(TCtlAzioniChiuse_Actions.Create());
  PspBeans().ProvideActions(TCtlApi_Actions.Create());
  PspBeans().ProvideActions(TCtlAccesso_Actions.Create());
  PspBeans().ProvideWiring(TCtlProva_Wiring.Create());
  PspBeans().ProvideWiring(TCtlSoloGet_Wiring.Create());
  PspBeans().ProvideWiring(TCtlSenzaToken_Wiring.Create());
  PspBeans().ProvideWiring(TCtlTutto_Wiring.Create());
  PspBeans().ProvideWiring(TCtlAiuti_Wiring.Create());
  PspBeans().ProvideWiring(TGuardiaProva_Wiring.Create());
  PspBeans().ProvideWiring(TGuardiaZona_Wiring.Create());
  PspBeans().ProvideWiring(TDaoProva_Wiring.Create());
  PspBeans().ProvideWiring(TDaoDichiarato_Wiring.Create());
  PspBeans().ProvideWiring(TServizioDichiarato_Wiring.Create());
  PspBeans().ProvideWiring(TCtlDichiarato_Wiring.Create());
  PspBeans().ProvideWiring(TCtlAzioni_Wiring.Create());
  PspBeans().ProvideWiring(TCtlAzioniChiuse_Wiring.Create());
  PspBeans().ProvideWiring(TErroriDiProva_Wiring.Create());
  PspBeans().ProvideWiring(TContatoreProva_Wiring.Create());
  PspBeans().ProvideWiring(TContatoreDoppio_Wiring.Create());
  PspBeans().ProvideWiring(TContatoreLegato_Wiring.Create());
  PspBeans().ProvideWiring(TArchivioProva_Wiring.Create());
  PspBeans().ProvideWiring(THealthProbe_Wiring.Create());
  PspBeans().ProvideWiring(TJobProbe_Wiring.Create());
  PspBeans().ProvideWiring(TCtlIniettato_Wiring.Create());
  PspBeans().ProvideWiring(TGuardiaIniettata_Wiring.Create());
  PspBeans().ProvideWiring(TCtlApi_Wiring.Create());
  PspBeans().ProvideWiring(TGuardiaApi_Wiring.Create());
  PspBeans().ProvideWiring(TAccessoProva_Wiring.Create());
  PspBeans().ProvideWiring(TCtlAccesso_Wiring.Create());

end.
