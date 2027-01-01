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
  SysUtils, StrUtils, Generics.Collections, IO.Files, Xml.Types, Xml.Reader, psppaths, pspbean, pspvalid, psprules, pspmapping;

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

{ <security hsts="31536000" [hsts-subdomains="true"]/>: solo nella regola di tutto il sito, perché il
  browser la ricorda per il nome del sito e non per l'indirizzo. }
procedure LoadHsts(Registry: TPspBeanRegistry; Element: TXMLElement; const Path: string);
var
  Seconds, Sub: string;
  Total, Position: Int;
begin
  if not Element.HasAttribute('hsts') then
  begin
    if Element.HasAttribute('hsts-subdomains') then
      raise Exception.Create('hsts-subdomains senza hsts');
    Exit;
  end;
  if Path <> '/' then
    raise Exception.Create('hsts vale per tutto il sito: va nella regola senza path, non in quella di ' + Path);
  Seconds := Element.GetAttribute('hsts');
  if (Seconds = '') or (Length(Seconds) > 9) then
    raise Exception.Create('hsts è un numero di secondi, non «' + Seconds + '»');
  Total := 0;
  for Position := 0 to Length(Seconds) - 1 do
  begin
    if (Seconds[Position] < 48) or (Seconds[Position] > 57) then
      raise Exception.Create('hsts è un numero di secondi, non «' + Seconds + '»');
    Total := Total * 10 + (Seconds[Position] - 48);
  end;
  Sub := 'false';
  if Element.HasAttribute('hsts-subdomains') then
    Sub := Element.GetAttribute('hsts-subdomains');
  if (Sub <> 'true') and (Sub <> 'false') then
    raise Exception.Create('hsts-subdomains è true oppure false, non «' + Sub + '»');
  Registry.SetHsts(Total, Sub = 'true');
end;

{ <cache path="/foto" max-age="3600" [immutable="true"]/>: per quanto si tiene la copia dei file
  serviti a quell'indirizzo e sotto. }
procedure LoadCache(Registry: TPspBeanRegistry; Element: TXMLElement);
var
  Seconds, Fixed: string;
  MaxAge, Position: Int;
begin
  Seconds := Required(Element, 'max-age');
  if Length(Seconds) > 8 then
    raise Exception.Create('max-age è un numero di secondi, non «' + Seconds + '»');
  MaxAge := 0;
  for Position := 0 to Length(Seconds) - 1 do
  begin
    if (Seconds[Position] < 48) or (Seconds[Position] > 57) then
      raise Exception.Create('max-age è un numero di secondi, non «' + Seconds + '»');
    MaxAge := MaxAge * 10 + (Seconds[Position] - 48);
  end;
  Fixed := 'false';
  if Element.HasAttribute('immutable') then
    Fixed := Element.GetAttribute('immutable');
  if (Fixed <> 'true') and (Fixed <> 'false') then
    raise Exception.Create('immutable è true oppure false, non «' + Fixed + '»');
  Registry.AddCache(Required(Element, 'path'), MaxAge, Fixed = 'true');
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

function WholeOf(Element: TXMLElement; const Name: string): Int;
var
  Text: string;
  Position: Int;
begin
  Text := Element.GetAttribute(Name);
  if (Text = '') or (Length(Text) > 6) then
    raise Exception.Create(Name + ' è un numero, non «' + Text + '»');
  Result := 0;
  for Position := 0 to Length(Text) - 1 do
  begin
    if (Text[Position] < 48) or (Text[Position] > 57) then
      raise Exception.Create(Name + ' è un numero, non «' + Text + '»');
    Result := Result * 10 + (Text[Position] - 48);
  end;
end;

{ Le <property> scritte dentro un <bean> o un <job>. }
procedure LoadProperties(Definition: TPspBeanDefinition; Element: TXMLElement);
var
  Children: TList<TXMLElement>;
  Child: TXMLElement;
  Index: Int;
begin
  Children := Element.Elements();
  for Index := 0 to Children.Count - 1 do
  begin
    Child := Children[Index];
    if Child.Name <> 'property' then
      raise Exception.Create('dentro <' + Element.Name + '> stanno solo <property>, non <' + Child.Name + '>');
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

procedure LoadBean(Registry: TPspBeanRegistry; Element: TXMLElement; DefaultAutowire: Boolean);
begin
  CheckAttributes(Element, ' id class scope autowire ');
  LoadProperties(Registry.DefineBean(Element.GetAttribute('id'), Required(Element, 'class'), Element.GetAttribute('scope'),
    AutowireOf(Element, 'autowire', DefaultAutowire)), Element);
end;

{ every="90s", "10m", "6h", "1d": i secondi; da un secondo a trenta giorni. }
function IntervalSeconds(const Text: string): Int;
var
  Position, Number, Each: Int;
begin
  Number := 0;
  Each := 0;
  if (Length(Text) >= 2) and (Length(Text) <= 8) then
    case Text[Length(Text) - 1] of
      115: Each := 1;
      109: Each := 60;
      104: Each := 3600;
      100: Each := 86400;
    end;
  if Each > 0 then
    for Position := 0 to Length(Text) - 2 do
    begin
      if (Text[Position] < 48) or (Text[Position] > 57) then
        Each := 0
      else
        Number := Number * 10 + (Text[Position] - 48);
    end;
  if (Each = 0) or (Number < 1) or (Int64(Number) * Each > 30 * 86400) then
    raise Exception.Create('every è un numero con la sua unità (30s, 10m, 6h, 1d), da un secondo a trenta giorni, non «'
      + Text + '»');
  Result := Number * Each;
end;

{ at="03:30": il minuto del giorno. }
function MinuteOfDay(const Text: string): Int;
var
  Position, Hours, Minutes: Int;
  Fine: Boolean;
begin
  Fine := (Length(Text) = 5) and (Text[2] = 58);
  if Fine then
    for Position := 0 to 4 do
      if (Position <> 2) and ((Text[Position] < 48) or (Text[Position] > 57)) then
        Fine := False;
  Hours := 0;
  Minutes := 0;
  if Fine then
  begin
    Hours := (Text[0] - 48) * 10 + (Text[1] - 48);
    Minutes := (Text[3] - 48) * 10 + (Text[4] - 48);
  end;
  if not Fine or (Hours > 23) or (Minutes > 59) then
    raise Exception.Create('at è un''ora del giorno scritta 03:30 (da 00:00 a 23:59), non «' + Text + '»');
  Result := Hours * 60 + Minutes;
end;

{ <job id="…" class="…" every="10m"/> oppure at="03:30": un lavoro in sottofondo (pspjobs). }
procedure LoadJob(Registry: TPspBeanRegistry; Element: TXMLElement; DefaultAutowire: Boolean);
var
  EverySeconds, AtMinute, Ways, Attempts: Int;
begin
  CheckAttributes(Element, ' id class every at queue attempts autowire ');
  Ways := Ord(Element.HasAttribute('every')) + Ord(Element.HasAttribute('at')) + Ord(Element.HasAttribute('queue'));
  if Ways <> 1 then
    raise Exception.Create('ci vuole every (ogni quanto: 10m), at (a che ora: 03:30) oppure queue="true" (quando '
      + 'qualcuno lo chiede), uno dei tre');
  if Element.HasAttribute('queue') then
  begin
    { un lavoro in coda: gira quando un oggetto del sito lo chiede (Enqueue) }
    if Element.GetAttribute('queue') <> 'true' then
      raise Exception.Create('queue è true, oppure non si scrive');
    Attempts := 5;
    if Element.HasAttribute('attempts') then
      Attempts := WholeOf(Element, 'attempts');
    LoadProperties(Registry.AddQueuedJob(Required(Element, 'id'), Required(Element, 'class'), Attempts,
      AutowireOf(Element, 'autowire', DefaultAutowire)), Element);
    Exit;
  end;
  if Element.HasAttribute('attempts') then
    raise Exception.Create('attempts vale per un lavoro in coda (queue="true"): uno a orario riparte al giro dopo');
  EverySeconds := 0;
  AtMinute := -1;
  if Element.HasAttribute('every') then
    EverySeconds := IntervalSeconds(Element.GetAttribute('every'))
  else
    AtMinute := MinuteOfDay(Element.GetAttribute('at'));
  LoadProperties(Registry.AddJob(Required(Element, 'id'), Required(Element, 'class'), EverySeconds, AtMinute,
    AutowireOf(Element, 'autowire', DefaultAutowire)), Element);
end;

function TrueOf(Element: TXMLElement; const Name: string): Boolean;
var
  Value: string;
begin
  Value := Element.GetAttribute(Name);
  if Value = 'true' then
    Exit(True);
  if Value = 'false' then
    Exit(False);
  raise Exception.Create(Name + ' è true oppure false, non «' + Value + '»');
end;

(* <formats numbers="italian" date="d/M/yyyy" time="H:mm" datetime="d/M/yyyy H:mm" currency="€ EUR"
   currency-decimals="2"/>: come il sito scrive numeri e date. Ciò che manca resta com'è. *)
procedure LoadFormats(Element: TXMLElement);
var
  Numbers, Day, Clock, Whole, Symbols: string;
  Decimals: Int;
begin
  CheckAttributes(Element, ' numbers date time datetime currency currency-decimals ');
  NoChildren(Element);
  Numbers := PspNumberStyleName();
  Day := PspDatePattern();
  Clock := PspTimePattern();
  Whole := PspDateTimePattern();
  Symbols := PspCurrencySymbols();
  Decimals := PspCurrencyDecimals();
  if Element.HasAttribute('numbers') then
    Numbers := Element.GetAttribute('numbers');
  if Element.HasAttribute('date') then
    Day := Element.GetAttribute('date');
  if Element.HasAttribute('time') then
    Clock := Element.GetAttribute('time');
  if Element.HasAttribute('datetime') then
    Whole := Element.GetAttribute('datetime')
  else if Element.HasAttribute('date') or Element.HasAttribute('time') then
    (* chi cambia la data o l'ora e non dice altro: data, uno spazio, ora *)
    Whole := Day + ' ' + Clock;
  if Element.HasAttribute('currency') then
    Symbols := Element.GetAttribute('currency');
  if Element.HasAttribute('currency-decimals') then
    Decimals := WholeOf(Element, 'currency-decimals');
  PspSetFormats(Numbers, Day, Clock, Whole, Symbols, Decimals);
end;

(* <field name="posta" label="Indirizzo di posta" required="true" max-length="120" type="email"/>:
   i controlli di un campo, nell'ordine in cui si fanno: obbligo, lunghezza, cifre, lettere, valori
   ammessi, tipo (coi limiti), espressione. *)
procedure LoadField(Rules: TPspRuleSet; Element: TXMLElement);
var
  Field, Message: string;
begin
  CheckAttributes(Element, ' name label required required-message max-length digits letters one-of type min max pattern message ');
  NoChildren(Element);
  Field := Required(Element, 'name');
  if Rules.HasField(Field) then
    raise Exception.Create('il campo «' + Field + '» è già dichiarato in queste regole');
  Rules.Accept(Field);
  Message := Element.GetAttribute('message');
  if Element.HasAttribute('label') then
    Rules.SetLabel(Field, Element.GetAttribute('label'));
  if Element.HasAttribute('required') then
  begin
    if TrueOf(Element, 'required') then
      Rules.Required(Field, Element.GetAttribute('required-message'));
  end
  else if Element.HasAttribute('required-message') then
    raise Exception.Create('required-message senza required');
  if Element.HasAttribute('max-length') then
    Rules.MaxLength(Field, WholeOf(Element, 'max-length'), Message);
  if Element.HasAttribute('digits') then
    Rules.Digits(Field, WholeOf(Element, 'digits'), Message);
  if Element.HasAttribute('letters') then
    Rules.Letters(Field, WholeOf(Element, 'letters'), Message);
  if Element.HasAttribute('one-of') then
    Rules.OneOf(Field, Element.GetAttribute('one-of'), Message);
  if Element.HasAttribute('min') or Element.HasAttribute('max') then
  begin
    if not Element.HasAttribute('type') then
      raise Exception.Create('min e max vogliono type (integer, decimal, percent, currency, date, time, datetime)');
    Rules.Range(Field, Element.GetAttribute('type'), Element.GetAttribute('min'), Element.GetAttribute('max'), Message);
  end
  else if Element.HasAttribute('type') then
    Rules.CheckAs(Field, Element.GetAttribute('type'), Message);
  if Element.HasAttribute('pattern') then
    Rules.Pattern(Field, Element.GetAttribute('pattern'), Message);
end;

{ Ciò che un elemento dice della colonna per lo schema (PspSchemaScript, --schema), coi nomi dei
  file hbm: length="80", not-null="true", unique="true". «false» è come non dirlo: non toglie ciò
  che la classe dichiara nel metodo Mapping. }
procedure LoadConstraints(Declared: TPspMapping; Element: TXMLElement; const PropertyName: string);
var
  Characters: Int;
begin
  if Element.HasAttribute('length') then
  begin
    Characters := WholeOf(Element, 'length');
    if Characters < 1 then
      raise Exception.Create('length: almeno 1 carattere, non ' + IntToStr(Characters));
    Declared.Length(PropertyName, Characters);
  end;
  if Element.HasAttribute('not-null') and TrueOf(Element, 'not-null') then
    Declared.NotNull(PropertyName);
  if Element.HasAttribute('unique') and TrueOf(Element, 'unique') then
    Declared.Unique(PropertyName);
end;

{ foreign-key="true" su un legame: la sua colonna (le due della tabella di mezzo) ha una chiave esterna. }
procedure LoadForeignKey(Declared: TPspMapping; Element: TXMLElement);
begin
  if Element.HasAttribute('foreign-key') and TrueOf(Element, 'foreign-key') then
    Declared.ForeignKey(Required(Element, 'property'));
end;

(* <entity class="TCategoria" table="categorie" db="bottega" [key="Id"]>, con dentro, per ciò che non
   segue la regola dei nomi, <column property="Nome" name="titolo"/>, <column property="Sconto" empty-null="true"/>
   (zero o vuoto si scrive NULL), <skip property="Nota"/>, e le associazioni:
   <reference property="Categoria" by="CategoriaId" [cascade="save"]/>,
   <children property="Righe" by="OrdineId" [order="Riga"] [cascade="save|all"] [orphans="delete"]/> (la cascata:
   ciò che la sessione scrive dell'oggetto lo scrive anche dei legati). È la
   dichiarazione che la classe può fare col metodo Mapping; dove dicono cose diverse vale questa. Le
   proprietà nominate devono esistere: un nome sbagliato ferma l'avvio.

   Alla maniera dei file hbm di Hibernate: <id name="Id" [column="id"]/> dice la chiave,
   <property name="Impronta" [column="impronta"] [empty-null="true"]/> elenca una proprietà, e con
   auto="false" sull'elemento sono colonne solo la chiave e le proprietà elencate. Una proprietà può
   essere published (mostrata alle pagine) o della sezione public (conservata e basta).

   Per lo schema scritto dalle classi: length="80", not-null="true", unique="true" su <property> (i primi
   due anche su <id>), foreign-key="true" su <reference>, <children> e <many-to-many>. *)
procedure LoadEntity(Registry: TPspBeanRegistry; Element: TXMLElement);
var
  Declared: TPspMapping;
  Described: TPspBeanClass;
  Children: TList<TXMLElement>;
  Child: TXMLElement;
  Index, Position: Int;
  Name, PropertyName: string;
  Known: Boolean;
begin
  CheckAttributes(Element, ' class table db key auto mutable ');
  Name := Required(Element, 'class');
  Described := Registry.FindClass(Name);
  if Described = nil then
    raise Exception.Create('la classe ' + Name + ' non è fra quelle descritte dal generatore');
  if PspDeclaredMapping(Name) <> nil then
    raise Exception.Create('la classe ' + Name + ' ha già un <entity>');
  Declared := PspDeclareMapping(Name);
  if Element.HasAttribute('table') then
  begin
    if not PspIsSqlName(Element.GetAttribute('table')) then
      raise Exception.Create('table: «' + Element.GetAttribute('table') + '» non è il nome di una tabella (lettere, cifre e trattini bassi)');
    Declared.Table(Element.GetAttribute('table'));
  end;
  if Element.HasAttribute('db') then
    Declared.Database(Required(Element, 'db'));
  if Element.HasAttribute('key') then
    Declared.Key(Required(Element, 'key'));
  if Element.HasAttribute('auto') then
  begin
    if (Element.GetAttribute('auto') <> 'true') and (Element.GetAttribute('auto') <> 'false') then
      raise Exception.Create('auto: si scrive "true" (ogni proprietà scrivibile è una colonna) o "false" (solo quelle elencate)');
    if Element.GetAttribute('auto') = 'false' then
      Declared.OnlyListed();
  end;
  if Element.HasAttribute('mutable') then
  begin
    { il nome di Hibernate: mutable="false" è una classe che si legge soltanto }
    if (Element.GetAttribute('mutable') <> 'true') and (Element.GetAttribute('mutable') <> 'false') then
      raise Exception.Create('mutable: si scrive "true" (si legge e si scrive) o "false" (si legge soltanto)');
    if Element.GetAttribute('mutable') = 'false' then
      Declared.ReadOnly();
  end;
  Children := Element.Elements();
  for Index := 0 to Children.Count - 1 do
  begin
    Child := Children[Index];
    try
      if (Child.Name <> 'column') and (Child.Name <> 'skip') and (Child.Name <> 'reference') and (Child.Name <> 'children')
          and (Child.Name <> 'id') and (Child.Name <> 'property') and (Child.Name <> 'version') and (Child.Name <> 'many-to-many')
          and (Child.Name <> 'query') and (Child.Name <> 'formula') and (Child.Name <> 'where') then
        raise Exception.Create('dentro <entity> stanno solo <id>, <version>, <property>, <column>, <skip>, <formula>, <where>, <reference>, <children>, <many-to-many> e <query>');
      NoChildren(Child);
      if Child.Name = 'query' then
      begin
        { una query della classe con un nome (in Hibernate: <query name="…"> nel file hbm): il
          testo sta fra i due segni; un «minore» si scrive &lt;. Che stia in piedi lo dice il
          piano all'avvio, che conosce le classi }
        CheckAttributes(Child, ' name ');
        if Trim(Child.Text) = '' then
          raise Exception.Create('manca il testo della query');
        Declared.NamedQuery(Required(Child, 'name'), Trim(Child.Text));
        Continue;
      end;
      if Child.Name = 'where' then
      begin
        { il filtro fisso della classe (in Hibernate: where="…" su <class>, @Where): una condizione
          del linguaggio di query sulle proprietà della classe, che ogni lettura porta con sé; che
          stia in piedi lo dice il piano all'avvio }
        CheckAttributes(Child, ' ');
        if Trim(Child.Text) = '' then
          raise Exception.Create('manca la condizione del filtro');
        Declared.Where(Trim(Child.Text));
        Continue;
      end;
      if Child.Name = 'formula' then
      begin
        (* una proprietà calcolata dalla base (in Hibernate: <formula> nel file hbm, @Formula): il
           testo fra i due segni è SQL, con le colonne della tabella scritte {alias}.colonna e i
           parametri :nome; non ha una colonna e non si scrive mai *)
        CheckAttributes(Child, ' property ');
        if Trim(Child.Text) = '' then
          raise Exception.Create('manca il testo della formula (SQL, con le colonne scritte {alias}.colonna)');
        Declared.Formula(Required(Child, 'property'), Trim(Child.Text));
        Continue;
      end;
      if Child.Name = 'many-to-many' then
      begin
        { una lista di oggetti di un'altra classe, attraverso una tabella di mezzo che non ha una
          classe: through è la tabella, own la sua colonna con la chiave di questa classe, other
          quella con la chiave dell'altra. Che i nomi stiano in piedi lo dice il piano all'avvio }
        CheckAttributes(Child, ' property through own other order foreign-key ');
        Declared.ManyToMany(Required(Child, 'property'), Required(Child, 'through'), Required(Child, 'own'), Required(Child, 'other'),
          Child.GetAttribute('order'));
        LoadForeignKey(Declared, Child);
        Continue;
      end;
      if (Child.Name = 'reference') or (Child.Name = 'children') then
      begin
        { una proprietà oggetto o lista: che esista, e che il legame stia in piedi, lo dice il piano
          della classe all'avvio (psporm), che conosce anche l'altra classe }
        if Child.Name = 'reference' then
        begin
          CheckAttributes(Child, ' property by cascade foreign-key ');
          Declared.Reference(Required(Child, 'property'), Required(Child, 'by'));
        end
        else
        begin
          CheckAttributes(Child, ' property by order cascade orphans foreign-key ');
          Declared.Children(Required(Child, 'property'), Required(Child, 'by'), Child.GetAttribute('order'));
          if Child.GetAttribute('orphans') <> '' then
          begin
            if Child.GetAttribute('orphans') <> 'delete' then
              raise Exception.Create('orphans «' + Child.GetAttribute('orphans') + '»: vale solo «delete»');
            Declared.DeleteOrphans(Required(Child, 'property'));
          end;
        end;
        if Child.GetAttribute('cascade') <> '' then
          Declared.Cascade(Required(Child, 'property'), Child.GetAttribute('cascade'));
        LoadForeignKey(Declared, Child);
        Continue;
      end;
      if Child.Name = 'column' then
        CheckAttributes(Child, ' property name empty-null ')
      else if Child.Name = 'property' then
        CheckAttributes(Child, ' name column empty-null true false enum length not-null unique ')
      else if Child.Name = 'id' then
        { la chiave è unica da sé; length e not-null servono a una chiave di testo }
        CheckAttributes(Child, ' name column length not-null ')
      else if Child.Name = 'version' then
        CheckAttributes(Child, ' name column ')
      else
        CheckAttributes(Child, ' property ');
      if (Child.Name = 'id') or (Child.Name = 'property') or (Child.Name = 'version') then
        PropertyName := Required(Child, 'name')
      else
        PropertyName := Required(Child, 'property');
      Known := False;
      for Position := 0 to Described.PersistentProperties.Count - 1 do
        if Described.PersistentProperties[Position].LowerName = LowerCase(PropertyName) then
          Known := True;
      if not Known then
        raise Exception.Create('la classe ' + Name + ' non ha una proprietà con questo nome che si possa conservare');
      if (Child.Name = 'id') or (Child.Name = 'property') or (Child.Name = 'version') then
      begin
        { i nomi di Hibernate: name è la proprietà, column la colonna (senza, quella della regola) }
        if Child.HasAttribute('column') and not PspIsSqlName(Required(Child, 'column')) then
          raise Exception.Create('column: «' + Child.GetAttribute('column') + '» non è il nome di una colonna (lettere, cifre e trattini bassi)');
        Declared.Column(PropertyName, Child.GetAttribute('column'));
        LoadConstraints(Declared, Child, PropertyName);
        if Child.Name = 'id' then
          Declared.Key(PropertyName)
        else if Child.Name = 'version' then
          { la proprietà che conta le scritture della riga: il blocco ottimistico }
          Declared.Version(PropertyName)
        else if Child.HasAttribute('empty-null') then
        begin
          if Child.GetAttribute('empty-null') <> 'true' then
            raise Exception.Create('empty-null: si scrive solo empty-null="true"');
          Declared.EmptyIsNull(PropertyName);
        end;
        if (Child.Name = 'property') and (Child.HasAttribute('true') or Child.HasAttribute('false')) then
          { un Boolean conservato come due testi (S e N): che sia un Boolean, e che i testi siano due
            e diversi, lo dice il piano della classe all'avvio }
          Declared.BooleanAs(PropertyName, Child.GetAttribute('true'), Child.GetAttribute('false'));
        if (Child.Name = 'property') and Child.HasAttribute('enum') then
        begin
          { una proprietà di un tipo enumerato: il nome del valore in una colonna di testo, o il suo
            numero in una intera; che il tipo sia enumerato lo dice il piano della classe all'avvio }
          if Child.GetAttribute('enum') = 'number' then
            Declared.EnumByNumber(PropertyName)
          else if Child.GetAttribute('enum') = 'name' then
            Declared.EnumByName(PropertyName)
          else
            raise Exception.Create('enum: si scrive "name" (il nome del valore, in una colonna di testo) o "number" (il suo numero)');
        end;
        Continue;
      end;
      if Child.Name = 'column' then
      begin
        if not Child.HasAttribute('name') and not Child.HasAttribute('empty-null') then
          raise Exception.Create('ci vuole name (il nome della colonna) oppure empty-null="true", o tutti e due');
        if Child.HasAttribute('name') then
        begin
          if not PspIsSqlName(Required(Child, 'name')) then
            raise Exception.Create('name: «' + Child.GetAttribute('name') + '» non è il nome di una colonna (lettere, cifre e trattini bassi)');
          Declared.Column(PropertyName, Child.GetAttribute('name'));
        end;
        if Child.HasAttribute('empty-null') then
        begin
          if Child.GetAttribute('empty-null') <> 'true' then
            raise Exception.Create('empty-null: si scrive solo empty-null="true"');
          Declared.EmptyIsNull(PropertyName);
        end;
      end
      else
        Declared.Skip(PropertyName);
    except
      on E: Exception do
        raise Exception.Create(Describe(Child) + ': ' + E.Message);
    end;
  end;
end;

(* <rules class="TCliente"> oppure <rules name="checkout">, con dentro i <field>. Per una classe i
   campi devono essere sue proprietà published: un nome sbagliato ferma l'avvio. *)
procedure LoadRules(Registry: TPspBeanRegistry; Element: TXMLElement);
var
  Rules: TPspRuleSet;
  Children: TList<TXMLElement>;
  Child: TXMLElement;
  Described: TPspBeanClass;
  Index, Position: Int;
  Name: string;
  Known: Boolean;
begin
  CheckAttributes(Element, ' class name ');
  if Element.HasAttribute('class') = Element.HasAttribute('name') then
    raise Exception.Create('ci vuole class (le regole di una classe) oppure name (un nome libero), uno dei due');
  Described := nil;
  if Element.HasAttribute('class') then
  begin
    Name := Required(Element, 'class');
    Described := Registry.FindClass(Name);
    if Described = nil then
      raise Exception.Create('la classe ' + Name + ' non è fra quelle descritte dal generatore');
  end
  else
    Name := Required(Element, 'name');
  if PspDeclaredRules(Name) <> nil then
    raise Exception.Create('le regole di «' + Name + '» sono già dichiarate');
  Rules := PspDeclareRules(Name);
  Children := Element.Elements();
  for Index := 0 to Children.Count - 1 do
  begin
    Child := Children[Index];
    if Child.Name <> 'field' then
      raise Exception.Create('dentro <rules> stanno solo <field>, non <' + Child.Name + '>');
    try
      LoadField(Rules, Child);
      if Described <> nil then
      begin
        Known := False;
        for Position := 0 to Described.Properties.Count - 1 do
          if Described.Properties[Position].LowerName = LowerCase(Child.GetAttribute('name')) then
            Known := Described.Properties[Position].Writable;
        if not Known then
          raise Exception.Create('la classe ' + Name + ' non ha una proprietà published scrivibile con questo nome');
      end;
    except
      on E: Exception do
        raise Exception.Create(Describe(Child) + ': ' + E.Message);
    end;
  end;
end;

{ BaseFolder: la cartella del file del sito, da cui partono i percorsi relativi. }
procedure LoadElement(Registry: TPspBeanRegistry; Element: TXMLElement; DefaultAutowire: Boolean; const BaseFolder: string);
var
  Folder, Driver: string;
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
    'job':
      LoadJob(Registry, Element, DefaultAutowire);
    'job-queue':
      begin
        { la base di dati con la tabella psp_jobs, la coda dei lavori chiesti con Enqueue }
        CheckAttributes(Element, ' db ');
        NoChildren(Element);
        Registry.SetJobQueue(Required(Element, 'db'));
      end;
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
    'cache':
      begin
        CheckAttributes(Element, ' path max-age immutable ');
        NoChildren(Element);
        LoadCache(Registry, Element);
      end;
    'etag':
      begin
        { le pagine e i controller a path e sotto rispondono col validatore del loro corpo }
        CheckAttributes(Element, ' path ');
        NoChildren(Element);
        Registry.AddBodyETag(Required(Element, 'path'));
      end;
    'security':
      begin
        { le intestazioni di sicurezza degli indirizzi a path e sotto (tutto il sito, se non si scrive) }
        CheckAttributes(Element, ' path frame referrer opener hsts hsts-subdomains csp csp-report-only ');
        NoChildren(Element);
        Folder := '/';
        if Element.HasAttribute('path') then
          Folder := Element.GetAttribute('path');
        LoadHsts(Registry, Element, Folder);
        if (Element.HasAttribute('csp') and (Trim(Element.GetAttribute('csp')) = ''))
          or (Element.HasAttribute('csp-report-only') and (Trim(Element.GetAttribute('csp-report-only')) = '')) then
          raise Exception.Create('una politica vuota non dice nulla: per non mandarla si scrive off');
        Registry.AddSecurity(Folder, Element.GetAttribute('frame'), Element.GetAttribute('referrer'),
          Element.GetAttribute('opener'), Element.GetAttribute('csp'), Element.GetAttribute('csp-report-only'));
      end;
    'protect':
      begin
        { gli indirizzi dei controller a path e sotto vogliono qualcuno che è entrato (pspauth) }
        CheckAttributes(Element, ' path role login except methods scope ');
        NoChildren(Element);
        Registry.AddProtection(Required(Element, 'path'), Element.GetAttribute('role'), Element.GetAttribute('login'),
          Element.GetAttribute('except'), Element.GetAttribute('methods'), Element.GetAttribute('scope'));
      end;
    'formats':
      { già letto: i formati valgono per tutto il file, ovunque siano scritti }
      begin
      end;
    'message':
      begin
        (* il testo di un rifiuto: key è 'validatore.motivo' o il solo motivo *)
        CheckAttributes(Element, ' key text ');
        NoChildren(Element);
        PspSetFaultText(Required(Element, 'key'), Required(Element, 'text'));
      end;
    'rules':
      LoadRules(Registry, Element);
    'entity':
      LoadEntity(Registry, Element);
    'migrations':
      begin
        { i file SQL numerati di una base di dati: la cartella è accanto a questo file, se non
          comincia con una barra. Con driver vale solo se la base è di quel server }
        CheckAttributes(Element, ' db driver path ');
        NoChildren(Element);
        Folder := Required(Element, 'path');
        if Folder[0] <> 47 then
          Folder := BaseFolder + '/' + Folder;
        Driver := '';
        if Element.HasAttribute('driver') then
          Driver := Required(Element, 'driver');
        Registry.AddMigrations(Required(Element, 'db'), Folder, Driver);
      end;
  else
    raise Exception.Create('elemento sconosciuto (ammessi: class, object, bean, job, job-queue, controller, action, interceptor, '
      + 'error-handler, cors, cache, etag, security, protect, migrations, formats, message, rules, entity)');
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
  { prima i formati: le regole coi limiti nascono con quelli, ovunque siano scritti nel file }
  for Index := 0 to Children.Count - 1 do
    if Children[Index].Name = 'formats' then
      try
        LoadFormats(Children[Index]);
      except
        on E: Exception do
          raise Exception.Create(FileName + ': ' + Describe(Children[Index]) + ': ' + E.Message);
      end;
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
