{ Il file del sito: un XML, fuori dal codice, che dice quali oggetti vedono le viste, quali DAO e
  servizi esistono e chi li riceve, quale controller risponde a quale indirizzo. È ciò che
  altrimenti si scrive in Pascal con PspBeans().Add, AddController, AddAction e gli altri, e in
  più collega gli oggetti fra loro (l'iniezione delle dipendenze: l'applicationContext.xml di
  Spring). Le classi restano compilate nel programma: il file le nomina, e il generatore
  (pspbeans) ha scritto come crearle e riempirle per nome.

      <beans default-autowire="byType">
        <class name="TProdotto"/>                      una classe che le viste incontrano
        <object name="Sito" class="TSito"/>            una variabile delle viste
        <bean id="categorie" class="TCategoriaDao"/>   un DAO o un servizio, uno per richiesta
        <bean id="posta" class="TPosta" scope="singleton">
          <property name="Mittente" value="negozio@example.com"/>
        </bean>
        <bean class="TCheckoutController">             come riempire un controller
          <property name="Categorie" ref="categorie"/>
        </bean>
        <interceptor class="TTestata"/>
        <interceptor path="/admin" class="TGuardia"/>
        <error-handler class="TErrori"/>
        <protect path="/admin" role="capo" login="/admin/entra"/>   chi può chiamare quegli indirizzi
        <controller path="/" class="THomeController"/>
        <action method="GET" path="/prodotto/(id)" class="TProdottoController" action="PerNumero"/>
      </beans>

  Tutto è controllato all'avvio: un nome sbagliato ferma il server con il file e l'elemento. }
unit pspcontext;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, Xml.Types, Xml.Reader, psppaths, pspbean;

