{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit bottegabeans;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, applogmodel, carrellomodel, categoriamodel, elencomodel, homemodel, opzionimodel, ordinemodel, paesemodel, prodottomodel, rigamodel, salessummarymodel, schedamodel, schedatecnicamodel, sitomodel, tariffamodel, utentemodel, applogdao, basedao, carrellodao, categoriadao, fotodao, ordinedao, prodottodao, registrodao, schedatecnicadao, spedizionedao, utentedao, apiprodotticontroller, basecontroller, carrelloapicontroller, carrellocontroller, categoriacontroller, checkoutcontroller, confermacontroller, etichettacontroller, fotocontroller, gestoreerrori, graziecontroller, homecontroller, listinocontroller, prodottocontroller, sitemapcontroller, testatainterceptor, accessoadmin, adminaccesscontroller, admincategoriecontroller, admincontroller, adminerroricontroller, adminguard, adminlavoricontroller, adminloggercontroller, adminordinicontroller, adminprodotticontroller, adminrecuperocontroller, adminregistrocontroller, adminstatocontroller, adminsummarycontroller, adminutenticontroller, auditcleanupjob, logcleanupjob, productservice, summaryservice, tokencleanupjob, uploadfoldercheck, pspdao, psporm, pspform, psptable;

function PspEnumValue_TStatoOrdine(Value: TStatoOrdine): TPspValue;
begin
  Result := PspEnumValue(TStatoOrdine.NameOf(Value), Ord(Value));
end;

function PspEnumOf_TStatoOrdine(Args: TList<TPspValue>; Index: Int; const What: string): TStatoOrdine;
var
  Number: Int64;
  Name: string;
begin
  Result := Low(TStatoOrdine);
  if PspEnumGiven(Args, Index, What, Name, Number) then
  begin
    Result := TStatoOrdine(Number);
    if PspEnumValue_TStatoOrdine(Result).Text = '' then
      PspEnumRefused(What, IntToStr(Number), 'TStatoOrdine');
  end
  else if (Name <> '') and not TStatoOrdine.TryFromName(Name, Result) then
    PspEnumRefused(What, Name, 'TStatoOrdine');
end;

type
  TAppLog_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TAppLog_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TAppLog_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id loggedat level logger request message ') >= 0;
end;

function TAppLog_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TAppLog;
begin
  Result := PspNone();
  Target := TAppLog(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TAppLog.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TAppLog.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TAppLog.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'loggedat':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TAppLog.LoggedAt');
        Target.LoggedAt := PspToInstant(Args[0], 'TAppLog.LoggedAt');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TAppLog.LoggedAt');
        Result := PspFromInstant(Target.LoggedAt);
      end;
    'level':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TAppLog.Level');
        Target.Level := PspBeanText(Args, 0, 'TAppLog.Level');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TAppLog.Level');
        Result := PspText(Target.Level);
      end;
    'logger':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TAppLog.Logger');
        Target.Logger := PspBeanText(Args, 0, 'TAppLog.Logger');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TAppLog.Logger');
        Result := PspText(Target.Logger);
      end;
    'request':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TAppLog.Request');
        Target.Request := PspBeanText(Args, 0, 'TAppLog.Request');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TAppLog.Request');
        Result := PspText(Target.Request);
      end;
    'message':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TAppLog.Message');
        Target.Message := PspBeanText(Args, 0, 'TAppLog.Message');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TAppLog.Message');
        Result := PspText(Target.Message);
      end;
  else
    PspBeanNoMember('TAppLog', Member);
  end;
end;

function TAppLog_Class.TypeName: string;
begin
  Result := 'TAppLog';
end;

function TAppLog_Class.NewBean: TPspBean;
begin
  Result := TAppLog.Create();
end;

function TAppLog_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TAppLog_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TAppLog';
end;

function TAppLog_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property LoggedAt: TInstant read write;' + #10
    + 'property Level: string read write;' + #10
    + 'property Logger: string read write;' + #10
    + 'property Request: string read write;' + #10
    + 'property Message: string read write;' + #10
    ;
end;

type
  TCarrello_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TCarrello_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TCarrello_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' riga conta pezzi subtotale imponibile imposta pesog pesochili sogliagratis spedizionegratis mancaallagratuita ') >= 0;
end;

function TCarrello_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TCarrello;
begin
  Result := PspNone();
  Target := TCarrello(Bean);
  case Member of
    'riga':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Riga');
        PspBeanNeedCount(Args, 1, 'TCarrello.Riga');
        Result := PspBeanResult(Bean, Target.Riga(Int(PspBeanInteger(Args, 0, 'TCarrello.Riga'))), 'TRiga');
      end;
    'conta':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Conta');
        PspBeanNeedCount(Args, 0, 'TCarrello.Conta');
        Result := PspInteger(Int64(Target.Conta));
      end;
    'pezzi':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Pezzi');
        PspBeanNeedCount(Args, 0, 'TCarrello.Pezzi');
        Result := PspInteger(Int64(Target.Pezzi));
      end;
    'subtotale':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Subtotale');
        PspBeanNeedCount(Args, 0, 'TCarrello.Subtotale');
        Result := PspInteger(Int64(Target.Subtotale));
      end;
    'imponibile':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Imponibile');
        PspBeanNeedCount(Args, 0, 'TCarrello.Imponibile');
        Result := PspInteger(Int64(Target.Imponibile));
      end;
    'imposta':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Imposta');
        PspBeanNeedCount(Args, 0, 'TCarrello.Imposta');
        Result := PspInteger(Int64(Target.Imposta));
      end;
    'pesog':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.PesoG');
        PspBeanNeedCount(Args, 0, 'TCarrello.PesoG');
        Result := PspInteger(Int64(Target.PesoG));
      end;
    'pesochili':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.PesoChili');
        PspBeanNeedCount(Args, 0, 'TCarrello.PesoChili');
        Result := PspText(Target.PesoChili);
      end;
    'sogliagratis':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCarrello.SogliaGratis');
        Target.SogliaGratis := Int(PspBeanInteger(Args, 0, 'TCarrello.SogliaGratis'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCarrello.SogliaGratis');
        Result := PspInteger(Int64(Target.SogliaGratis));
      end;
    'spedizionegratis':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.SpedizioneGratis');
        PspBeanNeedCount(Args, 0, 'TCarrello.SpedizioneGratis');
        Result := PspBoolean(Target.SpedizioneGratis);
      end;
    'mancaallagratuita':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.MancaAllaGratuita');
        PspBeanNeedCount(Args, 0, 'TCarrello.MancaAllaGratuita');
        Result := PspInteger(Int64(Target.MancaAllaGratuita));
      end;
  else
    PspBeanNoMember('TCarrello', Member);
  end;
end;

function TCarrello_Class.TypeName: string;
begin
  Result := 'TCarrello';
end;

function TCarrello_Class.NewBean: TPspBean;
begin
  Result := TCarrello.Create();
end;

function TCarrello_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TCarrello_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TCarrello';
end;

function TCarrello_Class.Declarations: string;
begin
  Result := ''
    + 'function Riga(Indice: Int): TRiga;' + #10
    + 'property Conta: Int read;' + #10
    + 'property Pezzi: Int read;' + #10
    + 'property Subtotale: Int read;' + #10
    + 'property Imponibile: Int read;' + #10
    + 'property Imposta: Int read;' + #10
    + 'property PesoG: Int read;' + #10
    + 'property PesoChili: string read;' + #10
    + 'property SogliaGratis: Int read write;' + #10
    + 'property SpedizioneGratis: Boolean read;' + #10
    + 'property MancaAllaGratuita: Int read;' + #10
    ;
end;

type
  TCategoria_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TCategoria_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Stored: string; override;
    function StoredGet(Bean: TPspBean; const Name: string): TPspValue; override;
    procedure StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>); override;
  end;

function TCategoria_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id ordine slug nome descrizione ') >= 0;
end;

function TCategoria_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TCategoria;
begin
  Result := PspNone();
  Target := TCategoria(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCategoria.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TCategoria.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCategoria.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'ordine':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCategoria.Ordine');
        Target.Ordine := Int(PspBeanInteger(Args, 0, 'TCategoria.Ordine'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCategoria.Ordine');
        Result := PspInteger(Int64(Target.Ordine));
      end;
    'slug':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCategoria.Slug');
        Target.Slug := PspBeanText(Args, 0, 'TCategoria.Slug');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCategoria.Slug');
        Result := PspText(Target.Slug);
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCategoria.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TCategoria.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCategoria.Nome');
        Result := PspText(Target.Nome);
      end;
    'descrizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCategoria.Descrizione');
        Target.Descrizione := PspBeanText(Args, 0, 'TCategoria.Descrizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCategoria.Descrizione');
        Result := PspText(Target.Descrizione);
      end;
  else
    PspBeanNoMember('TCategoria', Member);
  end;
end;

function TCategoria_Class.TypeName: string;
begin
  Result := 'TCategoria';
end;

function TCategoria_Class.NewBean: TPspBean;
begin
  Result := TCategoria.Create();
end;

function TCategoria_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TCategoria_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TCategoria';
end;

function TCategoria_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Ordine: Int read write;' + #10
    + 'property Slug: string read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    ;
end;

function TCategoria_Class.Stored: string;
begin
  Result := ''
    + 'property Versione: Int read write;' + #10
    ;
end;

function TCategoria_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  case Name of
    'versione': Result := PspInteger(Int64(TCategoria(Bean).Versione));
  else
    PspBeanNoMember('TCategoria', Name);
  end;
end;

procedure TCategoria_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  case Name of
    'versione': TCategoria(Bean).Versione := Int(PspBeanInteger(Args, 0, 'TCategoria.Versione'));
  else
    PspBeanNoMember('TCategoria', Name);
  end;
end;

type
  TElenco_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TElenco_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TElenco_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' voce paginazione conta titolo descrizione indirizzo ordine totale pagina pagine ') >= 0;
end;

function TElenco_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TElenco;
begin
  Result := PspNone();
  Target := TElenco(Bean);
  case Member of
    'voce':
      begin
        PspBeanReadOnly(IsAssignment, 'TElenco.Voce');
        PspBeanNeedCount(Args, 1, 'TElenco.Voce');
        Result := PspBeanResult(Bean, Target.Voce(Int(PspBeanInteger(Args, 0, 'TElenco.Voce'))), 'TProdotto');
      end;
    'paginazione':
      begin
        PspBeanReadOnly(IsAssignment, 'TElenco.Paginazione');
        PspBeanNeedCount(Args, 1, 'TElenco.Paginazione');
        Result := PspText(Target.Paginazione(PspBeanText(Args, 0, 'TElenco.Paginazione')));
      end;
    'conta':
      begin
        PspBeanReadOnly(IsAssignment, 'TElenco.Conta');
        PspBeanNeedCount(Args, 0, 'TElenco.Conta');
        Result := PspInteger(Int64(Target.Conta));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TElenco.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TElenco.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TElenco.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'descrizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TElenco.Descrizione');
        Target.Descrizione := PspBeanText(Args, 0, 'TElenco.Descrizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TElenco.Descrizione');
        Result := PspText(Target.Descrizione);
      end;
    'indirizzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TElenco.Indirizzo');
        Target.Indirizzo := PspBeanText(Args, 0, 'TElenco.Indirizzo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TElenco.Indirizzo');
        Result := PspText(Target.Indirizzo);
      end;
    'ordine':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TElenco.Ordine');
        Target.Ordine := PspBeanText(Args, 0, 'TElenco.Ordine');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TElenco.Ordine');
        Result := PspText(Target.Ordine);
      end;
    'totale':
      begin
        PspBeanReadOnly(IsAssignment, 'TElenco.Totale');
        PspBeanNeedCount(Args, 0, 'TElenco.Totale');
        Result := PspInteger(Int64(Target.Totale));
      end;
    'pagina':
      begin
        PspBeanReadOnly(IsAssignment, 'TElenco.Pagina');
        PspBeanNeedCount(Args, 0, 'TElenco.Pagina');
        Result := PspInteger(Int64(Target.Pagina));
      end;
    'pagine':
      begin
        PspBeanReadOnly(IsAssignment, 'TElenco.Pagine');
        PspBeanNeedCount(Args, 0, 'TElenco.Pagine');
        Result := PspInteger(Int64(Target.Pagine));
      end;
  else
    PspBeanNoMember('TElenco', Member);
  end;
end;

function TElenco_Class.TypeName: string;
begin
  Result := 'TElenco';
end;

function TElenco_Class.NewBean: TPspBean;
begin
  Result := TElenco.Create();
end;

function TElenco_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TElenco_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TElenco';
end;

function TElenco_Class.Declarations: string;
begin
  Result := ''
    + 'function Voce(Indice: Int): TProdotto;' + #10
    + 'function Paginazione(Indirizzo: string): string;' + #10
    + 'property Conta: Int read;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    + 'property Indirizzo: string read write;' + #10
    + 'property Ordine: string read write;' + #10
    + 'property Totale: Int read;' + #10
    + 'property Pagina: Int read;' + #10
    + 'property Pagine: Int read;' + #10
    ;
end;

type
  THome_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  THome_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function THome_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' arrivi offerte classifica classifiche ') >= 0;
end;

function THome_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: THome;
begin
  Result := PspNone();
  Target := THome(Bean);
  case Member of
    'arrivi':
      begin
        PspBeanReadOnly(IsAssignment, 'THome.Arrivi');
        PspBeanNeedCount(Args, 0, 'THome.Arrivi');
        Result := PspBeanResult(Bean, Target.Arrivi(), 'TElenco');
      end;
    'offerte':
      begin
        PspBeanReadOnly(IsAssignment, 'THome.Offerte');
        PspBeanNeedCount(Args, 0, 'THome.Offerte');
        Result := PspBeanResult(Bean, Target.Offerte(), 'TElenco');
      end;
    'classifica':
      begin
        PspBeanReadOnly(IsAssignment, 'THome.Classifica');
        PspBeanNeedCount(Args, 1, 'THome.Classifica');
        Result := PspBeanResult(Bean, Target.Classifica(Int(PspBeanInteger(Args, 0, 'THome.Classifica'))), 'TElenco');
      end;
    'classifiche':
      begin
        PspBeanReadOnly(IsAssignment, 'THome.Classifiche');
        PspBeanNeedCount(Args, 0, 'THome.Classifiche');
        Result := PspInteger(Int64(Target.Classifiche));
      end;
  else
    PspBeanNoMember('THome', Member);
  end;
end;

function THome_Class.TypeName: string;
begin
  Result := 'THome';
end;

function THome_Class.NewBean: TPspBean;
begin
  Result := THome.Create();
end;

function THome_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := THome_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'THome';
end;

function THome_Class.Declarations: string;
begin
  Result := ''
    + 'function Arrivi: TElenco;' + #10
    + 'function Offerte: TElenco;' + #10
    + 'function Classifica(Indice: Int): TElenco;' + #10
    + 'property Classifiche: Int read;' + #10
    ;
end;

type
  TOpzioni_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TOpzioni_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TOpzioni_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' codice nome nota importo conta scelta titolo ') >= 0;
end;

function TOpzioni_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TOpzioni;
begin
  Result := PspNone();
  Target := TOpzioni(Bean);
  case Member of
    'codice':
      begin
        PspBeanReadOnly(IsAssignment, 'TOpzioni.Codice');
        PspBeanNeedCount(Args, 1, 'TOpzioni.Codice');
        Result := PspText(Target.Codice(Int(PspBeanInteger(Args, 0, 'TOpzioni.Codice'))));
      end;
    'nome':
      begin
        PspBeanReadOnly(IsAssignment, 'TOpzioni.Nome');
        PspBeanNeedCount(Args, 1, 'TOpzioni.Nome');
        Result := PspText(Target.Nome(Int(PspBeanInteger(Args, 0, 'TOpzioni.Nome'))));
      end;
    'nota':
      begin
        PspBeanReadOnly(IsAssignment, 'TOpzioni.Nota');
        PspBeanNeedCount(Args, 1, 'TOpzioni.Nota');
        Result := PspText(Target.Nota(Int(PspBeanInteger(Args, 0, 'TOpzioni.Nota'))));
      end;
    'importo':
      begin
        PspBeanReadOnly(IsAssignment, 'TOpzioni.Importo');
        PspBeanNeedCount(Args, 1, 'TOpzioni.Importo');
        Result := PspInteger(Int64(Target.Importo(Int(PspBeanInteger(Args, 0, 'TOpzioni.Importo')))));
      end;
    'conta':
      begin
        PspBeanReadOnly(IsAssignment, 'TOpzioni.Conta');
        PspBeanNeedCount(Args, 0, 'TOpzioni.Conta');
        Result := PspInteger(Int64(Target.Conta));
      end;
    'scelta':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOpzioni.Scelta');
        Target.Scelta := PspBeanText(Args, 0, 'TOpzioni.Scelta');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOpzioni.Scelta');
        Result := PspText(Target.Scelta);
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOpzioni.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TOpzioni.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOpzioni.Titolo');
        Result := PspText(Target.Titolo);
      end;
  else
    PspBeanNoMember('TOpzioni', Member);
  end;
end;

function TOpzioni_Class.TypeName: string;
begin
  Result := 'TOpzioni';
end;

function TOpzioni_Class.NewBean: TPspBean;
begin
  Result := TOpzioni.Create();
end;

function TOpzioni_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TOpzioni_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TOpzioni';
end;

function TOpzioni_Class.Declarations: string;
begin
  Result := ''
    + 'function Codice(Indice: Int): string;' + #10
    + 'function Nome(Indice: Int): string;' + #10
    + 'function Nota(Indice: Int): string;' + #10
    + 'function Importo(Indice: Int): Int;' + #10
    + 'property Conta: Int read;' + #10
    + 'property Scelta: string read write;' + #10
    + 'property Titolo: string read write;' + #10
    ;
end;

type
  TRigaOrdine_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TRigaOrdine_Class = class(TPspBeanClass)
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

function TRigaOrdine_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id ordineid prodottoid nome quanti prezzocent ') >= 0;
end;

