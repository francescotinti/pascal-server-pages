{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit bottegabeans;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, carrellomodel, categoriamodel, elencomodel, homemodel, opzionimodel, ordinemodel, prodottomodel, rigamodel, schedamodel, sitomodel, utentemodel, basecontroller, carrelloapicontroller, carrellocontroller, categoriacontroller, checkoutcontroller, confermacontroller, fotocontroller, gestoreerrori, graziecontroller, homecontroller, listinocontroller, prodottocontroller, sitemapcontroller, testatainterceptor, adminaccesscontroller, admincategoriecontroller, admincontroller, adminguard, adminordinicontroller, adminprodotticontroller, adminrecuperocontroller, adminregistrocontroller, adminutenticontroller;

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
  end;

function TCategoria_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id slug nome descrizione ') >= 0;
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
    + 'property Slug: string read write;' + #10
    + 'property Nome: string read write;' + #10
    + 'property Descrizione: string read write;' + #10
    ;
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
  end;

function TOrdine_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' riganome rigaquanti rigaimporto righe codice stato creato destinatario recapito email spedizione pagamento spedizionecent supplementocent mercecent totalecent ') >= 0;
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
        Target.Stato := PspBeanText(Args, 0, 'TOrdine.Stato');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Stato');
        Result := PspText(Target.Stato);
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
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Destinatario');
        Target.Destinatario := PspBeanText(Args, 0, 'TOrdine.Destinatario');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TOrdine.Destinatario');
        Result := PspText(Target.Destinatario);
      end;
    'recapito':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TOrdine.Recapito');
        Target.Recapito := PspBeanText(Args, 0, 'TOrdine.Recapito');
      end
      else
      begin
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
    + 'property Codice: string read write;' + #10
    + 'property Stato: string read write;' + #10
    + 'property Creato: TDateTime read write;' + #10
    + 'property Destinatario: string read write;' + #10
    + 'property Recapito: string read write;' + #10
    + 'property Email: string read write;' + #10
    + 'property Spedizione: string read write;' + #10
    + 'property Pagamento: string read write;' + #10
    + 'property SpedizioneCent: Int read write;' + #10
    + 'property SupplementoCent: Int read write;' + #10
    + 'property MerceCent: Int read write;' + #10
    + 'property TotaleCent: Int read write;' + #10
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
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.OffertaFinoAl');
        Target.OffertaFinoAl := PspBeanText(Args, 0, 'TProdotto.OffertaFinoAl');
      end
      else
      begin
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
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Indirizzo');
        Target.Indirizzo := PspBeanText(Args, 0, 'TProdotto.Indirizzo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Indirizzo');
        Result := PspText(Target.Indirizzo);
      end;
    'categoria':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.Categoria');
        Target.Categoria := PspBeanText(Args, 0, 'TProdotto.Categoria');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TProdotto.Categoria');
        Result := PspText(Target.Categoria);
      end;
    'categoriaslug':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TProdotto.CategoriaSlug');
        Target.CategoriaSlug := PspBeanText(Args, 0, 'TProdotto.CategoriaSlug');
      end
      else
      begin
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
    + 'property OffertaFinoAl: string read write;' + #10
    + 'property Giacenza: Int read write;' + #10
    + 'property PesoG: Int read write;' + #10
    + 'property Venduti: Int read write;' + #10
    + 'property Indirizzo: string read write;' + #10
    + 'property Categoria: string read write;' + #10
    + 'property CategoriaSlug: string read write;' + #10
    + 'property CategoriaId: Int read write;' + #10
    + 'property Colore: string read write;' + #10
    + 'property InVendita: Boolean read write;' + #10
    ;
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
  Result := Pos(' ' + Member + ' ', ' prodotto datonome datovalore dati foto quantefoto ') >= 0;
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
    ;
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
  Result := Pos(' ' + Member + ' ', ' categoria categorie titolo canonico token avviso carrellopezzi ') >= 0;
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
    + 'property CarrelloPezzi: Int read write;' + #10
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
  Result := Pos(' ' + Member + ' ', ' nome descrizione categoria prezzo giacenza peso colore in_vendita ') >= 0;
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
  Result := Pos(' ' + Member + ' ', ' nome ruolo email attivo parola ') >= 0;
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
    ;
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
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' vedi cambia ') >= 0);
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
  else
    PspBeanNoMember('TAdminProfiloController', Action);
  end;