{ Registra in Registry ciò che il testo dichiara. FileName serve ai messaggi. }
procedure PspLoadContextText(Registry: TPspBeanRegistry; const Text, FileName: string);
{ Lo stesso da un file; un file che non c'è è un errore. }
procedure PspLoadContextFile(Registry: TPspBeanRegistry; const FileName: string);

implementation

{ L'elemento come è scritto, per i messaggi: <controller path="/" class="THome"> }
function Describe(Element: TXMLElement): string;
var
  Index: Int;
begin
  Result := '<' + Element.Name;
  for Index := 0 to Element.AttributeCount - 1 do
    Result := Result + ' ' + Element.AttributeName(Index) + '="' + Element.AttributeValue(Index) + '"';
  Result := Result + '>';
end;

{ Allowed sono i nomi ammessi fra spazi: un attributo scritto male non passa in silenzio. }
procedure CheckAttributes(Element: TXMLElement; const Allowed: string);
var
  Index: Int;
begin
  for Index := 0 to Element.AttributeCount - 1 do
    if Pos(' ' + Element.AttributeName(Index) + ' ', Allowed) < 0 then
      raise Exception.Create('attributo sconosciuto «' + Element.AttributeName(Index) + '» (ammessi:' + TrimRight(Allowed) + ')');
end;

function Required(Element: TXMLElement; const Name: string): string;
begin
  Result := Element.GetAttribute(Name);
  if Result = '' then
    raise Exception.Create('manca l''attributo «' + Name + '»');
end;

procedure NoChildren(Element: TXMLElement);
var
  Children: TList<TXMLElement>;
begin
  Children := Element.Elements();
  if Children.Count > 0 then
    raise Exception.Create('non può contenere <' + Children[0].Name + '>');
end;

function AutowireOf(Element: TXMLElement; const Name: string; Otherwise: Boolean): Boolean;
var
  Value: string;
begin
  if not Element.HasAttribute(Name) then
    Exit(Otherwise);
  Value := Element.GetAttribute(Name);
  if Value = 'byType' then
    Exit(True);
  if Value = 'no' then
    Exit(False);
  raise Exception.Create(Name + ' è byType oppure no, non «' + Value + '»');
end;

function IsApi(Element: TXMLElement): Boolean;
var
  Value: string;
begin
  if not Element.HasAttribute('api') then
    Exit(False);
  Value := Element.GetAttribute('api');
  if Value = 'true' then
    Exit(True);
  if Value = 'false' then
    Exit(False);
  raise Exception.Create('api è true oppure false, non «' + Value + '»');
end;

{ <cors path="/api" origin="https://app.example.it" [methods headers max-age]/> }
procedure LoadCors(Registry: TPspBeanRegistry; Element: TXMLElement);
var
  Methods, Headers, Seconds: string;
  MaxAge, Position: Int;
begin
  Methods := 'GET, POST, PUT, PATCH, DELETE';
  if Element.HasAttribute('methods') then
    Methods := Element.GetAttribute('methods');
  Headers := 'Authorization, Content-Type';
  if Element.HasAttribute('headers') then
    Headers := Element.GetAttribute('headers');
  MaxAge := 600;
  if Element.HasAttribute('max-age') then
  begin
    Seconds := Element.GetAttribute('max-age');
    if (Seconds = '') or (Length(Seconds) > 8) then
      raise Exception.Create('max-age è un numero di secondi, non «' + Seconds + '»');
    MaxAge := 0;
    for Position := 0 to Length(Seconds) - 1 do
    begin
      if (Seconds[Position] < 48) or (Seconds[Position] > 57) then
        raise Exception.Create('max-age è un numero di secondi, non «' + Seconds + '»');
      MaxAge := MaxAge * 10 + (Seconds[Position] - 48);
    end;
  end;
  { nelle intestazioni della risposta: niente ritorni a capo }
  if (Pos(#13, Methods + Headers) >= 0) or (Pos(#10, Methods + Headers) >= 0) then
    raise Exception.Create('methods e headers stanno su una riga');
  Registry.AddCors(Required(Element, 'path'), Required(Element, 'origin'), Methods, Headers, MaxAge);
end;

procedure LoadBean(Registry: TPspBeanRegistry; Element: TXMLElement; DefaultAutowire: Boolean);
var
  Definition: TPspBeanDefinition;
  Children: TList<TXMLElement>;
  Child: TXMLElement;
  Index: Int;
begin
  CheckAttributes(Element, ' id class scope autowire ');
  Definition := Registry.DefineBean(Element.GetAttribute('id'), Required(Element, 'class'), Element.GetAttribute('scope'),
    AutowireOf(Element, 'autowire', DefaultAutowire));
  Children := Element.Elements();
  for Index := 0 to Children.Count - 1 do
  begin
    Child := Children[Index];
    if Child.Name <> 'property' then
      raise Exception.Create('dentro <bean> stanno solo <property>, non <' + Child.Name + '>');
    try
      CheckAttributes(Child, ' name ref value ');
      NoChildren(Child);
      if Child.HasAttribute('ref') = Child.HasAttribute('value') then
        raise Exception.Create('ci vuole ref (l''id di un altro oggetto) oppure value (un valore), uno dei due');
      if Child.HasAttribute('ref') then
        Definition.SetProperty(Required(Child, 'name'), Required(Child, 'ref'), True)
      else
        Definition.SetProperty(Required(Child, 'name'), Child.GetAttribute('value'), False);
    except
      on E: Exception do
        raise Exception.Create(Describe(Child) + ': ' + E.Message);
    end;
  end;
end;

{ BaseFolder: la cartella del file del sito, da cui partono i percorsi relativi. }
procedure LoadElement(Registry: TPspBeanRegistry; Element: TXMLElement; DefaultAutowire: Boolean; const BaseFolder: string);
var
  Folder: string;
begin
  case Element.Name of
    'class':
      begin
        CheckAttributes(Element, ' name ');
        NoChildren(Element);
        Registry.AddClass(Required(Element, 'name'));
      end;
    'object':
      begin
        CheckAttributes(Element, ' name class ');
        NoChildren(Element);
        Registry.Add(Required(Element, 'name'), Required(Element, 'class'));
      end;
    'bean':
      LoadBean(Registry, Element, DefaultAutowire);
    'controller':
      begin
        CheckAttributes(Element, ' path class api ');
        NoChildren(Element);
        Registry.AddControllerByName(Required(Element, 'path'), Required(Element, 'class'));
        if IsApi(Element) then
          Registry.MarkApi();
      end;
    'action':
      begin
        CheckAttributes(Element, ' method path class action api ');
        NoChildren(Element);
        Registry.AddAction(Required(Element, 'method'), Required(Element, 'path'), Required(Element, 'class'),
          Required(Element, 'action'));
        if IsApi(Element) then
          Registry.MarkApi();
      end;
    'interceptor':
      begin
        CheckAttributes(Element, ' path class ');
        NoChildren(Element);
        Registry.AddInterceptorByName(Element.GetAttribute('path'), Required(Element, 'class'));
      end;
    'error-handler':
      begin
        CheckAttributes(Element, ' class ');
        NoChildren(Element);
        Registry.SetErrorHandlerByName(Required(Element, 'class'));
      end;
    'cors':
      begin
        CheckAttributes(Element, ' path origin methods headers max-age ');
        NoChildren(Element);
        LoadCors(Registry, Element);
      end;
    'protect':
      begin
        { gli indirizzi dei controller a path e sotto vogliono qualcuno che è entrato (pspauth) }
        CheckAttributes(Element, ' path role login except methods scope ');
        NoChildren(Element);
        Registry.AddProtection(Required(Element, 'path'), Element.GetAttribute('role'), Element.GetAttribute('login'),
          Element.GetAttribute('except'), Element.GetAttribute('methods'), Element.GetAttribute('scope'));
      end;
    'migrations':
      begin
        { i file SQL numerati di una base di dati: la cartella è accanto a questo file, se non
          comincia con una barra }
        CheckAttributes(Element, ' db path ');
        NoChildren(Element);
        Folder := Required(Element, 'path');
        if Folder[0] <> 47 then
          Folder := BaseFolder + '/' + Folder;
        Registry.AddMigrations(Required(Element, 'db'), Folder);
      end;
  else
    raise Exception.Create('elemento sconosciuto (ammessi: class, object, bean, controller, action, interceptor, '
      + 'error-handler, cors, protect, migrations)');
  end;
end;

{ «… at offset 123» del lettore XML diventa riga e colonna. }
function WithLine(const Message, Text: string): string;
var
  Marker, Offset, Index, Row, Column: Int;
begin
  Result := Message;
  Marker := Pos(' at offset ', Message);
  if Marker < 0 then
    Exit;
  Offset := StrToIntDef(Copy(Message, Marker + 11, Length(Message) - Marker - 11), -1);
  if (Offset < 0) or (Offset > Length(Text)) then
    Exit;
  Row := 1;
  Column := 1;
  for Index := 0 to Offset - 1 do
    if Text[Index] = 10 then
    begin
      Row := Row + 1;
      Column := 1;
    end
    else
      Column := Column + 1;
  Result := 'riga ' + IntToStr(Row) + ', colonna ' + IntToStr(Column) + ': XML non valido (' + Copy(Message, 0, Marker) + ')';
end;

procedure PspLoadContextText(Registry: TPspBeanRegistry; const Text, FileName: string);
var
  Document: TXMLDocument;
  Root: TXMLElement;
  Children: TList<TXMLElement>;
  Index: Int;
  DefaultAutowire: Boolean;
  BaseFolder: string;
begin
  BaseFolder := ExtractFileDir(FileName);
  if BaseFolder = '' then
    BaseFolder := '.';
  Document := nil;
  try
    Document := GetXML(Text);
  except
    on E: Exception do
      raise Exception.Create(FileName + ': ' + WithLine(E.Message, Text));
  end;
  Root := Document.Root;
  if (Root = nil) or (Root.Name <> 'beans') then
    raise Exception.Create(FileName + ': l''elemento più esterno dev''essere <beans>');
  DefaultAutowire := False;
  try
    CheckAttributes(Root, ' default-autowire ');
    DefaultAutowire := AutowireOf(Root, 'default-autowire', False);
  except
    on E: Exception do
      raise Exception.Create(FileName + ': ' + Describe(Root) + ': ' + E.Message);
  end;
  Registry.SetDefaultAutowire(DefaultAutowire);
  Children := Root.Elements();
  for Index := 0 to Children.Count - 1 do
    try
      LoadElement(Registry, Children[Index], DefaultAutowire, BaseFolder);
    except
      on E: Exception do
        raise Exception.Create(FileName + ': ' + Describe(Children[Index]) + ': ' + E.Message);
    end;
end;

procedure PspLoadContextFile(Registry: TPspBeanRegistry; const FileName: string);
begin
  if GetFileKind(FileName, True) <> fkFile then
    raise Exception.Create('il file del sito non c''è: ' + FileName);
  PspLoadContextText(Registry, PspReadFile(FileName), FileName);
end;

end.
