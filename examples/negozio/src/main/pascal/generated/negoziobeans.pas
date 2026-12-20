{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit negoziobeans;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, carrello;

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
  Result := Pos(' ' + Member + ' ', ' importo articolo quanti prezzo ') >= 0;
end;

function TRiga_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TRiga;
begin
  Result := PspNone();
  Target := TRiga(Bean);
  case Member of
    'importo':
      begin
        PspBeanReadOnly(IsAssignment, 'TRiga.Importo');
        PspBeanNeedCount(Args, 0, 'TRiga.Importo');
        Result := PspFloat(Target.Importo());
      end;
    'articolo':
      begin
        PspBeanReadOnly(IsAssignment, 'TRiga.Articolo');
        PspBeanNeedCount(Args, 0, 'TRiga.Articolo');
        Result := PspText(Target.Articolo);
      end;
    'quanti':
      begin
        PspBeanReadOnly(IsAssignment, 'TRiga.Quanti');
        PspBeanNeedCount(Args, 0, 'TRiga.Quanti');
        Result := PspInteger(Int64(Target.Quanti));
      end;
    'prezzo':
      begin
        PspBeanReadOnly(IsAssignment, 'TRiga.Prezzo');
        PspBeanNeedCount(Args, 0, 'TRiga.Prezzo');
        Result := PspFloat(Target.Prezzo);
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
    + 'function Importo: Float64;' + #10
    + 'property Articolo: string read;' + #10
    + 'property Quanti: Int read;' + #10
    + 'property Prezzo: Float64 read;' + #10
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
  Result := Pos(' ' + Member + ' ', ' aggiungi svuota conta riga aggiungidalmodulo pezzi ') >= 0;
end;

function TCarrello_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TCarrello;
begin
  Result := PspNone();
  Target := TCarrello(Bean);
  case Member of
    'aggiungi':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Aggiungi');
        PspBeanNeedCount(Args, 2, 'TCarrello.Aggiungi');
        Target.Aggiungi(PspBeanText(Args, 0, 'TCarrello.Aggiungi'), Int(PspBeanInteger(Args, 1, 'TCarrello.Aggiungi')));
      end;
    'svuota':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Svuota');
        PspBeanNeedCount(Args, 0, 'TCarrello.Svuota');
        Target.Svuota();
      end;
    'conta':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Conta');
        PspBeanNeedCount(Args, 0, 'TCarrello.Conta');
        Result := PspInteger(Int64(Target.Conta()));
      end;
    'riga':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Riga');
        PspBeanNeedCount(Args, 1, 'TCarrello.Riga');
        Result := PspBeanResult(Bean, Target.Riga(Int(PspBeanInteger(Args, 0, 'TCarrello.Riga'))), 'TRiga');
      end;
    'aggiungidalmodulo':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.AggiungiDalModulo');
        PspBeanNeedCount(Args, 0, 'TCarrello.AggiungiDalModulo');
        Result := PspBoolean(Target.AggiungiDalModulo());
      end;
    'pezzi':
      begin
        PspBeanReadOnly(IsAssignment, 'TCarrello.Pezzi');
        PspBeanNeedCount(Args, 0, 'TCarrello.Pezzi');
        Result := PspInteger(Int64(Target.Pezzi));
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
    + 'procedure Aggiungi(Articolo: string; Quanti: Int);' + #10
    + 'procedure Svuota;' + #10
    + 'function Conta: Int;' + #10
    + 'function Riga(Numero: Int): TRiga;' + #10
    + 'function AggiungiDalModulo: Boolean;' + #10
    + 'property Pezzi: Int read;' + #10
    ;
end;

type
  TListino_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TListino_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TListino_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' prezzo esiste imposta valuta ') >= 0;
end;

function TListino_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TListino;
begin
  Result := PspNone();
  Target := TListino(Bean);
  case Member of
    'prezzo':
      begin
        PspBeanReadOnly(IsAssignment, 'TListino.Prezzo');
        PspBeanNeedCount(Args, 1, 'TListino.Prezzo');
        Result := PspFloat(Target.Prezzo(PspBeanText(Args, 0, 'TListino.Prezzo')));
      end;
    'esiste':
      begin
        PspBeanReadOnly(IsAssignment, 'TListino.Esiste');
        PspBeanNeedCount(Args, 1, 'TListino.Esiste');
        Result := PspBoolean(Target.Esiste(PspBeanText(Args, 0, 'TListino.Esiste')));
      end;
    'imposta':
      begin
        PspBeanReadOnly(IsAssignment, 'TListino.Imposta');
        PspBeanNeedCount(Args, 2, 'TListino.Imposta');
        Target.Imposta(PspBeanText(Args, 0, 'TListino.Imposta'), PspBeanFloat(Args, 1, 'TListino.Imposta'));
      end;
    'valuta':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TListino.Valuta');
        Target.Valuta := PspBeanText(Args, 0, 'TListino.Valuta');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TListino.Valuta');
        Result := PspText(Target.Valuta);
      end;
  else
    PspBeanNoMember('TListino', Member);
  end;
end;

function TListino_Class.TypeName: string;
begin
  Result := 'TListino';
end;

function TListino_Class.NewBean: TPspBean;
begin
  Result := TListino.Create();
end;

function TListino_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TListino_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TListino';
end;

function TListino_Class.Declarations: string;
begin
  Result := ''
    + 'function Prezzo(Articolo: string): Float64;' + #10
    + 'function Esiste(Articolo: string): Boolean;' + #10
    + 'procedure Imposta(Articolo: string; Valore: Float64);' + #10
    + 'property Valuta: string read write;' + #10
    ;
end;

initialization
  PspBeans().Provide(TRiga_Class.Create());
  PspBeans().Provide(TCarrello_Class.Create());
  PspBeans().Provide(TListino_Class.Create());

end.