end;

type
  TBottegaController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TBottegaController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TBottegaController.Create();
end;

function TBottegaController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TBottegaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TBottegaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TBottegaController;
end;

type
  TCarrelloApiController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TCarrelloApiController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCarrelloApiController.Create();
end;

function TCarrelloApiController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCarrelloApiController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCarrelloApiController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCarrelloApiController;
end;

type
  TCarrelloController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TCarrelloController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCarrelloController.Create();
end;

function TCarrelloController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCarrelloController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCarrelloController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCarrelloController;
end;

type
  TCategoriaController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TCategoriaController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCategoriaController.Create();
end;

function TCategoriaController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCategoriaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCategoriaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCategoriaController;
end;

type
  TCheckoutController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TCheckoutController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCheckoutController.Create();
end;

function TCheckoutController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCheckoutController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCheckoutController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCheckoutController;
end;

type
  TConfermaController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TConfermaController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TConfermaController.Create();
end;

function TConfermaController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TConfermaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TConfermaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TConfermaController;
end;

type
  TFotoController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TFotoController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TFotoController.Create();
end;

function TFotoController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TFotoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TFotoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TFotoController;
end;

type
  TGestoreErrori_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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

function TGestoreErrori_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TGestoreErrori.Create();
end;

function TGestoreErrori_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TGestoreErrori_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGestoreErrori_Wiring.ErrorHandlerClass: TPspErrorHandlerClass;
begin
  Result := TGestoreErrori;
end;

type
  TGrazieController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TGrazieController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TGrazieController.Create();
end;

function TGrazieController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TGrazieController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGrazieController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TGrazieController;
end;

type
  THomeController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function THomeController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := THomeController.Create();
end;

function THomeController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function THomeController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function THomeController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := THomeController;
end;

type
  TListinoController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TListinoController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TListinoController.Create();
end;

function TListinoController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TListinoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TListinoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TListinoController;
end;

type
  TProdottoController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TProdottoController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TProdottoController.Create();
end;

function TProdottoController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TProdottoController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TProdottoController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TProdottoController;
end;

type
  TSitemapController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TSitemapController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TSitemapController.Create();
end;

function TSitemapController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TSitemapController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TSitemapController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TSitemapController;
end;

type
  TRobotsController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TRobotsController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TRobotsController.Create();
end;

function TRobotsController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TRobotsController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TRobotsController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TRobotsController;
end;

type
  TTestataInterceptor_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TTestataInterceptor_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TTestataInterceptor.Create();
end;

function TTestataInterceptor_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TTestataInterceptor_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TTestataInterceptor_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TTestataInterceptor;
end;

type
  TAdminEntraController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminEntraController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminEntraController.Create();
end;

function TAdminEntraController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminEntraController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminEntraController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminEntraController;
end;

type
  TAdminEsciController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminEsciController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminEsciController.Create();
end;

function TAdminEsciController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminEsciController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminEsciController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminEsciController;
end;

type
  TAdminCategorieController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminCategorieController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminCategorieController.Create();
end;

function TAdminCategorieController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminCategorieController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminCategorieController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminCategorieController;
end;

type
  TAdminController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminController.Create();
end;

function TAdminController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminController;
end;

type
  TAdminGuard_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminGuard_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminGuard.Create();
end;

function TAdminGuard_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminGuard_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminGuard_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TAdminGuard;
end;

type
  TAdminOrdiniController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminOrdiniController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminOrdiniController.Create();
end;

function TAdminOrdiniController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminOrdiniController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminOrdiniController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminOrdiniController;
end;