function TRigaOrdine_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TRigaOrdine;
begin
  Result := PspNone();
  Target := TRigaOrdine(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaOrdine.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TRigaOrdine.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaOrdine.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'ordineid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaOrdine.OrdineId');
        Target.OrdineId := Int(PspBeanInteger(Args, 0, 'TRigaOrdine.OrdineId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaOrdine.OrdineId');
        Result := PspInteger(Int64(Target.OrdineId));
      end;
    'prodottoid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaOrdine.ProdottoId');
        Target.ProdottoId := Int(PspBeanInteger(Args, 0, 'TRigaOrdine.ProdottoId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaOrdine.ProdottoId');
        Result := PspInteger(Int64(Target.ProdottoId));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaOrdine.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TRigaOrdine.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaOrdine.Nome');
        Result := PspText(Target.Nome);
      end;
    'quanti':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaOrdine.Quanti');
        Target.Quanti := Int(PspBeanInteger(Args, 0, 'TRigaOrdine.Quanti'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaOrdine.Quanti');
        Result := PspInteger(Int64(Target.Quanti));
      end;
    'prezzocent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRigaOrdine.PrezzoCent');
        Target.PrezzoCent := Int(PspBeanInteger(Args, 0, 'TRigaOrdine.PrezzoCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRigaOrdine.PrezzoCent');
        Result := PspInteger(Int64(Target.PrezzoCent));
      end;
  else
    PspBeanNoMember('TRigaOrdine', Member);
  end;
end;

function TRigaOrdine_Class.TypeName: string;
begin
  Result := 'TRigaOrdine';
end;

function TRigaOrdine_Class.NewBean: TPspBean;
begin
  Result := TRigaOrdine.Create();
end;

function TRigaOrdine_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TRigaOrdine_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TRigaOrdine';
end;

function TRigaOrdine_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property OrdineId: Int read write;' + #10
    + 'property ProdottoId: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Quanti: Int read write;' + #10
    + 'property PrezzoCent: Int read write;' + #10
    ;
end;

function TRigaOrdine_Class.Nested: string;
begin
  Result := ''
    + 'Prodotto=object:TProdotto write hidden' + #10
    ;
end;

function TRigaOrdine_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
  if Name = 'prodotto' then
    Result := TRigaOrdine(Bean).Prodotto;
end;

procedure TRigaOrdine_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'prodotto' then
    TRigaOrdine(Bean).Prodotto := TProdotto(Value);
end;

function TRigaOrdine_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
end;

function TRigaOrdine_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
end;

procedure TRigaOrdine_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

type
  TOrdine_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TOrdine_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Enums: string; override;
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

function TOrdine_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' riganome rigaquanti rigaimporto righe id codice stato creato destinatario recapito email spedizione pagamento spedizionecent supplementocent mercecent totalecent ') >= 0;
end;

function TOrdine_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TOrdine;
begin
  Result := PspNone();
  Target := TOrdine(Bean);
  case Member of
    'riganome':
      begin
        PspBeanReadOnly(IsAssignment, 'TOrdine.RigaNome');
        PspBeanNeedCount(Args, 1, 'TOrdine.RigaNome');
        Result := PspText(Target.RigaNome(Int(PspBeanInteger(Args, 0, 'TOrdine.RigaNome'))));
      end;
    'rigaquanti':
      begin
        PspBeanReadOnly(IsAssignment, 'TOrdine.RigaQuanti');
        PspBeanNeedCount(Args, 1, 'TOrdine.RigaQuanti');
        Result := PspInteger(Int64(Target.RigaQuanti(Int(PspBeanInteger(Args, 0, 'TOrdine.RigaQuanti')))));
      end;
    'rigaimporto':
      begin
        PspBeanReadOnly(IsAssignment, 'TOrdine.RigaImporto');
        PspBeanNeedCount(Args, 1, 'TOrdine.RigaImporto');
        Result := PspInteger(Int64(Target.RigaImporto(Int(PspBeanInteger(Args, 0, 'TOrdine.RigaImporto')))));
      end;
    'righe':
      begin
        PspBeanReadOnly(IsAssignment, 'TOrdine.Righe');
        PspBeanNeedCount(Args, 0, 'TOrdine.Righe');
        Result := PspInteger(Int64(Target.Righe));
      end;
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TOrdine.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'codice':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Codice');
        Target.Codice := PspBeanText(Args, 0, 'TOrdine.Codice');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Codice');
        Result := PspText(Target.Codice);
      end;
    'stato':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Stato');
        Target.Stato := PspEnumOf_TStatoOrdine(Args, 0, 'TOrdine.Stato');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Stato');
        Result := PspEnumValue_TStatoOrdine(Target.Stato);
      end;
    'creato':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Creato');
        Target.Creato := PspToDateTime(Args[0], 'TOrdine.Creato');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Creato');
        Result := PspFromDateTime(Target.Creato);
      end;
    'destinatario':
      begin
        PspBeanReadOnly(IsAssignment, 'TOrdine.Destinatario');
        PspBeanNeedCount(Args, 0, 'TOrdine.Destinatario');
        Result := PspText(Target.Destinatario);
      end;
    'recapito':
      begin
        PspBeanReadOnly(IsAssignment, 'TOrdine.Recapito');
        PspBeanNeedCount(Args, 0, 'TOrdine.Recapito');
        Result := PspText(Target.Recapito);
      end;
    'email':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Email');
        Target.Email := PspBeanText(Args, 0, 'TOrdine.Email');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Email');
        Result := PspText(Target.Email);
      end;
    'spedizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Spedizione');
        Target.Spedizione := PspBeanText(Args, 0, 'TOrdine.Spedizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Spedizione');
        Result := PspText(Target.Spedizione);
      end;
    'pagamento':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Pagamento');
        Target.Pagamento := PspBeanText(Args, 0, 'TOrdine.Pagamento');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Pagamento');
        Result := PspText(Target.Pagamento);
      end;
    'spedizionecent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.SpedizioneCent');
        Target.SpedizioneCent := Int(PspBeanInteger(Args, 0, 'TOrdine.SpedizioneCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.SpedizioneCent');
        Result := PspInteger(Int64(Target.SpedizioneCent));
      end;
    'supplementocent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.SupplementoCent');
        Target.SupplementoCent := Int(PspBeanInteger(Args, 0, 'TOrdine.SupplementoCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.SupplementoCent');
        Result := PspInteger(Int64(Target.SupplementoCent));
      end;
    'mercecent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.MerceCent');
        Target.MerceCent := Int(PspBeanInteger(Args, 0, 'TOrdine.MerceCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.MerceCent');
        Result := PspInteger(Int64(Target.MerceCent));
      end;
    'totalecent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.TotaleCent');
        Target.TotaleCent := Int(PspBeanInteger(Args, 0, 'TOrdine.TotaleCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.TotaleCent');
        Result := PspInteger(Int64(Target.TotaleCent));
      end;
  else
    PspBeanNoMember('TOrdine', Member);
  end;
end;

function TOrdine_Class.TypeName: string;
begin
  Result := 'TOrdine';
end;

function TOrdine_Class.NewBean: TPspBean;
begin
  Result := TOrdine.Create();
end;

function TOrdine_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TOrdine_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TOrdine';
end;

function TOrdine_Class.Declarations: string;
begin
  Result := ''
    + 'function RigaNome(Indice: Int): string;' + #10
    + 'function RigaQuanti(Indice: Int): Int;' + #10
    + 'function RigaImporto(Indice: Int): Int;' + #10
    + 'property Righe: Int read;' + #10
    + 'property Id: Int read write;' + #10
    + 'property Codice: string read write;' + #10
    + 'property Stato: string read write;' + #10
    + 'property Creato: TDateTime read write;' + #10
    + 'property Destinatario: string read;' + #10
    + 'property Recapito: string read;' + #10
    + 'property Email: string read write;' + #10
    + 'property Spedizione: string read write;' + #10
    + 'property Pagamento: string read write;' + #10
    + 'property SpedizioneCent: Int read write;' + #10
    + 'property SupplementoCent: Int read write;' + #10
    + 'property MerceCent: Int read write;' + #10
    + 'property TotaleCent: Int read write;' + #10
    ;
end;

function TOrdine_Class.Nested: string;
begin
  Result := ''
    + 'Nazione=object:TPaese write hidden' + #10
    + 'Voci=list:TRigaOrdine write hidden' + #10
    ;
end;

function TOrdine_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
  if Name = 'nazione' then
    Result := TOrdine(Bean).Nazione;
end;

procedure TOrdine_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'nazione' then
    TOrdine(Bean).Nazione := TPaese(Value);
end;

function TOrdine_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
  if (Name = 'voci') and (TOrdine(Bean).Voci <> nil) then
    Result := TOrdine(Bean).Voci.Count;
end;

function TOrdine_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
  if Name = 'voci' then
    Result := TOrdine(Bean).Voci[Index];
end;

procedure TOrdine_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'voci' then
  begin
    if TOrdine(Bean).Voci = nil then
      TOrdine(Bean).Voci := TList<TRigaOrdine>.Create();
    TOrdine(Bean).Voci.Add(TRigaOrdine(Value));
  end;
end;

function TOrdine_Class.Enums: string;
begin
  Result := ' stato ';
end;

function TOrdine_Class.Stored: string;
begin
  Result := ''
    + 'property Nome: string read write;' + #10
    + 'property Cognome: string read write;' + #10
    + 'property Telefono: string read write;' + #10
    + 'property Indirizzo: string read write;' + #10
    + 'property Cap: string read write;' + #10
    + 'property Citta: string read write;' + #10
    + 'property Provincia: string read write;' + #10
    + 'property Paese: string read write;' + #10
    + 'property Note: string read write;' + #10
    ;
end;

function TOrdine_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  case Name of
    'nome': Result := PspText(TOrdine(Bean).Nome);
    'cognome': Result := PspText(TOrdine(Bean).Cognome);
    'telefono': Result := PspText(TOrdine(Bean).Telefono);
    'indirizzo': Result := PspText(TOrdine(Bean).Indirizzo);
    'cap': Result := PspText(TOrdine(Bean).Cap);
    'citta': Result := PspText(TOrdine(Bean).Citta);
    'provincia': Result := PspText(TOrdine(Bean).Provincia);
    'paese': Result := PspText(TOrdine(Bean).Paese);
    'note': Result := PspText(TOrdine(Bean).Note);
  else
    PspBeanNoMember('TOrdine', Name);
  end;
end;

procedure TOrdine_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  case Name of
    'nome': TOrdine(Bean).Nome := PspBeanText(Args, 0, 'TOrdine.Nome');
    'cognome': TOrdine(Bean).Cognome := PspBeanText(Args, 0, 'TOrdine.Cognome');
    'telefono': TOrdine(Bean).Telefono := PspBeanText(Args, 0, 'TOrdine.Telefono');
    'indirizzo': TOrdine(Bean).Indirizzo := PspBeanText(Args, 0, 'TOrdine.Indirizzo');
    'cap': TOrdine(Bean).Cap := PspBeanText(Args, 0, 'TOrdine.Cap');
    'citta': TOrdine(Bean).Citta := PspBeanText(Args, 0, 'TOrdine.Citta');
    'provincia': TOrdine(Bean).Provincia := PspBeanText(Args, 0, 'TOrdine.Provincia');
    'paese': TOrdine(Bean).Paese := PspBeanText(Args, 0, 'TOrdine.Paese');
    'note': TOrdine(Bean).Note := PspBeanText(Args, 0, 'TOrdine.Note');
  else
    PspBeanNoMember('TOrdine', Name);
  end;
end;

type
  TRicevuta_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TRicevuta_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TRicevuta_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' ordine ') >= 0;
end;

function TRicevuta_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TRicevuta;
begin
  Result := PspNone();
  Target := TRicevuta(Bean);
  case Member of
    'ordine':
      begin
        PspBeanReadOnly(IsAssignment, 'TRicevuta.Ordine');
        PspBeanNeedCount(Args, 0, 'TRicevuta.Ordine');
        Result := PspBeanResult(Bean, Target.Ordine(), 'TOrdine');
      end;
  else
    PspBeanNoMember('TRicevuta', Member);
  end;
end;

function TRicevuta_Class.TypeName: string;
begin
  Result := 'TRicevuta';
end;

function TRicevuta_Class.NewBean: TPspBean;
begin
  Result := TRicevuta.Create();
end;

function TRicevuta_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TRicevuta_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TRicevuta';
end;

function TRicevuta_Class.Declarations: string;
begin
  Result := ''
    + 'function Ordine: TOrdine;' + #10
    ;
end;

type
  TPaese_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TPaese_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TPaese_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' codice nome zona ') >= 0;
end;

function TPaese_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TPaese;
begin
  Result := PspNone();
  Target := TPaese(Bean);
  case Member of
    'codice':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPaese.Codice');
        Target.Codice := PspBeanText(Args, 0, 'TPaese.Codice');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPaese.Codice');
        Result := PspText(Target.Codice);
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPaese.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TPaese.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPaese.Nome');
        Result := PspText(Target.Nome);
      end;
    'zona':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPaese.Zona');
        Target.Zona := PspBeanText(Args, 0, 'TPaese.Zona');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPaese.Zona');
        Result := PspText(Target.Zona);
      end;
  else
    PspBeanNoMember('TPaese', Member);
  end;
end;

function TPaese_Class.TypeName: string;
begin
  Result := 'TPaese';
end;

function TPaese_Class.NewBean: TPspBean;
begin
  Result := TPaese.Create();
end;

function TPaese_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TPaese_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TPaese';
end;

function TPaese_Class.Declarations: string;
begin
  Result := ''
    + 'property Codice: string read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Zona: string read write;' + #10
    ;
end;

type
  TProdotto_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TProdotto_Class = class(TPspBeanClass)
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

function TProdotto_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id nome descrizione prezzo prezzoattuale inofferta offertafinoal giacenza pesog venduti indirizzo categoria categoriaslug categoriaid colore invendita ') >= 0;
end;

