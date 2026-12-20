{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit scheletrobeans;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, notamodel, paginamodel;

type
  TNota_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TNota_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TNota_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id titolo testo creata ') >= 0;
end;

function TNota_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TNota;
begin
  Result := PspNone();
  Target := TNota(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TNota.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TNota.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'testo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Testo');
        Target.Testo := PspBeanText(Args, 0, 'TNota.Testo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Testo');
        Result := PspText(Target.Testo);
      end;
    'creata':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Creata');
        Target.Creata := PspToDateTime(Args[0], 'TNota.Creata');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Creata');
        Result := PspFromDateTime(Target.Creata);
      end;
  else
    PspBeanNoMember('TNota', Member);
  end;
end;

function TNota_Class.TypeName: string;
begin
  Result := 'TNota';
end;

function TNota_Class.NewBean: TPspBean;
begin
  Result := TNota.Create();
end;

function TNota_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TNota_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TNota';
end;

function TNota_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Testo: string read write;' + #10
    + 'property Creata: TDateTime read write;' + #10
    ;
end;

type
  TPagina_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TPagina_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TPagina_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nota conta titolo avviso token ') >= 0;
end;

function TPagina_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TPagina;
begin
  Result := PspNone();
  Target := TPagina(Bean);
  case Member of
    'nota':
      begin
        PspBeanReadOnly(IsAssignment, 'TPagina.Nota');
        PspBeanNeedCount(Args, 1, 'TPagina.Nota');
        Result := PspBeanResult(Bean, Target.Nota(Int(PspBeanInteger(Args, 0, 'TPagina.Nota'))), 'TNota');
      end;
    'conta':
      begin
        PspBeanReadOnly(IsAssignment, 'TPagina.Conta');
        PspBeanNeedCount(Args, 0, 'TPagina.Conta');
        Result := PspInteger(Int64(Target.Conta));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPagina.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TPagina.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPagina.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'avviso':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPagina.Avviso');
        Target.Avviso := PspBeanText(Args, 0, 'TPagina.Avviso');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPagina.Avviso');
        Result := PspText(Target.Avviso);
      end;
    'token':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPagina.Token');
        Target.Token := PspBeanText(Args, 0, 'TPagina.Token');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPagina.Token');
        Result := PspText(Target.Token);
      end;
  else
    PspBeanNoMember('TPagina', Member);
  end;
end;

function TPagina_Class.TypeName: string;
begin
  Result := 'TPagina';
end;

function TPagina_Class.NewBean: TPspBean;
begin
  Result := TPagina.Create();
end;

function TPagina_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TPagina_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TPagina';
end;

function TPagina_Class.Declarations: string;
begin
  Result := ''
    + 'function Nota(Indice: Int): TNota;' + #10
    + 'property Conta: Int read;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Avviso: string read write;' + #10
    + 'property Token: string read write;' + #10
    ;
end;

initialization
  PspBeans().Provide(TNota_Class.Create());
  PspBeans().Provide(TPagina_Class.Create());

end.