type
  TAdminProdottiController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminProdottiController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminProdottiController.Create();
end;

function TAdminProdottiController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminProdottiController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminProdottiController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminProdottiController;
end;

type
  TAdminRecuperaController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminRecuperaController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminRecuperaController.Create();
end;

function TAdminRecuperaController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminRecuperaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminRecuperaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminRecuperaController;
end;

type
  TAdminReimpostaController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminReimpostaController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminReimpostaController.Create();
end;

function TAdminReimpostaController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminReimpostaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminReimpostaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminReimpostaController;
end;

type
  TAdminRegistroController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminRegistroController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminRegistroController.Create();
end;

function TAdminRegistroController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminRegistroController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminRegistroController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminRegistroController;
end;

type
  TAdminUtentiController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminUtentiController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminUtentiController.Create();
end;

function TAdminUtentiController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminUtentiController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminUtentiController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminUtentiController;
end;

type
  TAdminProfiloController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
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
  Result := '';
end;

function TAdminProfiloController_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TAdminProfiloController.Create();
end;

function TAdminProfiloController_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TAdminProfiloController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TAdminProfiloController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TAdminProfiloController;
end;

initialization
  PspBeans().Provide(TCarrello_Class.Create());
  PspBeans().Provide(TCategoria_Class.Create());
  PspBeans().Provide(TElenco_Class.Create());
  PspBeans().Provide(THome_Class.Create());
  PspBeans().Provide(TOpzioni_Class.Create());
  PspBeans().Provide(TOrdine_Class.Create());
  PspBeans().Provide(TProdotto_Class.Create());
  PspBeans().Provide(TRiga_Class.Create());
  PspBeans().Provide(TScheda_Class.Create());
  PspBeans().Provide(TSito_Class.Create());
  PspBeans().Provide(TUtente_Class.Create());
  PspBeans().Provide(TDatiProdotto_Class.Create());
  PspBeans().Provide(TDatiUtente_Class.Create());
  PspBeans().ProvideActions(TProdottoController_Actions.Create());
  PspBeans().ProvideActions(TAdminCategorieController_Actions.Create());
  PspBeans().ProvideActions(TAdminOrdiniController_Actions.Create());
  PspBeans().ProvideActions(TAdminProdottiController_Actions.Create());
  PspBeans().ProvideActions(TAdminUtentiController_Actions.Create());
  PspBeans().ProvideActions(TAdminProfiloController_Actions.Create());
  PspBeans().ProvideWiring(TBottegaController_Wiring.Create());
  PspBeans().ProvideWiring(TCarrelloApiController_Wiring.Create());
  PspBeans().ProvideWiring(TCarrelloController_Wiring.Create());
  PspBeans().ProvideWiring(TCategoriaController_Wiring.Create());
  PspBeans().ProvideWiring(TCheckoutController_Wiring.Create());
  PspBeans().ProvideWiring(TConfermaController_Wiring.Create());
  PspBeans().ProvideWiring(TFotoController_Wiring.Create());
  PspBeans().ProvideWiring(TGestoreErrori_Wiring.Create());
  PspBeans().ProvideWiring(TGrazieController_Wiring.Create());
  PspBeans().ProvideWiring(THomeController_Wiring.Create());
  PspBeans().ProvideWiring(TListinoController_Wiring.Create());
  PspBeans().ProvideWiring(TProdottoController_Wiring.Create());
  PspBeans().ProvideWiring(TSitemapController_Wiring.Create());
  PspBeans().ProvideWiring(TRobotsController_Wiring.Create());
  PspBeans().ProvideWiring(TTestataInterceptor_Wiring.Create());
  PspBeans().ProvideWiring(TAdminEntraController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminEsciController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminCategorieController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminGuard_Wiring.Create());
  PspBeans().ProvideWiring(TAdminOrdiniController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminProdottiController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminRecuperaController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminReimpostaController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminRegistroController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminUtentiController_Wiring.Create());
  PspBeans().ProvideWiring(TAdminProfiloController_Wiring.Create());

end.