function TProdotto_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TProdotto;
begin
  Result := PspNone();
  Target := TProdotto(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TProdotto.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TProdotto.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Nome');
        Result := PspText(Target.Nome);
      end;
    'descrizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Descrizione');
        Target.Descrizione := PspBeanText(Args, 0, 'TProdotto.Descrizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Descrizione');
        Result := PspText(Target.Descrizione);
      end;
    'prezzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Prezzo');
        Target.Prezzo := Int(PspBeanInteger(Args, 0, 'TProdotto.Prezzo'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Prezzo');
        Result := PspInteger(Int64(Target.Prezzo));
      end;
    'prezzoattuale':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.PrezzoAttuale');
        Target.PrezzoAttuale := Int(PspBeanInteger(Args, 0, 'TProdotto.PrezzoAttuale'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.PrezzoAttuale');
        Result := PspInteger(Int64(Target.PrezzoAttuale));
      end;
    'inofferta':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdotto.InOfferta');
        PspBeanNeedCount(Args, 0, 'TProdotto.InOfferta');
        Result := PspBoolean(Target.InOfferta);
      end;
    'offertafinoal':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdotto.OffertaFinoAl');
        PspBeanNeedCount(Args, 0, 'TProdotto.OffertaFinoAl');
        Result := PspText(Target.OffertaFinoAl);
      end;
    'giacenza':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Giacenza');
        Target.Giacenza := Int(PspBeanInteger(Args, 0, 'TProdotto.Giacenza'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Giacenza');
        Result := PspInteger(Int64(Target.Giacenza));
      end;
    'pesog':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.PesoG');
        Target.PesoG := Int(PspBeanInteger(Args, 0, 'TProdotto.PesoG'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.PesoG');
        Result := PspInteger(Int64(Target.PesoG));
      end;
    'venduti':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Venduti');
        Target.Venduti := Int(PspBeanInteger(Args, 0, 'TProdotto.Venduti'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Venduti');
        Result := PspInteger(Int64(Target.Venduti));
      end;
    'indirizzo':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdotto.Indirizzo');
        PspBeanNeedCount(Args, 0, 'TProdotto.Indirizzo');
        Result := PspText(Target.Indirizzo);
      end;
    'categoria':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdotto.Categoria');
        PspBeanNeedCount(Args, 0, 'TProdotto.Categoria');
        Result := PspText(Target.Categoria);
      end;
    'categoriaslug':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdotto.CategoriaSlug');
        PspBeanNeedCount(Args, 0, 'TProdotto.CategoriaSlug');
        Result := PspText(Target.CategoriaSlug);
      end;
    'categoriaid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.CategoriaId');
        Target.CategoriaId := Int(PspBeanInteger(Args, 0, 'TProdotto.CategoriaId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.CategoriaId');
        Result := PspInteger(Int64(Target.CategoriaId));
      end;
    'colore':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Colore');
        Target.Colore := PspBeanText(Args, 0, 'TProdotto.Colore');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Colore');
        Result := PspText(Target.Colore);
      end;
    'invendita':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.InVendita');
        Target.InVendita := PspBeanBoolean(Args, 0, 'TProdotto.InVendita');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.InVendita');
        Result := PspBoolean(Target.InVendita);
      end;
  else
    PspBeanNoMember('TProdotto', Member);
  end;
end;

function TProdotto_Class.TypeName: string;
begin
  Result := 'TProdotto';
end;

function TProdotto_Class.NewBean: TPspBean;
begin
  Result := TProdotto.Create();
end;

function TProdotto_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TProdotto_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TProdotto';
end;

function TProdotto_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    + 'property Prezzo: Int read write;' + #10
    + 'property PrezzoAttuale: Int read write;' + #10
    + 'property InOfferta: Boolean read;' + #10
    + 'property OffertaFinoAl: string read;' + #10
    + 'property Giacenza: Int read write;' + #10
    + 'property PesoG: Int read write;' + #10
    + 'property Venduti: Int read write;' + #10
    + 'property Indirizzo: string read;' + #10
    + 'property Categoria: string read;' + #10
    + 'property CategoriaSlug: string read;' + #10
    + 'property CategoriaId: Int read write;' + #10
    + 'property Colore: string read write;' + #10
    + 'property InVendita: Boolean read write;' + #10
    ;
end;

function TProdotto_Class.Nested: string;
begin
  Result := ''
    + 'CategoriaLegata=object:TCategoria write hidden' + #10
    ;
end;

function TProdotto_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
  if Name = 'categorialegata' then
    Result := TProdotto(Bean).CategoriaLegata;
end;

procedure TProdotto_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'categorialegata' then
    TProdotto(Bean).CategoriaLegata := TCategoria(Value);
end;

function TProdotto_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
end;

function TProdotto_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
end;

procedure TProdotto_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

function TProdotto_Class.Stored: string;
begin
  Result := ''
    + 'property Slug: string read write;' + #10
    + 'property Arrivato: TDate read write;' + #10
    + 'property OfferEnd: TDate read write;' + #10
    + 'property Promozione: Boolean read write;' + #10
    + 'property Sconto: Int read write;' + #10
    + 'property IndirizzoScritto: string read write;' + #10
    ;
end;

function TProdotto_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  case Name of
    'slug': Result := PspText(TProdotto(Bean).Slug);
    'arrivato': Result := PspFromDate(TProdotto(Bean).Arrivato);
    'offerend': Result := PspFromDate(TProdotto(Bean).OfferEnd);
    'promozione': Result := PspBoolean(TProdotto(Bean).Promozione);
    'sconto': Result := PspInteger(Int64(TProdotto(Bean).Sconto));
    'indirizzoscritto': Result := PspText(TProdotto(Bean).IndirizzoScritto);
  else
    PspBeanNoMember('TProdotto', Name);
  end;
end;

procedure TProdotto_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  case Name of
    'slug': TProdotto(Bean).Slug := PspBeanText(Args, 0, 'TProdotto.Slug');
    'arrivato': TProdotto(Bean).Arrivato := PspToDate(Args[0], 'TProdotto.Arrivato');
    'offerend': TProdotto(Bean).OfferEnd := PspToDate(Args[0], 'TProdotto.OfferEnd');
    'promozione': TProdotto(Bean).Promozione := PspBeanBoolean(Args, 0, 'TProdotto.Promozione');
    'sconto': TProdotto(Bean).Sconto := Int(PspBeanInteger(Args, 0, 'TProdotto.Sconto'));
    'indirizzoscritto': TProdotto(Bean).IndirizzoScritto := PspBeanText(Args, 0, 'TProdotto.IndirizzoScritto');
  else
    PspBeanNoMember('TProdotto', Name);
  end;
end;

type
  TProdottoInVendita_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TProdottoInVendita_Class = class(TPspBeanClass)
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

function TProdottoInVendita_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id nome descrizione prezzo prezzoattuale inofferta offertafinoal giacenza pesog venduti indirizzo categoria categoriaslug categoriaid colore invendita ') >= 0;
end;

function TProdottoInVendita_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TProdottoInVendita;
begin
  Result := PspNone();
  Target := TProdottoInVendita(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TProdottoInVendita.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Nome');
        Result := PspText(Target.Nome);
      end;
    'descrizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.Descrizione');
        Target.Descrizione := PspBeanText(Args, 0, 'TProdottoInVendita.Descrizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Descrizione');
        Result := PspText(Target.Descrizione);
      end;
    'prezzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.Prezzo');
        Target.Prezzo := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.Prezzo'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Prezzo');
        Result := PspInteger(Int64(Target.Prezzo));
      end;
    'prezzoattuale':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.PrezzoAttuale');
        Target.PrezzoAttuale := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.PrezzoAttuale'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.PrezzoAttuale');
        Result := PspInteger(Int64(Target.PrezzoAttuale));
      end;
    'inofferta':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdottoInVendita.InOfferta');
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.InOfferta');
        Result := PspBoolean(Target.InOfferta);
      end;
    'offertafinoal':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdottoInVendita.OffertaFinoAl');
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.OffertaFinoAl');
        Result := PspText(Target.OffertaFinoAl);
      end;
    'giacenza':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.Giacenza');
        Target.Giacenza := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.Giacenza'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Giacenza');
        Result := PspInteger(Int64(Target.Giacenza));
      end;
    'pesog':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.PesoG');
        Target.PesoG := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.PesoG'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.PesoG');
        Result := PspInteger(Int64(Target.PesoG));
      end;
    'venduti':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.Venduti');
        Target.Venduti := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.Venduti'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Venduti');
        Result := PspInteger(Int64(Target.Venduti));
      end;
    'indirizzo':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdottoInVendita.Indirizzo');
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Indirizzo');
        Result := PspText(Target.Indirizzo);
      end;
    'categoria':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdottoInVendita.Categoria');
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Categoria');
        Result := PspText(Target.Categoria);
      end;
    'categoriaslug':
      begin
        PspBeanReadOnly(IsAssignment, 'TProdottoInVendita.CategoriaSlug');
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.CategoriaSlug');
        Result := PspText(Target.CategoriaSlug);
      end;
    'categoriaid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.CategoriaId');
        Target.CategoriaId := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.CategoriaId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.CategoriaId');
        Result := PspInteger(Int64(Target.CategoriaId));
      end;
    'colore':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.Colore');
        Target.Colore := PspBeanText(Args, 0, 'TProdottoInVendita.Colore');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.Colore');
        Result := PspText(Target.Colore);
      end;
    'invendita':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoInVendita.InVendita');
        Target.InVendita := PspBeanBoolean(Args, 0, 'TProdottoInVendita.InVendita');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoInVendita.InVendita');
        Result := PspBoolean(Target.InVendita);
      end;
  else
    PspBeanNoMember('TProdottoInVendita', Member);
  end;
end;

function TProdottoInVendita_Class.TypeName: string;
begin
  Result := 'TProdottoInVendita';
end;

function TProdottoInVendita_Class.NewBean: TPspBean;
begin
  Result := TProdottoInVendita.Create();
end;

function TProdottoInVendita_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TProdottoInVendita_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TProdottoInVendita';
end;

function TProdottoInVendita_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    + 'property Prezzo: Int read write;' + #10
    + 'property PrezzoAttuale: Int read write;' + #10
    + 'property InOfferta: Boolean read;' + #10
    + 'property OffertaFinoAl: string read;' + #10
    + 'property Giacenza: Int read write;' + #10
    + 'property PesoG: Int read write;' + #10
    + 'property Venduti: Int read write;' + #10
    + 'property Indirizzo: string read;' + #10
    + 'property Categoria: string read;' + #10
    + 'property CategoriaSlug: string read;' + #10
    + 'property CategoriaId: Int read write;' + #10
    + 'property Colore: string read write;' + #10
    + 'property InVendita: Boolean read write;' + #10
    ;
end;

function TProdottoInVendita_Class.Nested: string;
begin
  Result := ''
    + 'CategoriaLegata=object:TCategoria write hidden' + #10
    ;
end;

function TProdottoInVendita_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
  if Name = 'categorialegata' then
    Result := TProdottoInVendita(Bean).CategoriaLegata;
end;

procedure TProdottoInVendita_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'categorialegata' then
    TProdottoInVendita(Bean).CategoriaLegata := TCategoria(Value);
end;

function TProdottoInVendita_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
end;

function TProdottoInVendita_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
end;

procedure TProdottoInVendita_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

function TProdottoInVendita_Class.Stored: string;
begin
  Result := ''
    + 'property Slug: string read write;' + #10
    + 'property Arrivato: TDate read write;' + #10
    + 'property OfferEnd: TDate read write;' + #10
    + 'property Promozione: Boolean read write;' + #10
    + 'property Sconto: Int read write;' + #10
    + 'property IndirizzoScritto: string read write;' + #10
    ;
end;

function TProdottoInVendita_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  case Name of
    'slug': Result := PspText(TProdottoInVendita(Bean).Slug);
    'arrivato': Result := PspFromDate(TProdottoInVendita(Bean).Arrivato);
    'offerend': Result := PspFromDate(TProdottoInVendita(Bean).OfferEnd);
    'promozione': Result := PspBoolean(TProdottoInVendita(Bean).Promozione);
    'sconto': Result := PspInteger(Int64(TProdottoInVendita(Bean).Sconto));
    'indirizzoscritto': Result := PspText(TProdottoInVendita(Bean).IndirizzoScritto);
  else
    PspBeanNoMember('TProdottoInVendita', Name);
  end;
end;

procedure TProdottoInVendita_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  case Name of
    'slug': TProdottoInVendita(Bean).Slug := PspBeanText(Args, 0, 'TProdottoInVendita.Slug');
    'arrivato': TProdottoInVendita(Bean).Arrivato := PspToDate(Args[0], 'TProdottoInVendita.Arrivato');
    'offerend': TProdottoInVendita(Bean).OfferEnd := PspToDate(Args[0], 'TProdottoInVendita.OfferEnd');
    'promozione': TProdottoInVendita(Bean).Promozione := PspBeanBoolean(Args, 0, 'TProdottoInVendita.Promozione');
    'sconto': TProdottoInVendita(Bean).Sconto := Int(PspBeanInteger(Args, 0, 'TProdottoInVendita.Sconto'));
    'indirizzoscritto': TProdottoInVendita(Bean).IndirizzoScritto := PspBeanText(Args, 0, 'TProdottoInVendita.IndirizzoScritto');
  else
    PspBeanNoMember('TProdottoInVendita', Name);
  end;
end;

type
  TRiga_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TRiga_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TRiga_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id nome indirizzo quanti prezzo giacenza importo ') >= 0;
end;

function TRiga_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TRiga;
begin
  Result := PspNone();
  Target := TRiga(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRiga.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TRiga.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRiga.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRiga.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TRiga.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRiga.Nome');
        Result := PspText(Target.Nome);
      end;
    'indirizzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRiga.Indirizzo');
        Target.Indirizzo := PspBeanText(Args, 0, 'TRiga.Indirizzo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRiga.Indirizzo');
        Result := PspText(Target.Indirizzo);
      end;
    'quanti':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRiga.Quanti');
        Target.Quanti := Int(PspBeanInteger(Args, 0, 'TRiga.Quanti'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRiga.Quanti');
        Result := PspInteger(Int64(Target.Quanti));
      end;
    'prezzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRiga.Prezzo');
        Target.Prezzo := Int(PspBeanInteger(Args, 0, 'TRiga.Prezzo'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRiga.Prezzo');
        Result := PspInteger(Int64(Target.Prezzo));
      end;
    'giacenza':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TRiga.Giacenza');
        Target.Giacenza := Int(PspBeanInteger(Args, 0, 'TRiga.Giacenza'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TRiga.Giacenza');
        Result := PspInteger(Int64(Target.Giacenza));
      end;
    'importo':
      begin
        PspBeanReadOnly(IsAssignment, 'TRiga.Importo');
        PspBeanNeedCount(Args, 0, 'TRiga.Importo');
        Result := PspInteger(Int64(Target.Importo));
      end;
  else
    PspBeanNoMember('TRiga', Member);
  end;
end;

function TRiga_Class.TypeName: string;
begin
  Result := 'TRiga';
end;

function TRiga_Class.NewBean: TPspBean;
begin
  Result := TRiga.Create();
end;

function TRiga_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TRiga_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TRiga';
end;

function TRiga_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Indirizzo: string read write;' + #10
    + 'property Quanti: Int read write;' + #10
    + 'property Prezzo: Int read write;' + #10
    + 'property Giacenza: Int read write;' + #10
    + 'property Importo: Int read;' + #10
    ;
end;

type
  TStatusTotal_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TStatusTotal_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TStatusTotal_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' status orders totalcents ') >= 0;
end;

function TStatusTotal_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TStatusTotal;
begin
  Result := PspNone();
  Target := TStatusTotal(Bean);
  case Member of
    'status':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TStatusTotal.Status');
        Target.Status := PspBeanText(Args, 0, 'TStatusTotal.Status');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TStatusTotal.Status');
        Result := PspText(Target.Status);
      end;
    'orders':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TStatusTotal.Orders');
        Target.Orders := Int(PspBeanInteger(Args, 0, 'TStatusTotal.Orders'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TStatusTotal.Orders');
        Result := PspInteger(Int64(Target.Orders));
      end;
    'totalcents':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TStatusTotal.TotalCents');
        Target.TotalCents := Int(PspBeanInteger(Args, 0, 'TStatusTotal.TotalCents'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TStatusTotal.TotalCents');
        Result := PspInteger(Int64(Target.TotalCents));
      end;
  else
    PspBeanNoMember('TStatusTotal', Member);
  end;
end;

function TStatusTotal_Class.TypeName: string;
begin
  Result := 'TStatusTotal';
end;

function TStatusTotal_Class.NewBean: TPspBean;
begin
  Result := TStatusTotal.Create();
end;

function TStatusTotal_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TStatusTotal_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TStatusTotal';
end;

function TStatusTotal_Class.Declarations: string;
begin
  Result := ''
    + 'property Status: string read write;' + #10
    + 'property Orders: Int read write;' + #10
    + 'property TotalCents: Int read write;' + #10
    ;
end;

type
  TCategoryTotal_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TCategoryTotal_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TCategoryTotal_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' name products ') >= 0;
end;

function TCategoryTotal_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TCategoryTotal;
begin
  Result := PspNone();
  Target := TCategoryTotal(Bean);
  case Member of
    'name':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCategoryTotal.Name');
        Target.Name := PspBeanText(Args, 0, 'TCategoryTotal.Name');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCategoryTotal.Name');
        Result := PspText(Target.Name);
      end;
    'products':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCategoryTotal.Products');
        Target.Products := Int(PspBeanInteger(Args, 0, 'TCategoryTotal.Products'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCategoryTotal.Products');
        Result := PspInteger(Int64(Target.Products));
      end;
  else
    PspBeanNoMember('TCategoryTotal', Member);
  end;
end;

function TCategoryTotal_Class.TypeName: string;
begin
  Result := 'TCategoryTotal';
end;

function TCategoryTotal_Class.NewBean: TPspBean;
begin
  Result := TCategoryTotal.Create();
end;

function TCategoryTotal_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TCategoryTotal_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TCategoryTotal';
end;

function TCategoryTotal_Class.Declarations: string;
begin
  Result := ''
    + 'property Name: string read write;' + #10
    + 'property Products: Int read write;' + #10
    ;
end;

type
  TUnsoldProduct_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TUnsoldProduct_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TUnsoldProduct_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id name ') >= 0;
end;

function TUnsoldProduct_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TUnsoldProduct;
begin
  Result := PspNone();
  Target := TUnsoldProduct(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TUnsoldProduct.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TUnsoldProduct.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TUnsoldProduct.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'name':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TUnsoldProduct.Name');
        Target.Name := PspBeanText(Args, 0, 'TUnsoldProduct.Name');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TUnsoldProduct.Name');
        Result := PspText(Target.Name);
      end;
  else
    PspBeanNoMember('TUnsoldProduct', Member);
  end;
end;

function TUnsoldProduct_Class.TypeName: string;
begin
  Result := 'TUnsoldProduct';
end;

function TUnsoldProduct_Class.NewBean: TPspBean;
begin
  Result := TUnsoldProduct.Create();
end;

function TUnsoldProduct_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TUnsoldProduct_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TUnsoldProduct';
end;

function TUnsoldProduct_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Name: string read write;' + #10
    ;
end;

type
  TSalesSummary_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TSalesSummary_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TSalesSummary_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' statusat categoryat unsoldat statuscount categorycount unsoldcount unsoldtotal ') >= 0;
end;

function TSalesSummary_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TSalesSummary;
begin
  Result := PspNone();
  Target := TSalesSummary(Bean);
  case Member of
    'statusat':
      begin
        PspBeanReadOnly(IsAssignment, 'TSalesSummary.StatusAt');
        PspBeanNeedCount(Args, 1, 'TSalesSummary.StatusAt');
        Result := PspBeanResult(Bean, Target.StatusAt(Int(PspBeanInteger(Args, 0, 'TSalesSummary.StatusAt'))), 'TStatusTotal');
      end;
    'categoryat':
      begin
        PspBeanReadOnly(IsAssignment, 'TSalesSummary.CategoryAt');
        PspBeanNeedCount(Args, 1, 'TSalesSummary.CategoryAt');
        Result := PspBeanResult(Bean, Target.CategoryAt(Int(PspBeanInteger(Args, 0, 'TSalesSummary.CategoryAt'))), 'TCategoryTotal');
      end;
    'unsoldat':
      begin
        PspBeanReadOnly(IsAssignment, 'TSalesSummary.UnsoldAt');
        PspBeanNeedCount(Args, 1, 'TSalesSummary.UnsoldAt');
        Result := PspBeanResult(Bean, Target.UnsoldAt(Int(PspBeanInteger(Args, 0, 'TSalesSummary.UnsoldAt'))), 'TUnsoldProduct');
      end;
    'statuscount':
      begin
        PspBeanReadOnly(IsAssignment, 'TSalesSummary.StatusCount');
        PspBeanNeedCount(Args, 0, 'TSalesSummary.StatusCount');
        Result := PspInteger(Int64(Target.StatusCount));
      end;
    'categorycount':
      begin
        PspBeanReadOnly(IsAssignment, 'TSalesSummary.CategoryCount');
        PspBeanNeedCount(Args, 0, 'TSalesSummary.CategoryCount');
        Result := PspInteger(Int64(Target.CategoryCount));
      end;
    'unsoldcount':
      begin
        PspBeanReadOnly(IsAssignment, 'TSalesSummary.UnsoldCount');
        PspBeanNeedCount(Args, 0, 'TSalesSummary.UnsoldCount');
        Result := PspInteger(Int64(Target.UnsoldCount));
      end;
    'unsoldtotal':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSalesSummary.UnsoldTotal');
        Target.UnsoldTotal := Int(PspBeanInteger(Args, 0, 'TSalesSummary.UnsoldTotal'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSalesSummary.UnsoldTotal');
        Result := PspInteger(Int64(Target.UnsoldTotal));
      end;
  else
    PspBeanNoMember('TSalesSummary', Member);
  end;
end;

function TSalesSummary_Class.TypeName: string;
begin
  Result := 'TSalesSummary';
end;

function TSalesSummary_Class.NewBean: TPspBean;
begin
  Result := TSalesSummary.Create();
end;

function TSalesSummary_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TSalesSummary_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TSalesSummary';
end;

function TSalesSummary_Class.Declarations: string;
begin
  Result := ''
    + 'function StatusAt(Position: Int): TStatusTotal;' + #10
    + 'function CategoryAt(Position: Int): TCategoryTotal;' + #10
    + 'function UnsoldAt(Position: Int): TUnsoldProduct;' + #10
    + 'property StatusCount: Int read;' + #10
    + 'property CategoryCount: Int read;' + #10
    + 'property UnsoldCount: Int read;' + #10
    + 'property UnsoldTotal: Int read write;' + #10
    ;
end;

type
  TScheda_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TScheda_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TScheda_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' prodotto datonome datovalore dati foto quantefoto quanteetichette etichetta ') >= 0;
end;

function TScheda_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TScheda;
begin
  Result := PspNone();
  Target := TScheda(Bean);
  case Member of
    'prodotto':
      begin
        PspBeanReadOnly(IsAssignment, 'TScheda.Prodotto');
        PspBeanNeedCount(Args, 0, 'TScheda.Prodotto');
        Result := PspBeanResult(Bean, Target.Prodotto(), 'TProdotto');
      end;
    'datonome':
      begin
        PspBeanReadOnly(IsAssignment, 'TScheda.DatoNome');
        PspBeanNeedCount(Args, 1, 'TScheda.DatoNome');
        Result := PspText(Target.DatoNome(Int(PspBeanInteger(Args, 0, 'TScheda.DatoNome'))));
      end;
    'datovalore':
      begin
        PspBeanReadOnly(IsAssignment, 'TScheda.DatoValore');
        PspBeanNeedCount(Args, 1, 'TScheda.DatoValore');
        Result := PspText(Target.DatoValore(Int(PspBeanInteger(Args, 0, 'TScheda.DatoValore'))));
      end;
    'dati':
      begin
        PspBeanReadOnly(IsAssignment, 'TScheda.Dati');
        PspBeanNeedCount(Args, 0, 'TScheda.Dati');
        Result := PspInteger(Int64(Target.Dati));
      end;
    'foto':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TScheda.Foto');
        Target.Foto := Int(PspBeanInteger(Args, 0, 'TScheda.Foto'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TScheda.Foto');
        Result := PspInteger(Int64(Target.Foto));
      end;
    'quantefoto':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TScheda.QuanteFoto');
        Target.QuanteFoto := Int(PspBeanInteger(Args, 0, 'TScheda.QuanteFoto'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TScheda.QuanteFoto');
        Result := PspInteger(Int64(Target.QuanteFoto));
      end;
    'quanteetichette':
      begin
        PspBeanReadOnly(IsAssignment, 'TScheda.QuanteEtichette');
        PspBeanNeedCount(Args, 0, 'TScheda.QuanteEtichette');
        Result := PspInteger(Int64(Target.QuanteEtichette));
      end;
    'etichetta':
      begin
        PspBeanReadOnly(IsAssignment, 'TScheda.Etichetta');
        PspBeanNeedCount(Args, 1, 'TScheda.Etichetta');
        Result := PspText(Target.Etichetta(Int(PspBeanInteger(Args, 0, 'TScheda.Etichetta'))));
      end;
  else
    PspBeanNoMember('TScheda', Member);
  end;
end;

function TScheda_Class.TypeName: string;
begin
  Result := 'TScheda';
end;

function TScheda_Class.NewBean: TPspBean;
begin
  Result := TScheda.Create();
end;

function TScheda_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TScheda_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TScheda';
end;

function TScheda_Class.Declarations: string;
begin
  Result := ''
    + 'function Prodotto: TProdotto;' + #10
    + 'function DatoNome(Indice: Int): string;' + #10
    + 'function DatoValore(Indice: Int): string;' + #10
    + 'property Dati: Int read;' + #10
    + 'property Foto: Int read write;' + #10
    + 'property QuanteFoto: Int read write;' + #10
    + 'property QuanteEtichette: Int read;' + #10
    + 'function Etichetta(Indice: Int): string;' + #10
    ;
end;

type
  TCaratteristica_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TCaratteristica_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TCaratteristica_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id prodottoid ordine nome valore ') >= 0;
end;

function TCaratteristica_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TCaratteristica;
begin
  Result := PspNone();
  Target := TCaratteristica(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCaratteristica.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TCaratteristica.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCaratteristica.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'prodottoid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCaratteristica.ProdottoId');
        Target.ProdottoId := Int(PspBeanInteger(Args, 0, 'TCaratteristica.ProdottoId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCaratteristica.ProdottoId');
        Result := PspInteger(Int64(Target.ProdottoId));
      end;
    'ordine':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCaratteristica.Ordine');
        Target.Ordine := Int(PspBeanInteger(Args, 0, 'TCaratteristica.Ordine'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCaratteristica.Ordine');
        Result := PspInteger(Int64(Target.Ordine));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCaratteristica.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TCaratteristica.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCaratteristica.Nome');
        Result := PspText(Target.Nome);
      end;
    'valore':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TCaratteristica.Valore');
        Target.Valore := PspBeanText(Args, 0, 'TCaratteristica.Valore');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TCaratteristica.Valore');
        Result := PspText(Target.Valore);
      end;
  else
    PspBeanNoMember('TCaratteristica', Member);
  end;
end;

function TCaratteristica_Class.TypeName: string;
begin
  Result := 'TCaratteristica';
end;

function TCaratteristica_Class.NewBean: TPspBean;
begin
  Result := TCaratteristica.Create();
end;

function TCaratteristica_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TCaratteristica_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TCaratteristica';
end;

function TCaratteristica_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property ProdottoId: Int read write;' + #10
    + 'property Ordine: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Valore: string read write;' + #10
    ;
end;

type
  TEtichetta_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TEtichetta_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TEtichetta_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id nome ') >= 0;
end;

function TEtichetta_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TEtichetta;
begin
  Result := PspNone();
  Target := TEtichetta(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TEtichetta.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TEtichetta.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TEtichetta.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TEtichetta.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TEtichetta.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TEtichetta.Nome');
        Result := PspText(Target.Nome);
      end;
  else
    PspBeanNoMember('TEtichetta', Member);
  end;
end;

function TEtichetta_Class.TypeName: string;
begin
  Result := 'TEtichetta';
end;

function TEtichetta_Class.NewBean: TPspBean;
begin
  Result := TEtichetta.Create();
end;

function TEtichetta_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TEtichetta_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TEtichetta';
end;

function TEtichetta_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    ;
end;

type
  TSchedaTecnica_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TSchedaTecnica_Class = class(TPspBeanClass)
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

function TSchedaTecnica_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id ') >= 0;
end;

function TSchedaTecnica_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TSchedaTecnica;
begin
  Result := PspNone();
  Target := TSchedaTecnica(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSchedaTecnica.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TSchedaTecnica.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSchedaTecnica.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
  else
    PspBeanNoMember('TSchedaTecnica', Member);
  end;
end;

function TSchedaTecnica_Class.TypeName: string;
begin
  Result := 'TSchedaTecnica';
end;

function TSchedaTecnica_Class.NewBean: TPspBean;
begin
  Result := TSchedaTecnica.Create();
end;

function TSchedaTecnica_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TSchedaTecnica_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TSchedaTecnica';
end;

function TSchedaTecnica_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    ;
end;

function TSchedaTecnica_Class.Nested: string;
begin
  Result := ''
    + 'Etichette=list:TEtichetta write hidden' + #10
    + 'Voci=list:TCaratteristica write hidden' + #10
    ;
end;

function TSchedaTecnica_Class.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
end;

procedure TSchedaTecnica_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

function TSchedaTecnica_Class.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
  if (Name = 'etichette') and (TSchedaTecnica(Bean).Etichette <> nil) then
    Result := TSchedaTecnica(Bean).Etichette.Count;
  if (Name = 'voci') and (TSchedaTecnica(Bean).Voci <> nil) then
    Result := TSchedaTecnica(Bean).Voci.Count;
end;

function TSchedaTecnica_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
  if Name = 'etichette' then
    Result := TSchedaTecnica(Bean).Etichette[Index];
  if Name = 'voci' then
    Result := TSchedaTecnica(Bean).Voci[Index];
end;

procedure TSchedaTecnica_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
  if Name = 'etichette' then
  begin
    if TSchedaTecnica(Bean).Etichette = nil then
      TSchedaTecnica(Bean).Etichette := TList<TEtichetta>.Create();
    TSchedaTecnica(Bean).Etichette.Add(TEtichetta(Value));
  end;
  if Name = 'voci' then
  begin
    if TSchedaTecnica(Bean).Voci = nil then
      TSchedaTecnica(Bean).Voci := TList<TCaratteristica>.Create();
    TSchedaTecnica(Bean).Voci.Add(TCaratteristica(Value));
  end;
end;

type
  TSito_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TSito_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TSito_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' categoria categorie titolo canonico token avviso fornitore carrellopezzi ') >= 0;
end;

function TSito_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TSito;
begin
  Result := PspNone();
  Target := TSito(Bean);
  case Member of
    'categoria':
      begin
        PspBeanReadOnly(IsAssignment, 'TSito.Categoria');
        PspBeanNeedCount(Args, 1, 'TSito.Categoria');
        Result := PspBeanResult(Bean, Target.Categoria(Int(PspBeanInteger(Args, 0, 'TSito.Categoria'))), 'TCategoria');
      end;
    'categorie':
      begin
        PspBeanReadOnly(IsAssignment, 'TSito.Categorie');
        PspBeanNeedCount(Args, 0, 'TSito.Categorie');
        Result := PspInteger(Int64(Target.Categorie));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSito.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TSito.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSito.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'canonico':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSito.Canonico');
        Target.Canonico := PspBeanText(Args, 0, 'TSito.Canonico');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSito.Canonico');
        Result := PspText(Target.Canonico);
      end;
    'token':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSito.Token');
        Target.Token := PspBeanText(Args, 0, 'TSito.Token');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSito.Token');
        Result := PspText(Target.Token);
      end;
    'avviso':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSito.Avviso');
        Target.Avviso := PspBeanText(Args, 0, 'TSito.Avviso');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSito.Avviso');
        Result := PspText(Target.Avviso);
      end;
    'fornitore':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSito.Fornitore');
        Target.Fornitore := PspBeanText(Args, 0, 'TSito.Fornitore');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSito.Fornitore');
        Result := PspText(Target.Fornitore);
      end;
    'carrellopezzi':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TSito.CarrelloPezzi');
        Target.CarrelloPezzi := Int(PspBeanInteger(Args, 0, 'TSito.CarrelloPezzi'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TSito.CarrelloPezzi');
        Result := PspInteger(Int64(Target.CarrelloPezzi));
      end;
  else
    PspBeanNoMember('TSito', Member);
  end;
end;

function TSito_Class.TypeName: string;
begin
  Result := 'TSito';
end;

function TSito_Class.NewBean: TPspBean;
begin
  Result := TSito.Create();
end;

function TSito_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TSito_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TSito';
end;

function TSito_Class.Declarations: string;
begin
  Result := ''
    + 'function Categoria(Indice: Int): TCategoria;' + #10
    + 'property Categorie: Int read;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Canonico: string read write;' + #10
    + 'property Token: string read write;' + #10
    + 'property Avviso: string read write;' + #10
    + 'property Fornitore: string read write;' + #10
    + 'property CarrelloPezzi: Int read write;' + #10
    ;
end;

type
  TTariffa_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TTariffa_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TTariffa_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id zona codice nome descrizione basecent kgcent gratisdacent giorni ') >= 0;
end;

function TTariffa_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TTariffa;
begin
  Result := PspNone();
  Target := TTariffa(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TTariffa.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'zona':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.Zona');
        Target.Zona := PspBeanText(Args, 0, 'TTariffa.Zona');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.Zona');
        Result := PspText(Target.Zona);
      end;
    'codice':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.Codice');
        Target.Codice := PspBeanText(Args, 0, 'TTariffa.Codice');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.Codice');
        Result := PspText(Target.Codice);
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TTariffa.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.Nome');
        Result := PspText(Target.Nome);
      end;
    'descrizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.Descrizione');
        Target.Descrizione := PspBeanText(Args, 0, 'TTariffa.Descrizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.Descrizione');
        Result := PspText(Target.Descrizione);
      end;
    'basecent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.BaseCent');
        Target.BaseCent := Int(PspBeanInteger(Args, 0, 'TTariffa.BaseCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.BaseCent');
        Result := PspInteger(Int64(Target.BaseCent));
      end;
    'kgcent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.KgCent');
        Target.KgCent := Int(PspBeanInteger(Args, 0, 'TTariffa.KgCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.KgCent');
        Result := PspInteger(Int64(Target.KgCent));
      end;
    'gratisdacent':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.GratisDaCent');
        Target.GratisDaCent := Int(PspBeanInteger(Args, 0, 'TTariffa.GratisDaCent'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.GratisDaCent');
        Result := PspInteger(Int64(Target.GratisDaCent));
      end;
    'giorni':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TTariffa.Giorni');
        Target.Giorni := Int(PspBeanInteger(Args, 0, 'TTariffa.Giorni'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TTariffa.Giorni');
        Result := PspInteger(Int64(Target.Giorni));
      end;
  else
    PspBeanNoMember('TTariffa', Member);
  end;
end;

function TTariffa_Class.TypeName: string;
begin
  Result := 'TTariffa';
end;

function TTariffa_Class.NewBean: TPspBean;
begin
  Result := TTariffa.Create();
end;

function TTariffa_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TTariffa_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TTariffa';
end;

function TTariffa_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Zona: string read write;' + #10
    + 'property Codice: string read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    + 'property BaseCent: Int read write;' + #10
    + 'property KgCent: Int read write;' + #10
    + 'property GratisDaCent: Int read write;' + #10
    + 'property Giorni: Int read write;' + #10
    ;
end;

type
  TUtente_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TUtente_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
    function Stored: string; override;
    function StoredGet(Bean: TPspBean; const Name: string): TPspValue; override;
    procedure StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>); override;
  end;

function TUtente_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' puo id nome ruolo email ') >= 0;
end;

function TUtente_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TUtente;
begin
  Result := PspNone();
  Target := TUtente(Bean);
  case Member of
    'puo':
      begin
        PspBeanReadOnly(IsAssignment, 'TUtente.Puo');
        PspBeanNeedCount(Args, 1, 'TUtente.Puo');
        Result := PspBoolean(Target.Puo(PspBeanText(Args, 0, 'TUtente.Puo')));
      end;
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TUtente.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TUtente.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TUtente.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TUtente.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TUtente.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TUtente.Nome');
        Result := PspText(Target.Nome);
      end;
    'ruolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TUtente.Ruolo');
        Target.Ruolo := PspBeanText(Args, 0, 'TUtente.Ruolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TUtente.Ruolo');
        Result := PspText(Target.Ruolo);
      end;
    'email':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TUtente.Email');
        Target.Email := PspBeanText(Args, 0, 'TUtente.Email');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TUtente.Email');
        Result := PspText(Target.Email);
      end;
  else
    PspBeanNoMember('TUtente', Member);
  end;
end;

function TUtente_Class.TypeName: string;
begin
  Result := 'TUtente';
end;

function TUtente_Class.NewBean: TPspBean;
begin
  Result := TUtente.Create();
end;

function TUtente_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TUtente_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TUtente';
end;

function TUtente_Class.Declarations: string;
begin
  Result := ''
    + 'function Puo(Zona: string): Boolean;' + #10
    + 'property Id: Int read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Ruolo: string read write;' + #10
    + 'property Email: string read write;' + #10
    ;
end;

function TUtente_Class.Stored: string;
begin
  Result := ''
    + 'property Impronta: string read write;' + #10
    + 'property Attivo: Boolean read write;' + #10
    + 'property Permesso: Boolean read write;' + #10
    + 'property Creato: TDateTime read write;' + #10
    + 'property UltimoAccesso: TDateTime read write;' + #10
    + 'property Versione: Int read write;' + #10
    ;
end;

function TUtente_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  case Name of
    'impronta': Result := PspText(TUtente(Bean).Impronta);
    'attivo': Result := PspBoolean(TUtente(Bean).Attivo);
    'permesso': Result := PspBoolean(TUtente(Bean).Permesso);
    'creato': Result := PspFromDateTime(TUtente(Bean).Creato);
    'ultimoaccesso': Result := PspFromDateTime(TUtente(Bean).UltimoAccesso);
    'versione': Result := PspInteger(Int64(TUtente(Bean).Versione));
  else
    PspBeanNoMember('TUtente', Name);
  end;
end;

procedure TUtente_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  case Name of
    'impronta': TUtente(Bean).Impronta := PspBeanText(Args, 0, 'TUtente.Impronta');
    'attivo': TUtente(Bean).Attivo := PspBeanBoolean(Args, 0, 'TUtente.Attivo');
    'permesso': TUtente(Bean).Permesso := PspBeanBoolean(Args, 0, 'TUtente.Permesso');
    'creato': TUtente(Bean).Creato := PspToDateTime(Args[0], 'TUtente.Creato');
    'ultimoaccesso': TUtente(Bean).UltimoAccesso := PspToDateTime(Args[0], 'TUtente.UltimoAccesso');
    'versione': TUtente(Bean).Versione := Int(PspBeanInteger(Args, 0, 'TUtente.Versione'));
  else
    PspBeanNoMember('TUtente', Name);
  end;
end;

type
  TProdottoDati_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TProdottoDati_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TProdottoDati_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nome descrizione colore categoriaid prezzo giacenza pesog invendita ') >= 0;
end;

function TProdottoDati_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TProdottoDati;
begin
  Result := PspNone();
  Target := TProdottoDati(Bean);
  case Member of
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TProdottoDati.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.Nome');
        Result := PspText(Target.Nome);
      end;
    'descrizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.Descrizione');
        Target.Descrizione := PspBeanText(Args, 0, 'TProdottoDati.Descrizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.Descrizione');
        Result := PspText(Target.Descrizione);
      end;
    'colore':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.Colore');
        Target.Colore := PspBeanText(Args, 0, 'TProdottoDati.Colore');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.Colore');
        Result := PspText(Target.Colore);
      end;
    'categoriaid':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.CategoriaId');
        Target.CategoriaId := Int(PspBeanInteger(Args, 0, 'TProdottoDati.CategoriaId'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.CategoriaId');
        Result := PspInteger(Int64(Target.CategoriaId));
      end;
    'prezzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.Prezzo');
        Target.Prezzo := Int(PspBeanInteger(Args, 0, 'TProdottoDati.Prezzo'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.Prezzo');
        Result := PspInteger(Int64(Target.Prezzo));
      end;
    'giacenza':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.Giacenza');
        Target.Giacenza := Int(PspBeanInteger(Args, 0, 'TProdottoDati.Giacenza'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.Giacenza');
        Result := PspInteger(Int64(Target.Giacenza));
      end;
    'pesog':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.PesoG');
        Target.PesoG := Int(PspBeanInteger(Args, 0, 'TProdottoDati.PesoG'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.PesoG');
        Result := PspInteger(Int64(Target.PesoG));
      end;
    'invendita':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdottoDati.InVendita');
        Target.InVendita := PspBeanBoolean(Args, 0, 'TProdottoDati.InVendita');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdottoDati.InVendita');
        Result := PspBoolean(Target.InVendita);
      end;
  else
    PspBeanNoMember('TProdottoDati', Member);
  end;
end;

function TProdottoDati_Class.TypeName: string;
begin
  Result := 'TProdottoDati';
end;

function TProdottoDati_Class.NewBean: TPspBean;
begin
  Result := TProdottoDati.Create();
end;

function TProdottoDati_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TProdottoDati_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TProdottoDati';
end;

function TProdottoDati_Class.Declarations: string;
begin
  Result := ''
    + 'property Nome: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    + 'property Colore: string read write;' + #10
    + 'property CategoriaId: Int read write;' + #10
    + 'property Prezzo: Int read write;' + #10
    + 'property Giacenza: Int read write;' + #10
    + 'property PesoG: Int read write;' + #10
    + 'property InVendita: Boolean read write;' + #10
    ;
end;

type
  TDatiProdotto_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TDatiProdotto_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TDatiProdotto_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nome descrizione categoria prezzo giacenza peso colore caratteristiche etichette in_vendita ') >= 0;
end;

function TDatiProdotto_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TDatiProdotto;
begin
  Result := PspNone();
  Target := TDatiProdotto(Bean);
  case Member of
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TDatiProdotto.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Nome');
        Result := PspText(Target.Nome);
      end;
    'descrizione':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Descrizione');
        Target.Descrizione := PspBeanText(Args, 0, 'TDatiProdotto.Descrizione');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Descrizione');
        Result := PspText(Target.Descrizione);
      end;
    'categoria':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Categoria');
        Target.Categoria := PspBeanText(Args, 0, 'TDatiProdotto.Categoria');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Categoria');
        Result := PspText(Target.Categoria);
      end;
    'prezzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Prezzo');
        Target.Prezzo := PspBeanText(Args, 0, 'TDatiProdotto.Prezzo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Prezzo');
        Result := PspText(Target.Prezzo);
      end;
    'giacenza':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Giacenza');
        Target.Giacenza := PspBeanText(Args, 0, 'TDatiProdotto.Giacenza');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Giacenza');
        Result := PspText(Target.Giacenza);
      end;
    'peso':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Peso');
        Target.Peso := PspBeanText(Args, 0, 'TDatiProdotto.Peso');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Peso');
        Result := PspText(Target.Peso);
      end;
    'colore':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Colore');
        Target.Colore := PspBeanText(Args, 0, 'TDatiProdotto.Colore');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Colore');
        Result := PspText(Target.Colore);
      end;
    'caratteristiche':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Caratteristiche');
        Target.Caratteristiche := PspBeanText(Args, 0, 'TDatiProdotto.Caratteristiche');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Caratteristiche');
        Result := PspText(Target.Caratteristiche);
      end;
    'etichette':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.Etichette');
        Target.Etichette := PspBeanText(Args, 0, 'TDatiProdotto.Etichette');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.Etichette');
        Result := PspText(Target.Etichette);
      end;
    'in_vendita':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiProdotto.In_Vendita');
        Target.In_Vendita := PspBeanBoolean(Args, 0, 'TDatiProdotto.In_Vendita');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiProdotto.In_Vendita');
        Result := PspBoolean(Target.In_Vendita);
      end;
  else
    PspBeanNoMember('TDatiProdotto', Member);
  end;
end;

function TDatiProdotto_Class.TypeName: string;
begin
  Result := 'TDatiProdotto';
end;

function TDatiProdotto_Class.NewBean: TPspBean;
begin
  Result := TDatiProdotto.Create();
end;

function TDatiProdotto_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TDatiProdotto_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TDatiProdotto';
end;

function TDatiProdotto_Class.Declarations: string;
begin
  Result := ''
    + 'property Nome: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    + 'property Categoria: string read write;' + #10
    + 'property Prezzo: string read write;' + #10
    + 'property Giacenza: string read write;' + #10
    + 'property Peso: string read write;' + #10
    + 'property Colore: string read write;' + #10
    + 'property Caratteristiche: string read write;' + #10
    + 'property Etichette: string read write;' + #10
    + 'property In_Vendita: Boolean read write;' + #10
    ;
end;

type
  TDatiUtente_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TDatiUtente_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TDatiUtente_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nome ruolo email attivo parola toglifattore ') >= 0;
end;

function TDatiUtente_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TDatiUtente;
begin
  Result := PspNone();
  Target := TDatiUtente(Bean);
  case Member of
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiUtente.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TDatiUtente.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiUtente.Nome');
        Result := PspText(Target.Nome);
      end;
    'ruolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiUtente.Ruolo');
        Target.Ruolo := PspBeanText(Args, 0, 'TDatiUtente.Ruolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiUtente.Ruolo');
        Result := PspText(Target.Ruolo);
      end;
    'email':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiUtente.Email');
        Target.Email := PspBeanText(Args, 0, 'TDatiUtente.Email');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiUtente.Email');
        Result := PspText(Target.Email);
      end;
    'attivo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiUtente.Attivo');
        Target.Attivo := PspBeanBoolean(Args, 0, 'TDatiUtente.Attivo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiUtente.Attivo');
        Result := PspBoolean(Target.Attivo);
      end;
    'parola':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiUtente.Parola');
        Target.Parola := PspBeanText(Args, 0, 'TDatiUtente.Parola');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiUtente.Parola');
        Result := PspText(Target.Parola);
      end;
    'toglifattore':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiUtente.TogliFattore');
        Target.TogliFattore := PspBeanBoolean(Args, 0, 'TDatiUtente.TogliFattore');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiUtente.TogliFattore');
        Result := PspBoolean(Target.TogliFattore);
      end;
  else
    PspBeanNoMember('TDatiUtente', Member);
  end;
end;

function TDatiUtente_Class.TypeName: string;
begin
  Result := 'TDatiUtente';
end;

function TDatiUtente_Class.NewBean: TPspBean;
begin
  Result := TDatiUtente.Create();
end;

function TDatiUtente_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TDatiUtente_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TDatiUtente';
end;

function TDatiUtente_Class.Declarations: string;
begin
  Result := ''
    + 'property Nome: string read write;' + #10
    + 'property Ruolo: string read write;' + #10
    + 'property Email: string read write;' + #10
    + 'property Attivo: Boolean read write;' + #10
    + 'property Parola: string read write;' + #10
    + 'property TogliFattore: Boolean read write;' + #10
    ;
end;

type
  TApiProdottiController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TApiProdottiController_Actions.TypeName: string;
begin
  Result := 'TApiProdottiController';
end;

function TApiProdottiController_Actions.NewController: TPspController;
begin
  Result := TApiProdottiController.Create();
end;

function TApiProdottiController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda crea cambia togli ') >= 0);
end;

procedure TApiProdottiController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TApiProdottiController;
begin
  Target := TApiProdottiController(Controller);
  case Action of
    'elenco':
      Target.Elenco(Int(PspActionInteger(Controller, 'Pagina')));
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'crea':
      Target.Crea(TProdottoDati(PspActionObject(Controller, TProdottoDati.Create())));
    'cambia':
      Target.Cambia(Int(PspActionInteger(Controller, 'Id')), TProdottoDati(PspActionObject(Controller, TProdottoDati.Create())));
    'togli':
      Target.Togli(Int(PspActionInteger(Controller, 'Id')));
  else
    PspBeanNoMember('TApiProdottiController', Action);
  end;
end;

type
  TProdottoController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TProdottoController_Actions.TypeName: string;
begin
  Result := 'TProdottoController';
end;

function TProdottoController_Actions.NewController: TPspController;
begin
  Result := TProdottoController.Create();
end;

function TProdottoController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' perindirizzo pernumero ') >= 0);
end;

procedure TProdottoController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TProdottoController;
begin
  Target := TProdottoController(Controller);
  case Action of
    'perindirizzo':
      Target.PerIndirizzo(PspActionText(Controller, 'Cat'), PspActionText(Controller, 'Slug'), Int(PspActionInteger(Controller, 'Foto')));
    'pernumero':
      Target.PerNumero(PspActionText(Controller, 'Id'), Int(PspActionInteger(Controller, 'Foto')));
  else
    PspBeanNoMember('TProdottoController', Action);
  end;
end;

type
  TAdminCategorieController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TAdminCategorieController_Actions.TypeName: string;
begin
  Result := 'TAdminCategorieController';
end;

function TAdminCategorieController_Actions.NewController: TPspController;
begin
  Result := TAdminCategorieController.Create();
end;

function TAdminCategorieController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco creaosposta scheda salvaotogli ') >= 0);
end;

procedure TAdminCategorieController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TAdminCategorieController;
begin
  Target := TAdminCategorieController(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'creaosposta':
      Target.CreaOSposta(PspActionText(Controller, 'Azione'), Int(PspActionInteger(Controller, 'Id')));
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'salvaotogli':
      Target.SalvaOTogli(Int(PspActionInteger(Controller, 'Id')), PspActionText(Controller, 'Azione'));
  else
    PspBeanNoMember('TAdminCategorieController', Action);
  end;
end;

type
  TAdminLavoriController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TAdminLavoriController_Actions.TypeName: string;
begin
  Result := 'TAdminLavoriController';
end;

function TAdminLavoriController_Actions.NewController: TPspController;
begin
  Result := TAdminLavoriController.Create();
end;

function TAdminLavoriController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco cambia ') >= 0);
end;

procedure TAdminLavoriController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TAdminLavoriController;
begin
  Target := TAdminLavoriController(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'cambia':
      Target.Cambia(PspActionText(Controller, 'Azione'), PspActionText(Controller, 'Riga'));
  else
    PspBeanNoMember('TAdminLavoriController', Action);
  end;
end;

type
  TAdminLoggerController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TAdminLoggerController_Actions.TypeName: string;
begin
  Result := 'TAdminLoggerController';
end;

function TAdminLoggerController_Actions.NewController: TPspController;
begin
  Result := TAdminLoggerController.Create();
end;

function TAdminLoggerController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco cambia ') >= 0);
end;

procedure TAdminLoggerController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TAdminLoggerController;
begin
  Target := TAdminLoggerController(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'cambia':
      Target.Cambia(PspActionText(Controller, 'Logger'), PspActionText(Controller, 'Livello'));
  else
    PspBeanNoMember('TAdminLoggerController', Action);
  end;
end;

type
  TAdminOrdiniController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TAdminOrdiniController_Actions.TypeName: string;
begin
  Result := 'TAdminOrdiniController';
end;

function TAdminOrdiniController_Actions.NewController: TPspController;
begin
  Result := TAdminOrdiniController.Create();
end;

function TAdminOrdiniController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda cambiastato ') >= 0);
end;

procedure TAdminOrdiniController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TAdminOrdiniController;
begin
  Target := TAdminOrdiniController(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'scheda':
      Target.Scheda(PspActionText(Controller, 'Codice'));
    'cambiastato':
      Target.CambiaStato(PspActionText(Controller, 'Codice'), PspActionText(Controller, 'Stato'));
  else
    PspBeanNoMember('TAdminOrdiniController', Action);
  end;
end;

type
  TAdminProdottiController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TAdminProdottiController_Actions.TypeName: string;
begin
  Result := 'TAdminProdottiController';
end;

function TAdminProdottiController_Actions.NewController: TPspController;
begin
  Result := TAdminProdottiController.Create();
end;

function TAdminProdottiController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco rigenera nuovo crea scheda cambia ') >= 0);
end;

procedure TAdminProdottiController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TAdminProdottiController;
begin
  Target := TAdminProdottiController(Controller);
  case Action of
    'elenco':
      Target.Elenco(Int(PspActionInteger(Controller, 'Continua')));
    'rigenera':
      Target.Rigenera(PspActionText(Controller, 'Azione'), Int(PspActionInteger(Controller, 'Da')));
    'nuovo':
      Target.Nuovo();
    'crea':
      Target.Crea(TDatiProdotto(PspActionObject(Controller, TDatiProdotto.Create())));
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'cambia':
      Target.Cambia(Int(PspActionInteger(Controller, 'Id')), PspActionText(Controller, 'Azione'), TDatiProdotto(PspActionObject(Controller, TDatiProdotto.Create())));
  else
    PspBeanNoMember('TAdminProdottiController', Action);
  end;
end;

type
  TAdminUtentiController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TAdminUtentiController_Actions.TypeName: string;
begin
  Result := 'TAdminUtentiController';
end;

function TAdminUtentiController_Actions.NewController: TPspController;
begin
  Result := TAdminUtentiController.Create();
end;

function TAdminUtentiController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco nuovo crea scheda modifica ') >= 0);
end;

procedure TAdminUtentiController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TAdminUtentiController;
begin
  Target := TAdminUtentiController(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'nuovo':
      Target.Nuovo();
    'crea':
      Target.Crea(TDatiUtente(PspActionObject(Controller, TDatiUtente.Create())));
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'modifica':
      Target.Modifica(Int(PspActionInteger(Controller, 'Id')), TDatiUtente(PspActionObject(Controller, TDatiUtente.Create())));
  else
    PspBeanNoMember('TAdminUtentiController', Action);
  end;
end;

type
  TAdminProfiloController_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TAdminProfiloController_Actions.TypeName: string;
begin
  Result := 'TAdminProfiloController';
end;

function TAdminProfiloController_Actions.NewController: TPspController;
begin
  Result := TAdminProfiloController.Create();
end;

function TAdminProfiloController_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' vedi cambia emetti revoca fattore ') >= 0);
end;

procedure TAdminProfiloController_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TAdminProfiloController;
begin
  Target := TAdminProfiloController(Controller);
  case Action of
    'vedi':
      Target.Vedi();
    'cambia':
      Target.Cambia(PspActionText(Controller, 'Azione'), PspActionText(Controller, 'Attuale'), PspActionText(Controller, 'Nuova'), PspActionText(Controller, 'Ripeti'), PspActionText(Controller, 'Email'));
    'emetti':
      Target.Emetti(PspActionText(Controller, 'Nome'), PspActionText(Controller, 'Ambito'), Int(PspActionInteger(Controller, 'Giorni')));
    'revoca':
      Target.Revoca(PspActionText(Controller, 'Id'));
    'fattore':
      Target.Fattore(PspActionText(Controller, 'Azione'), PspActionText(Controller, 'Codice'));
  else
    PspBeanNoMember('TAdminProfiloController', Action);
  end;
end;

function TAppLogDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TAppLogDao.Create(Session);
end;

procedure TAppLogDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TAppLogDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TAppLogDao_Wiring.TypeName: string;
begin
  Result := 'TAppLogDao';
end;

function TAppLogDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TAppLogDao_Wiring.Lineage: string;
begin
  Result := ' tapplogdao tpspentitydao ';
end;

function TAppLogDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TAppLogDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAppLogDao_Create;
end;

function TAppLogDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAppLogDao_Assign;
end;

function TAppLogDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TBaseDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TBaseDao.Create(Session);
end;

procedure TBaseDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TBaseDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TBaseDao_Wiring.TypeName: string;
begin
  Result := 'TBaseDao';
end;

function TBaseDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TBaseDao_Wiring.Lineage: string;
begin
  Result := ' tbasedao tpspdao ';
end;

function TBaseDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TBaseDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TBaseDao_Create;
end;

function TBaseDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TBaseDao_Assign;
end;

function TBaseDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCarrelloDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TCarrelloDao.Create(Session);
end;

procedure TCarrelloDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCarrelloDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TCarrelloDao_Wiring.TypeName: string;
begin
  Result := 'TCarrelloDao';
end;

function TCarrelloDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TCarrelloDao_Wiring.Lineage: string;
begin
  Result := ' tcarrellodao tbasedao tpspdao ';
end;

function TCarrelloDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TCarrelloDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCarrelloDao_Create;
end;

function TCarrelloDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCarrelloDao_Assign;
end;

function TCarrelloDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TCategoriaDao_Transactional = class(TCategoriaDao)
  protected
    procedure Scambia(Prima, Seconda: TCategoria); override;
  end;

procedure TCategoriaDao_Transactional.Scambia(Prima, Seconda: TCategoria);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TCategoriaDao.Scambia', '');
    inherited Scambia(Prima, Seconda);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TCategoriaDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TCategoriaDao_Transactional.Create(Session);
end;

procedure TCategoriaDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TCategoriaDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TCategoriaDao_Wiring.TypeName: string;
begin
  Result := 'TCategoriaDao';
end;

function TCategoriaDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TCategoriaDao_Wiring.Lineage: string;
begin
  Result := ' tcategoriadao tpspentitydao ';
end;

function TCategoriaDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TCategoriaDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCategoriaDao_Create;
end;

function TCategoriaDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCategoriaDao_Assign;
end;

function TCategoriaDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TFotoDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TFotoDao.Create(Session);
end;

procedure TFotoDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TFotoDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TFotoDao_Wiring.TypeName: string;
begin
  Result := 'TFotoDao';
end;

function TFotoDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TFotoDao_Wiring.Lineage: string;
begin
  Result := ' tfotodao tbasedao tpspdao ';
end;

function TFotoDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TFotoDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TFotoDao_Create;
end;

function TFotoDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TFotoDao_Assign;
end;

function TFotoDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TOrdineDao_Transactional = class(TOrdineDao)
  protected
    function Scrivi(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string; SpedizioneCent: Int; const Modo: string): string; override;
  end;

function TOrdineDao_Transactional.Scrivi(Carrello: TCarrello; Dati: TPspForm; const Spedizione: string; SpedizioneCent: Int; const Modo: string): string;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TOrdineDao.Scrivi', '');
    Result := inherited Scrivi(Carrello, Dati, Spedizione, SpedizioneCent, Modo);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TOrdineDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TOrdineDao_Transactional.Create(Session);
end;

procedure TOrdineDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TOrdineDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TOrdineDao_Wiring.TypeName: string;
begin
  Result := 'TOrdineDao';
end;

function TOrdineDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TOrdineDao_Wiring.Lineage: string;
begin
  Result := ' tordinedao tpspentitydao ';
end;

function TOrdineDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TOrdineDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TOrdineDao_Create;
end;

function TOrdineDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TOrdineDao_Assign;
end;

function TOrdineDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TProdottoDao_Transactional = class(TProdottoDao)
  public
    function Crea(const Nome, Descrizione, SlugProposto, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int): Int; override;
    function Aggiorna(Id: Int; const Nome, Descrizione, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int; InVendita: Boolean): Boolean; override;
  end;

function TProdottoDao_Transactional.Crea(const Nome, Descrizione, SlugProposto, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int): Int;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TProdottoDao.Crea', '');
    Result := inherited Crea(Nome, Descrizione, SlugProposto, Colore, CategoriaId, Prezzo, Giacenza, PesoG);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TProdottoDao_Transactional.Aggiorna(Id: Int; const Nome, Descrizione, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int; InVendita: Boolean): Boolean;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TProdottoDao.Aggiorna', '');
    Result := inherited Aggiorna(Id, Nome, Descrizione, Colore, CategoriaId, Prezzo, Giacenza, PesoG, InVendita);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TProdottoDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TProdottoDao_Transactional.Create(Session);
end;

procedure TProdottoDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TProdottoDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TProdottoDao_Wiring.TypeName: string;
begin
  Result := 'TProdottoDao';
end;

function TProdottoDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TProdottoDao_Wiring.Lineage: string;
begin
  Result := ' tprodottodao tpspentitydao ';
end;

function TProdottoDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TProdottoDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TProdottoDao_Create;
end;

function TProdottoDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TProdottoDao_Assign;
end;

function TProdottoDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TRegistroDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TRegistroDao.Create(Session);
end;

procedure TRegistroDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TRegistroDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TRegistroDao_Wiring.TypeName: string;
begin
  Result := 'TRegistroDao';
end;

function TRegistroDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TRegistroDao_Wiring.Lineage: string;
begin
  Result := ' tregistrodao tbasedao tpspdao ';
end;

function TRegistroDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TRegistroDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TRegistroDao_Create;
end;

function TRegistroDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TRegistroDao_Assign;
end;

function TRegistroDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TEtichettaDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TEtichettaDao.Create(Session);
end;

procedure TEtichettaDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TEtichettaDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TEtichettaDao_Wiring.TypeName: string;
begin
  Result := 'TEtichettaDao';
end;

function TEtichettaDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TEtichettaDao_Wiring.Lineage: string;
begin
  Result := ' tetichettadao tpspentitydao ';
end;

function TEtichettaDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TEtichettaDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TEtichettaDao_Create;
end;

function TEtichettaDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TEtichettaDao_Assign;
end;

function TEtichettaDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TSchedaTecnicaDao_Transactional = class(TSchedaTecnicaDao)
  public
    procedure Scrivi(ProdottoId: Int; const Testo: string); override;
    procedure ScriviEtichette(ProdottoId: Int; const Testo: string); override;
  end;

procedure TSchedaTecnicaDao_Transactional.Scrivi(ProdottoId: Int; const Testo: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TSchedaTecnicaDao.Scrivi', '');
    inherited Scrivi(ProdottoId, Testo);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TSchedaTecnicaDao_Transactional.ScriviEtichette(ProdottoId: Int; const Testo: string);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), 'TSchedaTecnicaDao.ScriviEtichette', '');
    inherited ScriviEtichette(ProdottoId, Testo);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TSchedaTecnicaDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TSchedaTecnicaDao_Transactional.Create(Session);
end;

procedure TSchedaTecnicaDao_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TSchedaTecnicaDao(Target).Etichette := TEtichettaDao(Value);
  end;
end;

type
  TSchedaTecnicaDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TSchedaTecnicaDao_Wiring.TypeName: string;
begin
  Result := 'TSchedaTecnicaDao';
end;

function TSchedaTecnicaDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TSchedaTecnicaDao_Wiring.Lineage: string;
begin
  Result := ' tschedatecnicadao tpspentitydao ';
end;

function TSchedaTecnicaDao_Wiring.Properties: string;
begin
  Result := 'Etichette=object:TEtichettaDao' + #10 + '';
end;

function TSchedaTecnicaDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TSchedaTecnicaDao_Create;
end;

function TSchedaTecnicaDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TSchedaTecnicaDao_Assign;
end;

function TSchedaTecnicaDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TSpedizioneDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TSpedizioneDao.Create(Session);
end;

procedure TSpedizioneDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TSpedizioneDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TSpedizioneDao_Wiring.TypeName: string;
begin
  Result := 'TSpedizioneDao';
end;

function TSpedizioneDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TSpedizioneDao_Wiring.Lineage: string;
begin
  Result := ' tspedizionedao tbasedao tpspdao ';
end;

function TSpedizioneDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TSpedizioneDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TSpedizioneDao_Create;
end;

function TSpedizioneDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TSpedizioneDao_Assign;
end;

function TSpedizioneDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TUtenteDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TUtenteDao.Create(Session);
end;

procedure TUtenteDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TUtenteDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TUtenteDao_Wiring.TypeName: string;
begin
  Result := 'TUtenteDao';
end;

function TUtenteDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TUtenteDao_Wiring.Lineage: string;
begin
  Result := ' tutentedao tpspentitydao ';
end;

function TUtenteDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TUtenteDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TUtenteDao_Create;
end;

function TUtenteDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TUtenteDao_Assign;
end;

function TUtenteDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TApiProdottiController_Create(Session: TPspDbSession): TObject;
begin
  Result := TApiProdottiController.Create();
end;

procedure TApiProdottiController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TApiProdottiController(Target).Prodotti := TProdottoDao(Value);
    1: TApiProdottiController(Target).Categorie := TCategoriaDao(Value);
    2: TApiProdottiController(Target).Registro := TRegistroDao(Value);
    3: TApiProdottiController(Target).Accesso := TAccesso(Value);
  end;
end;

type
  TApiProdottiController_Wiring = class(TPspWiring)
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

function TApiProdottiController_Wiring.TypeName: string;
begin
  Result := 'TApiProdottiController';
end;

function TApiProdottiController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TApiProdottiController_Wiring.Lineage: string;
begin
  Result := ' tapiprodotticontroller tpspcontroller ';
end;

function TApiProdottiController_Wiring.Properties: string;
begin
  Result := 'Prodotti=object:TProdottoDao' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Registro=object:TRegistroDao' + #10 + 'Accesso=object:TAccesso' + #10 + '';
end;

function TApiProdottiController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TApiProdottiController_Create;
end;

function TApiProdottiController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TApiProdottiController_Assign;
end;

function TApiProdottiController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TApiProdottiController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TApiProdottiController;
end;

function TBottegaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TBottegaController.Create();
end;

procedure TBottegaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TBottegaController(Target).Categorie := TCategoriaDao(Value);
    1: TBottegaController(Target).Prodotti := TProdottoDao(Value);
    2: TBottegaController(Target).Carrelli := TCarrelloDao(Value);
    3: TBottegaController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TBottegaController(Target).Ordini := TOrdineDao(Value);
    5: TBottegaController(Target).Fotografie := TFotoDao(Value);
    6: TBottegaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TBottegaController_Wiring = class(TPspWiring)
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

function TBottegaController_Wiring.TypeName: string;
begin
  Result := 'TBottegaController';
end;

function TBottegaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TBottegaController_Wiring.Lineage: string;
begin
  Result := ' tbottegacontroller tpspcontroller ';
end;

function TBottegaController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TBottegaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TBottegaController_Create;
end;

function TBottegaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TBottegaController_Assign;
end;

function TBottegaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TBottegaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TBottegaController;
end;

function TCarrelloApiController_Create(Session: TPspDbSession): TObject;
begin
  Result := TCarrelloApiController.Create();
end;

procedure TCarrelloApiController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TCarrelloApiController(Target).Categorie := TCategoriaDao(Value);
    1: TCarrelloApiController(Target).Prodotti := TProdottoDao(Value);
    2: TCarrelloApiController(Target).Carrelli := TCarrelloDao(Value);
    3: TCarrelloApiController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TCarrelloApiController(Target).Ordini := TOrdineDao(Value);
    5: TCarrelloApiController(Target).Fotografie := TFotoDao(Value);
    6: TCarrelloApiController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TCarrelloApiController_Wiring = class(TPspWiring)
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

function TCarrelloApiController_Wiring.TypeName: string;
begin
  Result := 'TCarrelloApiController';
end;

function TCarrelloApiController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCarrelloApiController_Wiring.Lineage: string;
begin
  Result := ' tcarrelloapicontroller tbottegacontroller tpspcontroller ';
end;

function TCarrelloApiController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TCarrelloApiController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCarrelloApiController_Create;
end;

function TCarrelloApiController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCarrelloApiController_Assign;
end;

function TCarrelloApiController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCarrelloApiController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCarrelloApiController;
end;

function TCarrelloController_Create(Session: TPspDbSession): TObject;
begin
  Result := TCarrelloController.Create();
end;

procedure TCarrelloController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TCarrelloController(Target).Categorie := TCategoriaDao(Value);
    1: TCarrelloController(Target).Prodotti := TProdottoDao(Value);
    2: TCarrelloController(Target).Carrelli := TCarrelloDao(Value);
    3: TCarrelloController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TCarrelloController(Target).Ordini := TOrdineDao(Value);
    5: TCarrelloController(Target).Fotografie := TFotoDao(Value);
    6: TCarrelloController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TCarrelloController_Wiring = class(TPspWiring)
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

function TCarrelloController_Wiring.TypeName: string;
begin
  Result := 'TCarrelloController';
end;

function TCarrelloController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCarrelloController_Wiring.Lineage: string;
begin
  Result := ' tcarrellocontroller tbottegacontroller tpspcontroller ';
end;

function TCarrelloController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TCarrelloController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCarrelloController_Create;
end;

function TCarrelloController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCarrelloController_Assign;
end;

function TCarrelloController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCarrelloController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCarrelloController;
end;

function TCategoriaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TCategoriaController.Create();
end;

procedure TCategoriaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TCategoriaController(Target).Categorie := TCategoriaDao(Value);
    1: TCategoriaController(Target).Prodotti := TProdottoDao(Value);
    2: TCategoriaController(Target).Carrelli := TCarrelloDao(Value);
    3: TCategoriaController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TCategoriaController(Target).Ordini := TOrdineDao(Value);
    5: TCategoriaController(Target).Fotografie := TFotoDao(Value);
    6: TCategoriaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TCategoriaController_Wiring = class(TPspWiring)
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

function TCategoriaController_Wiring.TypeName: string;
begin
  Result := 'TCategoriaController';
end;

function TCategoriaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCategoriaController_Wiring.Lineage: string;
begin
  Result := ' tcategoriacontroller tbottegacontroller tpspcontroller ';
end;

function TCategoriaController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TCategoriaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCategoriaController_Create;
end;

function TCategoriaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCategoriaController_Assign;
end;

function TCategoriaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCategoriaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCategoriaController;
end;

function TCheckoutController_Create(Session: TPspDbSession): TObject;
begin
  Result := TCheckoutController.Create();
end;

procedure TCheckoutController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TCheckoutController(Target).Categorie := TCategoriaDao(Value);
    1: TCheckoutController(Target).Prodotti := TProdottoDao(Value);
    2: TCheckoutController(Target).Carrelli := TCarrelloDao(Value);
    3: TCheckoutController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TCheckoutController(Target).Ordini := TOrdineDao(Value);
    5: TCheckoutController(Target).Fotografie := TFotoDao(Value);
    6: TCheckoutController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TCheckoutController_Wiring = class(TPspWiring)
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

function TCheckoutController_Wiring.TypeName: string;
begin
  Result := 'TCheckoutController';
end;

function TCheckoutController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCheckoutController_Wiring.Lineage: string;
begin
  Result := ' tcheckoutcontroller tbottegacontroller tpspcontroller ';
end;

function TCheckoutController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TCheckoutController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TCheckoutController_Create;
end;

function TCheckoutController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TCheckoutController_Assign;
end;

function TCheckoutController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCheckoutController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCheckoutController;
end;

function TConfermaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TConfermaController.Create();
end;

procedure TConfermaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TConfermaController(Target).Categorie := TCategoriaDao(Value);
    1: TConfermaController(Target).Prodotti := TProdottoDao(Value);
    2: TConfermaController(Target).Carrelli := TCarrelloDao(Value);
    3: TConfermaController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TConfermaController(Target).Ordini := TOrdineDao(Value);
    5: TConfermaController(Target).Fotografie := TFotoDao(Value);
    6: TConfermaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TConfermaController_Wiring = class(TPspWiring)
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

function TConfermaController_Wiring.TypeName: string;
begin
  Result := 'TConfermaController';
end;

function TConfermaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TConfermaController_Wiring.Lineage: string;
begin
  Result := ' tconfermacontroller tbottegacontroller tpspcontroller ';
end;

function TConfermaController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TConfermaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TConfermaController_Create;
end;

function TConfermaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TConfermaController_Assign;
end;

function TConfermaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TConfermaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TConfermaController;
end;

function TEtichettaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TEtichettaController.Create();
end;

procedure TEtichettaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TEtichettaController(Target).SchedeTecniche := TSchedaTecnicaDao(Value);
    1: TEtichettaController(Target).Categorie := TCategoriaDao(Value);
    2: TEtichettaController(Target).Prodotti := TProdottoDao(Value);
    3: TEtichettaController(Target).Carrelli := TCarrelloDao(Value);
    4: TEtichettaController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TEtichettaController(Target).Ordini := TOrdineDao(Value);
    6: TEtichettaController(Target).Fotografie := TFotoDao(Value);
    7: TEtichettaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TEtichettaController_Wiring = class(TPspWiring)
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

function TEtichettaController_Wiring.TypeName: string;
begin
  Result := 'TEtichettaController';
end;

function TEtichettaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TEtichettaController_Wiring.Lineage: string;
begin
  Result := ' tetichettacontroller tbottegacontroller tpspcontroller ';
end;

function TEtichettaController_Wiring.Properties: string;
begin
  Result := 'SchedeTecniche=object:TSchedaTecnicaDao' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TEtichettaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TEtichettaController_Create;
end;

function TEtichettaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TEtichettaController_Assign;
end;

function TEtichettaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TEtichettaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TEtichettaController;
end;

function TFotoController_Create(Session: TPspDbSession): TObject;
begin
  Result := TFotoController.Create();
end;

procedure TFotoController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TFotoController(Target).Categorie := TCategoriaDao(Value);
    1: TFotoController(Target).Prodotti := TProdottoDao(Value);
    2: TFotoController(Target).Carrelli := TCarrelloDao(Value);
    3: TFotoController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TFotoController(Target).Ordini := TOrdineDao(Value);
    5: TFotoController(Target).Fotografie := TFotoDao(Value);
    6: TFotoController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TFotoController_Wiring = class(TPspWiring)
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

function TFotoController_Wiring.TypeName: string;
begin
  Result := 'TFotoController';
end;

function TFotoController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TFotoController_Wiring.Lineage: string;
begin
  Result := ' tfotocontroller tbottegacontroller tpspcontroller ';
end;

function TFotoController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TFotoController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TFotoController_Create;
end;

function TFotoController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TFotoController_Assign;
end;

function TFotoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TFotoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TFotoController;
end;

function TGestoreErrori_Create(Session: TPspDbSession): TObject;
begin
  Result := TGestoreErrori.Create();
end;

procedure TGestoreErrori_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TGestoreErrori_Wiring = class(TPspWiring)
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

function TGestoreErrori_Wiring.TypeName: string;
begin
  Result := 'TGestoreErrori';
end;

function TGestoreErrori_Wiring.Kind: TPspWiringKind;
begin
  Result := wkErrorHandler;
end;

function TGestoreErrori_Wiring.Lineage: string;
begin
  Result := ' tgestoreerrori tpsperrorhandler ';
end;

function TGestoreErrori_Wiring.Properties: string;
begin
  Result := '';
end;

function TGestoreErrori_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TGestoreErrori_Create;
end;

function TGestoreErrori_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TGestoreErrori_Assign;
end;

function TGestoreErrori_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGestoreErrori_Wiring.ErrorHandlerClass: TPspErrorHandlerClass;
begin
  Result := TGestoreErrori;
end;

function TGrazieController_Create(Session: TPspDbSession): TObject;
begin
  Result := TGrazieController.Create();
end;

procedure TGrazieController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TGrazieController(Target).Categorie := TCategoriaDao(Value);
    1: TGrazieController(Target).Prodotti := TProdottoDao(Value);
    2: TGrazieController(Target).Carrelli := TCarrelloDao(Value);
    3: TGrazieController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TGrazieController(Target).Ordini := TOrdineDao(Value);
    5: TGrazieController(Target).Fotografie := TFotoDao(Value);
    6: TGrazieController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TGrazieController_Wiring = class(TPspWiring)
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

function TGrazieController_Wiring.TypeName: string;
begin
  Result := 'TGrazieController';
end;

function TGrazieController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TGrazieController_Wiring.Lineage: string;
begin
  Result := ' tgraziecontroller tbottegacontroller tpspcontroller ';
end;

function TGrazieController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TGrazieController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TGrazieController_Create;
end;

function TGrazieController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TGrazieController_Assign;
end;

function TGrazieController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGrazieController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TGrazieController;
end;

function THomeController_Create(Session: TPspDbSession): TObject;
begin
  Result := THomeController.Create();
end;

procedure THomeController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: THomeController(Target).Categorie := TCategoriaDao(Value);
    1: THomeController(Target).Prodotti := TProdottoDao(Value);
    2: THomeController(Target).Carrelli := TCarrelloDao(Value);
    3: THomeController(Target).Spedizioni := TSpedizioneDao(Value);
    4: THomeController(Target).Ordini := TOrdineDao(Value);
    5: THomeController(Target).Fotografie := TFotoDao(Value);
    6: THomeController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  THomeController_Wiring = class(TPspWiring)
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

function THomeController_Wiring.TypeName: string;
begin
  Result := 'THomeController';
end;

function THomeController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function THomeController_Wiring.Lineage: string;
begin
  Result := ' thomecontroller tbottegacontroller tpspcontroller ';
end;

function THomeController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function THomeController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @THomeController_Create;
end;

function THomeController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @THomeController_Assign;
end;

function THomeController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function THomeController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := THomeController;
end;

function TListinoController_Create(Session: TPspDbSession): TObject;
begin
  Result := TListinoController.Create();
end;

procedure TListinoController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TListinoController(Target).Categorie := TCategoriaDao(Value);
    1: TListinoController(Target).Prodotti := TProdottoDao(Value);
    2: TListinoController(Target).Carrelli := TCarrelloDao(Value);
    3: TListinoController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TListinoController(Target).Ordini := TOrdineDao(Value);
    5: TListinoController(Target).Fotografie := TFotoDao(Value);
    6: TListinoController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TListinoController_Wiring = class(TPspWiring)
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

function TListinoController_Wiring.TypeName: string;
begin
  Result := 'TListinoController';
end;

function TListinoController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TListinoController_Wiring.Lineage: string;
begin
  Result := ' tlistinocontroller tbottegacontroller tpspcontroller ';
end;

function TListinoController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TListinoController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TListinoController_Create;
end;

function TListinoController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TListinoController_Assign;
end;

function TListinoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TListinoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TListinoController;
end;

function TProdottoController_Create(Session: TPspDbSession): TObject;
begin
  Result := TProdottoController.Create();
end;

procedure TProdottoController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TProdottoController(Target).SchedeTecniche := TSchedaTecnicaDao(Value);
    1: TProdottoController(Target).Categorie := TCategoriaDao(Value);
    2: TProdottoController(Target).Prodotti := TProdottoDao(Value);
    3: TProdottoController(Target).Carrelli := TCarrelloDao(Value);
    4: TProdottoController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TProdottoController(Target).Ordini := TOrdineDao(Value);
    6: TProdottoController(Target).Fotografie := TFotoDao(Value);
    7: TProdottoController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TProdottoController_Wiring = class(TPspWiring)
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

function TProdottoController_Wiring.TypeName: string;
begin
  Result := 'TProdottoController';
end;

function TProdottoController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TProdottoController_Wiring.Lineage: string;
begin
  Result := ' tprodottocontroller tbottegacontroller tpspcontroller ';
end;

function TProdottoController_Wiring.Properties: string;
begin
  Result := 'SchedeTecniche=object:TSchedaTecnicaDao' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TProdottoController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TProdottoController_Create;
end;

function TProdottoController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TProdottoController_Assign;
end;

function TProdottoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TProdottoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TProdottoController;
end;

function TSitemapController_Create(Session: TPspDbSession): TObject;
begin
  Result := TSitemapController.Create();
end;

procedure TSitemapController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TSitemapController(Target).Categorie := TCategoriaDao(Value);
    1: TSitemapController(Target).Prodotti := TProdottoDao(Value);
    2: TSitemapController(Target).Carrelli := TCarrelloDao(Value);
    3: TSitemapController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TSitemapController(Target).Ordini := TOrdineDao(Value);
    5: TSitemapController(Target).Fotografie := TFotoDao(Value);
    6: TSitemapController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TSitemapController_Wiring = class(TPspWiring)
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

function TSitemapController_Wiring.TypeName: string;
begin
  Result := 'TSitemapController';
end;

function TSitemapController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TSitemapController_Wiring.Lineage: string;
begin
  Result := ' tsitemapcontroller tbottegacontroller tpspcontroller ';
end;

function TSitemapController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TSitemapController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TSitemapController_Create;
end;

function TSitemapController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TSitemapController_Assign;
end;

function TSitemapController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TSitemapController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TSitemapController;
end;

function TRobotsController_Create(Session: TPspDbSession): TObject;
begin
  Result := TRobotsController.Create();
end;

procedure TRobotsController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TRobotsController(Target).Categorie := TCategoriaDao(Value);
    1: TRobotsController(Target).Prodotti := TProdottoDao(Value);
    2: TRobotsController(Target).Carrelli := TCarrelloDao(Value);
    3: TRobotsController(Target).Spedizioni := TSpedizioneDao(Value);
    4: TRobotsController(Target).Ordini := TOrdineDao(Value);
    5: TRobotsController(Target).Fotografie := TFotoDao(Value);
    6: TRobotsController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TRobotsController_Wiring = class(TPspWiring)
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

function TRobotsController_Wiring.TypeName: string;
begin
  Result := 'TRobotsController';
end;

function TRobotsController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TRobotsController_Wiring.Lineage: string;
begin
  Result := ' trobotscontroller tbottegacontroller tpspcontroller ';
end;

function TRobotsController_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TRobotsController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TRobotsController_Create;
end;

function TRobotsController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TRobotsController_Assign;
end;

function TRobotsController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TRobotsController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TRobotsController;
end;

function TTestataInterceptor_Create(Session: TPspDbSession): TObject;
begin
  Result := TTestataInterceptor.Create();
end;

procedure TTestataInterceptor_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TTestataInterceptor(Target).Categorie := TCategoriaDao(Value);
  end;
end;

type
  TTestataInterceptor_Wiring = class(TPspWiring)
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

function TTestataInterceptor_Wiring.TypeName: string;
begin
  Result := 'TTestataInterceptor';
end;

function TTestataInterceptor_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TTestataInterceptor_Wiring.Lineage: string;
begin
  Result := ' ttestatainterceptor tpspinterceptor ';
end;

function TTestataInterceptor_Wiring.Properties: string;
begin
  Result := 'Categorie=object:TCategoriaDao' + #10 + '';
end;

function TTestataInterceptor_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TTestataInterceptor_Create;
end;

function TTestataInterceptor_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TTestataInterceptor_Assign;
end;

function TTestataInterceptor_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TTestataInterceptor_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TTestataInterceptor;
end;

function TAccesso_Create(Session: TPspDbSession): TObject;
begin
  Result := TAccesso.Create();
end;

procedure TAccesso_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAccesso(Target).Utenti := TUtenteDao(Value);
    1: TAccesso(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAccesso_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TAccesso_Wiring.TypeName: string;
begin
  Result := 'TAccesso';
end;

function TAccesso_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TAccesso_Wiring.Lineage: string;
begin
  Result := ' taccesso tpspauth ';
end;

function TAccesso_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAccesso_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAccesso_Create;
end;

function TAccesso_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAccesso_Assign;
end;

function TAccesso_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminEntraController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminEntraController.Create();
end;

procedure TAdminEntraController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminEntraController(Target).Accesso := TAccesso(Value);
    1: TAdminEntraController(Target).Categorie := TCategoriaDao(Value);
    2: TAdminEntraController(Target).Prodotti := TProdottoDao(Value);
    3: TAdminEntraController(Target).Carrelli := TCarrelloDao(Value);
    4: TAdminEntraController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TAdminEntraController(Target).Ordini := TOrdineDao(Value);
    6: TAdminEntraController(Target).Fotografie := TFotoDao(Value);
    7: TAdminEntraController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminEntraController_Wiring = class(TPspWiring)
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

function TAdminEntraController_Wiring.TypeName: string;
begin
  Result := 'TAdminEntraController';
end;

function TAdminEntraController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminEntraController_Wiring.Lineage: string;
begin
  Result := ' tadminentracontroller tbottegacontroller tpspcontroller ';
end;

function TAdminEntraController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminEntraController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminEntraController_Create;
end;

function TAdminEntraController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminEntraController_Assign;
end;

function TAdminEntraController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminEntraController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminEntraController;
end;

function TAdminCodiceController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminCodiceController.Create();
end;

procedure TAdminCodiceController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminCodiceController(Target).Accesso := TAccesso(Value);
    1: TAdminCodiceController(Target).Categorie := TCategoriaDao(Value);
    2: TAdminCodiceController(Target).Prodotti := TProdottoDao(Value);
    3: TAdminCodiceController(Target).Carrelli := TCarrelloDao(Value);
    4: TAdminCodiceController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TAdminCodiceController(Target).Ordini := TOrdineDao(Value);
    6: TAdminCodiceController(Target).Fotografie := TFotoDao(Value);
    7: TAdminCodiceController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminCodiceController_Wiring = class(TPspWiring)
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

function TAdminCodiceController_Wiring.TypeName: string;
begin
  Result := 'TAdminCodiceController';
end;

function TAdminCodiceController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminCodiceController_Wiring.Lineage: string;
begin
  Result := ' tadmincodicecontroller tbottegacontroller tpspcontroller ';
end;

function TAdminCodiceController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminCodiceController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminCodiceController_Create;
end;

function TAdminCodiceController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminCodiceController_Assign;
end;

function TAdminCodiceController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminCodiceController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminCodiceController;
end;

function TAdminAttivaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminAttivaController.Create();
end;

procedure TAdminAttivaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminAttivaController(Target).Accesso := TAccesso(Value);
    1: TAdminAttivaController(Target).Categorie := TCategoriaDao(Value);
    2: TAdminAttivaController(Target).Prodotti := TProdottoDao(Value);
    3: TAdminAttivaController(Target).Carrelli := TCarrelloDao(Value);
    4: TAdminAttivaController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TAdminAttivaController(Target).Ordini := TOrdineDao(Value);
    6: TAdminAttivaController(Target).Fotografie := TFotoDao(Value);
    7: TAdminAttivaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminAttivaController_Wiring = class(TPspWiring)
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

function TAdminAttivaController_Wiring.TypeName: string;
begin
  Result := 'TAdminAttivaController';
end;

function TAdminAttivaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminAttivaController_Wiring.Lineage: string;
begin
  Result := ' tadminattivacontroller tbottegacontroller tpspcontroller ';
end;

function TAdminAttivaController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminAttivaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminAttivaController_Create;
end;

function TAdminAttivaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminAttivaController_Assign;
end;

function TAdminAttivaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminAttivaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminAttivaController;
end;

function TAdminFornitoreController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminFornitoreController.Create();
end;

procedure TAdminFornitoreController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminFornitoreController(Target).Accesso := TAccesso(Value);
    1: TAdminFornitoreController(Target).Categorie := TCategoriaDao(Value);
    2: TAdminFornitoreController(Target).Prodotti := TProdottoDao(Value);
    3: TAdminFornitoreController(Target).Carrelli := TCarrelloDao(Value);
    4: TAdminFornitoreController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TAdminFornitoreController(Target).Ordini := TOrdineDao(Value);
    6: TAdminFornitoreController(Target).Fotografie := TFotoDao(Value);
    7: TAdminFornitoreController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminFornitoreController_Wiring = class(TPspWiring)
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

function TAdminFornitoreController_Wiring.TypeName: string;
begin
  Result := 'TAdminFornitoreController';
end;

function TAdminFornitoreController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminFornitoreController_Wiring.Lineage: string;
begin
  Result := ' tadminfornitorecontroller tbottegacontroller tpspcontroller ';
end;

function TAdminFornitoreController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminFornitoreController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminFornitoreController_Create;
end;

function TAdminFornitoreController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminFornitoreController_Assign;
end;

function TAdminFornitoreController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminFornitoreController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminFornitoreController;
end;

function TAdminRitornoController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminRitornoController.Create();
end;

procedure TAdminRitornoController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminRitornoController(Target).Accesso := TAccesso(Value);
    1: TAdminRitornoController(Target).Categorie := TCategoriaDao(Value);
    2: TAdminRitornoController(Target).Prodotti := TProdottoDao(Value);
    3: TAdminRitornoController(Target).Carrelli := TCarrelloDao(Value);
    4: TAdminRitornoController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TAdminRitornoController(Target).Ordini := TOrdineDao(Value);
    6: TAdminRitornoController(Target).Fotografie := TFotoDao(Value);
    7: TAdminRitornoController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminRitornoController_Wiring = class(TPspWiring)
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

function TAdminRitornoController_Wiring.TypeName: string;
begin
  Result := 'TAdminRitornoController';
end;

function TAdminRitornoController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminRitornoController_Wiring.Lineage: string;
begin
  Result := ' tadminritornocontroller tbottegacontroller tpspcontroller ';
end;

function TAdminRitornoController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminRitornoController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminRitornoController_Create;
end;

function TAdminRitornoController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminRitornoController_Assign;
end;

function TAdminRitornoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminRitornoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminRitornoController;
end;

function TAdminCasaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminCasaController.Create();
end;

procedure TAdminCasaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminCasaController(Target).Accesso := TAccesso(Value);
    1: TAdminCasaController(Target).Categorie := TCategoriaDao(Value);
    2: TAdminCasaController(Target).Prodotti := TProdottoDao(Value);
    3: TAdminCasaController(Target).Carrelli := TCarrelloDao(Value);
    4: TAdminCasaController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TAdminCasaController(Target).Ordini := TOrdineDao(Value);
    6: TAdminCasaController(Target).Fotografie := TFotoDao(Value);
    7: TAdminCasaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminCasaController_Wiring = class(TPspWiring)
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

function TAdminCasaController_Wiring.TypeName: string;
begin
  Result := 'TAdminCasaController';
end;

function TAdminCasaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminCasaController_Wiring.Lineage: string;
begin
  Result := ' tadmincasacontroller tbottegacontroller tpspcontroller ';
end;

function TAdminCasaController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminCasaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminCasaController_Create;
end;

function TAdminCasaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminCasaController_Assign;
end;

function TAdminCasaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminCasaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminCasaController;
end;

function TAdminEsciController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminEsciController.Create();
end;

procedure TAdminEsciController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminEsciController(Target).Accesso := TAccesso(Value);
    1: TAdminEsciController(Target).Categorie := TCategoriaDao(Value);
    2: TAdminEsciController(Target).Prodotti := TProdottoDao(Value);
    3: TAdminEsciController(Target).Carrelli := TCarrelloDao(Value);
    4: TAdminEsciController(Target).Spedizioni := TSpedizioneDao(Value);
    5: TAdminEsciController(Target).Ordini := TOrdineDao(Value);
    6: TAdminEsciController(Target).Fotografie := TFotoDao(Value);
    7: TAdminEsciController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminEsciController_Wiring = class(TPspWiring)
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

function TAdminEsciController_Wiring.TypeName: string;
begin
  Result := 'TAdminEsciController';
end;

function TAdminEsciController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminEsciController_Wiring.Lineage: string;
begin
  Result := ' tadminescicontroller tbottegacontroller tpspcontroller ';
end;

function TAdminEsciController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminEsciController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminEsciController_Create;
end;

function TAdminEsciController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminEsciController_Assign;
end;

function TAdminEsciController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminEsciController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminEsciController;
end;

function TAdminCategorieController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminCategorieController.Create();
end;

procedure TAdminCategorieController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminCategorieController(Target).Utenti := TUtenteDao(Value);
    1: TAdminCategorieController(Target).Accesso := TAccesso(Value);
    2: TAdminCategorieController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminCategorieController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminCategorieController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminCategorieController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminCategorieController(Target).Ordini := TOrdineDao(Value);
    7: TAdminCategorieController(Target).Fotografie := TFotoDao(Value);
    8: TAdminCategorieController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminCategorieController_Wiring = class(TPspWiring)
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

function TAdminCategorieController_Wiring.TypeName: string;
begin
  Result := 'TAdminCategorieController';
end;

function TAdminCategorieController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminCategorieController_Wiring.Lineage: string;
begin
  Result := ' tadmincategoriecontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminCategorieController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminCategorieController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminCategorieController_Create;
end;

function TAdminCategorieController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminCategorieController_Assign;
end;

function TAdminCategorieController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminCategorieController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminCategorieController;
end;

function TAdminController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminController.Create();
end;

procedure TAdminController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminController(Target).Utenti := TUtenteDao(Value);
    1: TAdminController(Target).Accesso := TAccesso(Value);
    2: TAdminController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminController(Target).Ordini := TOrdineDao(Value);
    7: TAdminController(Target).Fotografie := TFotoDao(Value);
    8: TAdminController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminController_Wiring = class(TPspWiring)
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

function TAdminController_Wiring.TypeName: string;
begin
  Result := 'TAdminController';
end;

function TAdminController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminController_Wiring.Lineage: string;
begin
  Result := ' tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminController_Create;
end;

function TAdminController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminController_Assign;
end;

function TAdminController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminController;
end;

function TAdminErroriController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminErroriController.Create();
end;

procedure TAdminErroriController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminErroriController(Target).Righe := TAppLogDao(Value);
    1: TAdminErroriController(Target).Utenti := TUtenteDao(Value);
    2: TAdminErroriController(Target).Accesso := TAccesso(Value);
    3: TAdminErroriController(Target).Categorie := TCategoriaDao(Value);
    4: TAdminErroriController(Target).Prodotti := TProdottoDao(Value);
    5: TAdminErroriController(Target).Carrelli := TCarrelloDao(Value);
    6: TAdminErroriController(Target).Spedizioni := TSpedizioneDao(Value);
    7: TAdminErroriController(Target).Ordini := TOrdineDao(Value);
    8: TAdminErroriController(Target).Fotografie := TFotoDao(Value);
    9: TAdminErroriController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminErroriController_Wiring = class(TPspWiring)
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

function TAdminErroriController_Wiring.TypeName: string;
begin
  Result := 'TAdminErroriController';
end;

function TAdminErroriController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminErroriController_Wiring.Lineage: string;
begin
  Result := ' tadminerroricontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminErroriController_Wiring.Properties: string;
begin
  Result := 'Righe=object:TAppLogDao' + #10 + 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminErroriController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminErroriController_Create;
end;

function TAdminErroriController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminErroriController_Assign;
end;

function TAdminErroriController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminErroriController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminErroriController;
end;

function TAdminGuard_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminGuard.Create();
end;

procedure TAdminGuard_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminGuard(Target).Utenti := TUtenteDao(Value);
    1: TAdminGuard(Target).Registro := TRegistroDao(Value);
    2: TAdminGuard(Target).Accesso := TAccesso(Value);
  end;
end;

type
  TAdminGuard_Wiring = class(TPspWiring)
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

function TAdminGuard_Wiring.TypeName: string;
begin
  Result := 'TAdminGuard';
end;

function TAdminGuard_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TAdminGuard_Wiring.Lineage: string;
begin
  Result := ' tadminguard tpspinterceptor ';
end;

function TAdminGuard_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Registro=object:TRegistroDao' + #10 + 'Accesso=object:TAccesso' + #10 + '';
end;

function TAdminGuard_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminGuard_Create;
end;

function TAdminGuard_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminGuard_Assign;
end;

function TAdminGuard_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminGuard_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TAdminGuard;
end;

function TAdminLavoriController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminLavoriController.Create();
end;

procedure TAdminLavoriController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminLavoriController(Target).Utenti := TUtenteDao(Value);
    1: TAdminLavoriController(Target).Accesso := TAccesso(Value);
    2: TAdminLavoriController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminLavoriController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminLavoriController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminLavoriController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminLavoriController(Target).Ordini := TOrdineDao(Value);
    7: TAdminLavoriController(Target).Fotografie := TFotoDao(Value);
    8: TAdminLavoriController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminLavoriController_Wiring = class(TPspWiring)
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

function TAdminLavoriController_Wiring.TypeName: string;
begin
  Result := 'TAdminLavoriController';
end;

function TAdminLavoriController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminLavoriController_Wiring.Lineage: string;
begin
  Result := ' tadminlavoricontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminLavoriController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminLavoriController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminLavoriController_Create;
end;

function TAdminLavoriController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminLavoriController_Assign;
end;

function TAdminLavoriController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminLavoriController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminLavoriController;
end;

function TAdminLoggerController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminLoggerController.Create();
end;

procedure TAdminLoggerController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminLoggerController(Target).Utenti := TUtenteDao(Value);
    1: TAdminLoggerController(Target).Accesso := TAccesso(Value);
    2: TAdminLoggerController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminLoggerController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminLoggerController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminLoggerController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminLoggerController(Target).Ordini := TOrdineDao(Value);
    7: TAdminLoggerController(Target).Fotografie := TFotoDao(Value);
    8: TAdminLoggerController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminLoggerController_Wiring = class(TPspWiring)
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

function TAdminLoggerController_Wiring.TypeName: string;
begin
  Result := 'TAdminLoggerController';
end;

function TAdminLoggerController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminLoggerController_Wiring.Lineage: string;
begin
  Result := ' tadminloggercontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminLoggerController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminLoggerController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminLoggerController_Create;
end;

function TAdminLoggerController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminLoggerController_Assign;
end;

function TAdminLoggerController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminLoggerController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminLoggerController;
end;

function TAdminOrdiniController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminOrdiniController.Create();
end;

procedure TAdminOrdiniController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminOrdiniController(Target).Utenti := TUtenteDao(Value);
    1: TAdminOrdiniController(Target).Accesso := TAccesso(Value);
    2: TAdminOrdiniController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminOrdiniController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminOrdiniController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminOrdiniController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminOrdiniController(Target).Ordini := TOrdineDao(Value);
    7: TAdminOrdiniController(Target).Fotografie := TFotoDao(Value);
    8: TAdminOrdiniController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminOrdiniController_Wiring = class(TPspWiring)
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

function TAdminOrdiniController_Wiring.TypeName: string;
begin
  Result := 'TAdminOrdiniController';
end;

function TAdminOrdiniController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminOrdiniController_Wiring.Lineage: string;
begin
  Result := ' tadminordinicontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminOrdiniController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminOrdiniController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminOrdiniController_Create;
end;

function TAdminOrdiniController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminOrdiniController_Assign;
end;

function TAdminOrdiniController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminOrdiniController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminOrdiniController;
end;

function TAdminProdottiController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminProdottiController.Create();
end;

procedure TAdminProdottiController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminProdottiController(Target).SchedeTecniche := TSchedaTecnicaDao(Value);
    1: TAdminProdottiController(Target).ProductService := TProductService(Value);
    2: TAdminProdottiController(Target).Utenti := TUtenteDao(Value);
    3: TAdminProdottiController(Target).Accesso := TAccesso(Value);
    4: TAdminProdottiController(Target).Categorie := TCategoriaDao(Value);
    5: TAdminProdottiController(Target).Prodotti := TProdottoDao(Value);
    6: TAdminProdottiController(Target).Carrelli := TCarrelloDao(Value);
    7: TAdminProdottiController(Target).Spedizioni := TSpedizioneDao(Value);
    8: TAdminProdottiController(Target).Ordini := TOrdineDao(Value);
    9: TAdminProdottiController(Target).Fotografie := TFotoDao(Value);
    10: TAdminProdottiController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminProdottiController_Wiring = class(TPspWiring)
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

function TAdminProdottiController_Wiring.TypeName: string;
begin
  Result := 'TAdminProdottiController';
end;

function TAdminProdottiController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminProdottiController_Wiring.Lineage: string;
begin
  Result := ' tadminprodotticontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminProdottiController_Wiring.Properties: string;
begin
  Result := 'SchedeTecniche=object:TSchedaTecnicaDao' + #10 + 'ProductService=object:TProductService' + #10 + 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminProdottiController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminProdottiController_Create;
end;

function TAdminProdottiController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminProdottiController_Assign;
end;

function TAdminProdottiController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminProdottiController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminProdottiController;
end;

function TAdminRecuperaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminRecuperaController.Create();
end;

procedure TAdminRecuperaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminRecuperaController(Target).Accesso := TAccesso(Value);
    1: TAdminRecuperaController(Target).Utenti := TUtenteDao(Value);
    2: TAdminRecuperaController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminRecuperaController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminRecuperaController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminRecuperaController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminRecuperaController(Target).Ordini := TOrdineDao(Value);
    7: TAdminRecuperaController(Target).Fotografie := TFotoDao(Value);
    8: TAdminRecuperaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminRecuperaController_Wiring = class(TPspWiring)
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

function TAdminRecuperaController_Wiring.TypeName: string;
begin
  Result := 'TAdminRecuperaController';
end;

function TAdminRecuperaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminRecuperaController_Wiring.Lineage: string;
begin
  Result := ' tadminrecuperacontroller tbottegacontroller tpspcontroller ';
end;

function TAdminRecuperaController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Utenti=object:TUtenteDao' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminRecuperaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminRecuperaController_Create;
end;

function TAdminRecuperaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminRecuperaController_Assign;
end;

function TAdminRecuperaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminRecuperaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminRecuperaController;
end;

function TAdminReimpostaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminReimpostaController.Create();
end;

procedure TAdminReimpostaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminReimpostaController(Target).Accesso := TAccesso(Value);
    1: TAdminReimpostaController(Target).Utenti := TUtenteDao(Value);
    2: TAdminReimpostaController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminReimpostaController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminReimpostaController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminReimpostaController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminReimpostaController(Target).Ordini := TOrdineDao(Value);
    7: TAdminReimpostaController(Target).Fotografie := TFotoDao(Value);
    8: TAdminReimpostaController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminReimpostaController_Wiring = class(TPspWiring)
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

function TAdminReimpostaController_Wiring.TypeName: string;
begin
  Result := 'TAdminReimpostaController';
end;

function TAdminReimpostaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminReimpostaController_Wiring.Lineage: string;
begin
  Result := ' tadminreimpostacontroller tbottegacontroller tpspcontroller ';
end;

function TAdminReimpostaController_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Utenti=object:TUtenteDao' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminReimpostaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminReimpostaController_Create;
end;

function TAdminReimpostaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminReimpostaController_Assign;
end;

function TAdminReimpostaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminReimpostaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminReimpostaController;
end;

function TAdminRegistroController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminRegistroController.Create();
end;

procedure TAdminRegistroController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminRegistroController(Target).Utenti := TUtenteDao(Value);
    1: TAdminRegistroController(Target).Accesso := TAccesso(Value);
    2: TAdminRegistroController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminRegistroController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminRegistroController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminRegistroController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminRegistroController(Target).Ordini := TOrdineDao(Value);
    7: TAdminRegistroController(Target).Fotografie := TFotoDao(Value);
    8: TAdminRegistroController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminRegistroController_Wiring = class(TPspWiring)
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

function TAdminRegistroController_Wiring.TypeName: string;
begin
  Result := 'TAdminRegistroController';
end;

function TAdminRegistroController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminRegistroController_Wiring.Lineage: string;
begin
  Result := ' tadminregistrocontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminRegistroController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminRegistroController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminRegistroController_Create;
end;

function TAdminRegistroController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminRegistroController_Assign;
end;

function TAdminRegistroController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminRegistroController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminRegistroController;
end;

function TAdminStatoController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminStatoController.Create();
end;

procedure TAdminStatoController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminStatoController(Target).Utenti := TUtenteDao(Value);
    1: TAdminStatoController(Target).Accesso := TAccesso(Value);
    2: TAdminStatoController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminStatoController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminStatoController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminStatoController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminStatoController(Target).Ordini := TOrdineDao(Value);
    7: TAdminStatoController(Target).Fotografie := TFotoDao(Value);
    8: TAdminStatoController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminStatoController_Wiring = class(TPspWiring)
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

function TAdminStatoController_Wiring.TypeName: string;
begin
  Result := 'TAdminStatoController';
end;

function TAdminStatoController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminStatoController_Wiring.Lineage: string;
begin
  Result := ' tadminstatocontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminStatoController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminStatoController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminStatoController_Create;
end;

function TAdminStatoController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminStatoController_Assign;
end;

function TAdminStatoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminStatoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminStatoController;
end;

function TAdminSummaryController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminSummaryController.Create();
end;

procedure TAdminSummaryController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminSummaryController(Target).SummaryService := TSummaryService(Value);
    1: TAdminSummaryController(Target).Utenti := TUtenteDao(Value);
    2: TAdminSummaryController(Target).Accesso := TAccesso(Value);
    3: TAdminSummaryController(Target).Categorie := TCategoriaDao(Value);
    4: TAdminSummaryController(Target).Prodotti := TProdottoDao(Value);
    5: TAdminSummaryController(Target).Carrelli := TCarrelloDao(Value);
    6: TAdminSummaryController(Target).Spedizioni := TSpedizioneDao(Value);
    7: TAdminSummaryController(Target).Ordini := TOrdineDao(Value);
    8: TAdminSummaryController(Target).Fotografie := TFotoDao(Value);
    9: TAdminSummaryController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminSummaryController_Wiring = class(TPspWiring)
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

function TAdminSummaryController_Wiring.TypeName: string;
begin
  Result := 'TAdminSummaryController';
end;

function TAdminSummaryController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminSummaryController_Wiring.Lineage: string;
begin
  Result := ' tadminsummarycontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminSummaryController_Wiring.Properties: string;
begin
  Result := 'SummaryService=object:TSummaryService' + #10 + 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminSummaryController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminSummaryController_Create;
end;

function TAdminSummaryController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminSummaryController_Assign;
end;

function TAdminSummaryController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminSummaryController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminSummaryController;
end;

function TAdminUtentiController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminUtentiController.Create();
end;

procedure TAdminUtentiController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminUtentiController(Target).Utenti := TUtenteDao(Value);
    1: TAdminUtentiController(Target).Accesso := TAccesso(Value);
    2: TAdminUtentiController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminUtentiController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminUtentiController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminUtentiController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminUtentiController(Target).Ordini := TOrdineDao(Value);
    7: TAdminUtentiController(Target).Fotografie := TFotoDao(Value);
    8: TAdminUtentiController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminUtentiController_Wiring = class(TPspWiring)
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

function TAdminUtentiController_Wiring.TypeName: string;
begin
  Result := 'TAdminUtentiController';
end;

function TAdminUtentiController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminUtentiController_Wiring.Lineage: string;
begin
  Result := ' tadminutenticontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminUtentiController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminUtentiController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminUtentiController_Create;
end;

function TAdminUtentiController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminUtentiController_Assign;
end;

function TAdminUtentiController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminUtentiController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminUtentiController;
end;

function TAdminProfiloController_Create(Session: TPspDbSession): TObject;
begin
  Result := TAdminProfiloController.Create();
end;

procedure TAdminProfiloController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAdminProfiloController(Target).Utenti := TUtenteDao(Value);
    1: TAdminProfiloController(Target).Accesso := TAccesso(Value);
    2: TAdminProfiloController(Target).Categorie := TCategoriaDao(Value);
    3: TAdminProfiloController(Target).Prodotti := TProdottoDao(Value);
    4: TAdminProfiloController(Target).Carrelli := TCarrelloDao(Value);
    5: TAdminProfiloController(Target).Spedizioni := TSpedizioneDao(Value);
    6: TAdminProfiloController(Target).Ordini := TOrdineDao(Value);
    7: TAdminProfiloController(Target).Fotografie := TFotoDao(Value);
    8: TAdminProfiloController(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAdminProfiloController_Wiring = class(TPspWiring)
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

function TAdminProfiloController_Wiring.TypeName: string;
begin
  Result := 'TAdminProfiloController';
end;

function TAdminProfiloController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TAdminProfiloController_Wiring.Lineage: string;
begin
  Result := ' tadminprofilocontroller tadmincontroller tbottegacontroller tpspcontroller ';
end;

function TAdminProfiloController_Wiring.Properties: string;
begin
  Result := 'Utenti=object:TUtenteDao' + #10 + 'Accesso=object:TAccesso' + #10 + 'Categorie=object:TCategoriaDao' + #10 + 'Prodotti=object:TProdottoDao' + #10 + 'Carrelli=object:TCarrelloDao' + #10 + 'Spedizioni=object:TSpedizioneDao' + #10 + 'Ordini=object:TOrdineDao' + #10 + 'Fotografie=object:TFotoDao' + #10 + 'Registro=object:TRegistroDao' + #10 + '';
end;

function TAdminProfiloController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAdminProfiloController_Create;
end;

function TAdminProfiloController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAdminProfiloController_Assign;
end;

function TAdminProfiloController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminProfiloController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminProfiloController;
end;

function TAuditCleanupJob_Create(Session: TPspDbSession): TObject;
begin
  Result := TAuditCleanupJob.Create();
end;

procedure TAuditCleanupJob_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TAuditCleanupJob(Target).Registro := TRegistroDao(Value);
  end;
end;

type
  TAuditCleanupJob_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TAuditCleanupJob_Wiring.TypeName: string;
begin
  Result := 'TAuditCleanupJob';
end;

function TAuditCleanupJob_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TAuditCleanupJob_Wiring.Lineage: string;
begin
  Result := ' tauditcleanupjob tpspjob ';
end;

function TAuditCleanupJob_Wiring.Properties: string;
begin
  Result := 'Registro=object:TRegistroDao' + #10 + 'Keep=integer' + #10 + '';
end;

function TAuditCleanupJob_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TAuditCleanupJob_Create;
end;

function TAuditCleanupJob_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TAuditCleanupJob_Assign;
end;

function TAuditCleanupJob_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'keep': TAuditCleanupJob(Target).Keep := Int(PspWiringInteger(Text));
  else
    Result := False;
  end;
end;

function TLogCleanupJob_Create(Session: TPspDbSession): TObject;
begin
  Result := TLogCleanupJob.Create();
end;

procedure TLogCleanupJob_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TLogCleanupJob(Target).AppLogs := TAppLogDao(Value);
  end;
end;

type
  TLogCleanupJob_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TLogCleanupJob_Wiring.TypeName: string;
begin
  Result := 'TLogCleanupJob';
end;

function TLogCleanupJob_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TLogCleanupJob_Wiring.Lineage: string;
begin
  Result := ' tlogcleanupjob tpspjob ';
end;

function TLogCleanupJob_Wiring.Properties: string;
begin
  Result := 'AppLogs=object:TAppLogDao' + #10 + 'Keep=integer' + #10 + '';
end;

function TLogCleanupJob_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TLogCleanupJob_Create;
end;

function TLogCleanupJob_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TLogCleanupJob_Assign;
end;

function TLogCleanupJob_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'keep': TLogCleanupJob(Target).Keep := Int(PspWiringInteger(Text));
  else
    Result := False;
  end;
end;

type
  TProductService_Transactional = class(TProductService)
  public
    function CreateProduct(Draft: TProductDraft): Int; override;
    procedure SaveProduct(ProductId: Int; Draft: TProductDraft); override;
  end;

function TProductService_Transactional.CreateProduct(Draft: TProductDraft): Int;
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), '', 'TProductService.CreateProduct', 'db=bottega');
    Result := inherited CreateProduct(Draft);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

procedure TProductService_Transactional.SaveProduct(ProductId: Int; Draft: TProductDraft);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), '', 'TProductService.SaveProduct', 'db=bottega');
    inherited SaveProduct(ProductId, Draft);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TProductService_Create(Session: TPspDbSession): TObject;
begin
  Result := TProductService_Transactional.Create();
end;

procedure TProductService_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TProductService(Target).Products := TProdottoDao(Value);
    1: TProductService(Target).Sheets := TSchedaTecnicaDao(Value);
  end;
end;

type
  TProductService_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TProductService_Wiring.TypeName: string;
begin
  Result := 'TProductService';
end;

function TProductService_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TProductService_Wiring.Lineage: string;
begin
  Result := ' tproductservice tpspservice ';
end;

function TProductService_Wiring.Properties: string;
begin
  Result := 'Products=object:TProdottoDao' + #10 + 'Sheets=object:TSchedaTecnicaDao' + #10 + '';
end;

function TProductService_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TProductService_Create;
end;

function TProductService_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TProductService_Assign;
end;

function TProductService_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TSummaryService_Transactional = class(TSummaryService)
  public
    procedure ReadSales(Summary: TSalesSummary); override;
  end;

procedure TSummaryService_Transactional.ReadSales(Summary: TSalesSummary);
var
  Scope_: TPspTransactionScope;
begin
  Scope_ := nil;
  try
    Scope_ := PspTransactionEnter(Self.Db(), '', 'TSummaryService.ReadSales', 'read-only, db=bottega');
    inherited ReadSales(Summary);
    PspTransactionLeave(Scope_);
  except
    on Error_: Exception do
    begin
      PspTransactionFail(Scope_, Error_);
      raise;
    end;
  end;
end;

function TSummaryService_Create(Session: TPspDbSession): TObject;
begin
  Result := TSummaryService_Transactional.Create();
end;

procedure TSummaryService_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TSummaryService_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TSummaryService_Wiring.TypeName: string;
begin
  Result := 'TSummaryService';
end;

function TSummaryService_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TSummaryService_Wiring.Lineage: string;
begin
  Result := ' tsummaryservice tpspservice ';
end;

function TSummaryService_Wiring.Properties: string;
begin
  Result := '';
end;

function TSummaryService_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TSummaryService_Create;
end;

function TSummaryService_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TSummaryService_Assign;
end;

function TSummaryService_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TTokenCleanupJob_Create(Session: TPspDbSession): TObject;
begin
  Result := TTokenCleanupJob.Create();
end;

procedure TTokenCleanupJob_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TTokenCleanupJob(Target).Accesso := TAccesso(Value);
  end;
end;

type
  TTokenCleanupJob_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TTokenCleanupJob_Wiring.TypeName: string;
begin
  Result := 'TTokenCleanupJob';
end;

function TTokenCleanupJob_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TTokenCleanupJob_Wiring.Lineage: string;
begin
  Result := ' ttokencleanupjob tpspjob ';
end;

function TTokenCleanupJob_Wiring.Properties: string;
begin
  Result := 'Accesso=object:TAccesso' + #10 + 'Days=integer' + #10 + '';
end;

function TTokenCleanupJob_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TTokenCleanupJob_Create;
end;

function TTokenCleanupJob_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TTokenCleanupJob_Assign;
end;

function TTokenCleanupJob_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'days': TTokenCleanupJob(Target).Days := Int(PspWiringInteger(Text));
  else
    Result := False;
  end;
end;

function TUploadFolderCheck_Create(Session: TPspDbSession): TObject;
begin
  Result := TUploadFolderCheck.Create();
end;

procedure TUploadFolderCheck_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TUploadFolderCheck_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TUploadFolderCheck_Wiring.TypeName: string;
begin
  Result := 'TUploadFolderCheck';
end;

function TUploadFolderCheck_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TUploadFolderCheck_Wiring.Lineage: string;
begin
  Result := ' tuploadfoldercheck tpsphealthcheck ';
end;

function TUploadFolderCheck_Wiring.Properties: string;
begin
  Result := '';
end;

function TUploadFolderCheck_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TUploadFolderCheck_Create;
end;

function TUploadFolderCheck_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TUploadFolderCheck_Assign;
end;

function TUploadFolderCheck_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

initialization
  PspBeans().Provide(TAppLog_Class.Create());
  PspBeans().Provide(TCarrello_Class.Create());
  PspBeans().Provide(TCategoria_Class.Create());
  PspBeans().Provide(TElenco_Class.Create());
  PspBeans().Provide(THome_Class.Create());
  PspBeans().Provide(TOpzioni_Class.Create());
  PspBeans().Provide(TRigaOrdine_Class.Create());
  PspBeans().Provide(TOrdine_Class.Create());
  PspBeans().Provide(TRicevuta_Class.Create());
  PspBeans().Provide(TPaese_Class.Create());
  PspBeans().Provide(TProdotto_Class.Create());
  PspBeans().Provide(TProdottoInVendita_Class.Create());
  PspBeans().Provide(TRiga_Class.Create());
  PspBeans().Provide(TStatusTotal_Class.Create());
  PspBeans().Provide(TCategoryTotal_Class.Create());
  PspBeans().Provide(TUnsoldProduct_Class.Create());
  PspBeans().Provide(TSalesSummary_Class.Create());
  PspBeans().Provide(TScheda_Class.Create());
  PspBeans().Provide(TCaratteristica_Class.Create());
  PspBeans().Provide(TEtichetta_Class.Create());
  PspBeans().Provide(TSchedaTecnica_Class.Create());
  PspBeans().Provide(TSito_Class.Create());
  PspBeans().Provide(TTariffa_Class.Create());
  PspBeans().Provide(TUtente_Class.Create());
  PspBeans().Provide(TProdottoDati_Class.Create());
  PspBeans().Provide(TDatiProdotto_Class.Create());
  PspBeans().Provide(TDatiUtente_Class.Create());
  PspBeans().ProvideActions(TApiProdottiController_Actions.Create());
  PspBeans().ProvideActions(TProdottoController_Actions.Create());
  PspBeans().ProvideActions(TAdminCategorieController_Actions.Create());
  PspBeans().ProvideActions(TAdminLavoriController_Actions.Create());
  PspBeans().ProvideActions(TAdminLoggerController_Actions.Create());
  PspBeans().ProvideActions(TAdminOrdiniController_Actions.Create());
  PspBeans().ProvideActions(TAdminProdottiController_Actions.Create());
  PspBeans().ProvideActions(TAdminUtentiController_Actions.Create());
  PspBeans().ProvideActions(TAdminProfiloController_Actions.Create());
  PspBeans().ProvideWiring(TAppLogDao_Wiring.Create());
  PspBeans().ProvideWiring(TBaseDao_Wiring.Create());
  PspBeans().ProvideWiring(TCarrelloDao_Wiring.Create());
  PspBeans().ProvideWiring(TCategoriaDao_Wiring.Create());
  PspBeans().ProvideWiring(TFotoDao_Wiring.Create());
  PspBeans().ProvideWiring(TOrdineDao_Wiring.Create());
  PspBeans().ProvideWiring(TProdottoDao_Wiring.Create());
  PspBeans().ProvideWiring(TRegistroDao_Wiring.Create());
  PspBeans().ProvideWiring(TEtichettaDao_Wiring.Create());
  PspBeans().ProvideWiring(TSchedaTecnicaDao_Wiring.Create());
  PspBeans().ProvideWiring(TSpedizioneDao_Wiring.Create());
  PspBeans().ProvideWiring(TUtenteDao_Wiring.Create());
  PspBeans().ProvideWiring(TApiProdottiController_Wiring.Create());
  PspBeans().ProvideWiring(TBottegaController_Wiring.Create());
  PspBeans().ProvideWiring(TCarrelloApiController_Wiring.Create());
  PspBeans().ProvideWiring(TCarrelloController_Wiring.Create());
  PspBeans().ProvideWiring(TCategoriaController_Wiring.Create());
  PspBeans().ProvideWiring(TCheckoutController_Wiring.Create());
  PspBeans().ProvideWiring(TConfermaController_Wiring.Create());
  PspBeans().ProvideWiring(TEtichettaController_Wiring.Create());
  PspBeans().ProvideWiring(TFotoController_Wiring.Create());
  PspBeans().ProvideWiring(TGestoreErrori_Wiring.Create());
  PspBeans().ProvideWiring(TGrazieController_Wiring.Create());
  PspBeans().ProvideWiring(THomeController_Wiring.Create());
  PspBeans().ProvideWiring(TListinoController_Wiring.Create());
  PspBeans().ProvideWiring(TProdottoController_Wiring.Create());
  PspBeans().ProvideWiring(TSitemapController_Wiring.Create());
  PspBeans().ProvideWiring(TRobotsController_Wiring.Create());
  PspBeans().ProvideWiring(TTestataInterceptor_Wiring.Create());
  PspBeans().ProvideWiring(TAccesso_Wiring.Create());
  PspBeans().ProvideWiring(TAdminEntraController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminCodiceController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminAttivaController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminFornitoreController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminRitornoController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminCasaController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminEsciController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminCategorieController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminErroriController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminGuard_Wiring.Create());
  PspBeans().ProvideWiring(TAdminLavoriController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminLoggerController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminOrdiniController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminProdottiController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminRecuperaController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminReimpostaController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminRegistroController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminStatoController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminSummaryController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminUtentiController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminProfiloController_Wiring.Create());
  PspBeans().ProvideWiring(TAuditCleanupJob_Wiring.Create());
  PspBeans().ProvideWiring(TLogCleanupJob_Wiring.Create());
  PspBeans().ProvideWiring(TProductService_Wiring.Create());
  PspBeans().ProvideWiring(TSummaryService_Wiring.Create());
  PspBeans().ProvideWiring(TTokenCleanupJob_Wiring.Create());
  PspBeans().ProvideWiring(TUploadFolderCheck_Wiring.Create());

end.
