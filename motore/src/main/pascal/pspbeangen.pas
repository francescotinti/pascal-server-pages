{ Il generatore del collegamento fra le classi del sito e le pagine (vedi pspbean.pas).

  Legge il testo di una o più unità Blaise, trova nella parte interface le classi che derivano da
  TPspBean e, dalla loro sezione published, scrive un'unità che descrive ogni classe a pspbean:
  i membri che le pagine vedono, con il controllo di numero e tipo degli argomenti.

  Le proprietà della sezione public di un oggetto del sito che si leggono e si scrivono e hanno un
  tipo che sta in una colonna sono descritte a parte (Stored, StoredGet, StoredSet): le pagine, il
  JSON, i moduli e le richieste non le vedono; le vede chi conserva l'oggetto in una tabella.

  Che cosa le pagine vedono: metodi e proprietà published, compresi quelli ereditati da un'altra
  classe del sito. Tipi ammessi: interi, Boolean, string, Double (Float64), le date di Blaise (TDate, TTime, TDateTime, TInstant) e, per parametri e
  risultati dei metodi, le classi del sito. Ciò che non si può collegare (un tipo non ammesso, un
  parametro var o out, due metodi con lo stesso nome) è un errore qui, cioè compilando il sito, con
  file, classe e membro: nella versione per Free Pascal lo stesso errore arriva all'avvio.

  Legge anche i controller (classi che derivano da TPspController): i loro metodi published sono
  le azioni che PspBeans().AddAction lega a un indirizzo, e per ogni controller che ne ha scrive
  la classe che le chiama per nome (TPspActionSet). }
unit pspbeangen;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

type
  TPspBeanSource = class
  public
    { il nome del file, per i messaggi }
    FileName: string;
    Text: string;
  end;

{ Scrive in Output l'unità UnitName. Falso, con il motivo in Problem, se una dichiarazione non si
  può collegare o se nelle unità date non c'è nessuna classe del sito. }
function PspGenerateBeans(Sources: TList<TPspBeanSource>; const UnitName: string; out Output, Problem: string): Boolean;

implementation

const
  LineEnd = #10;

type
  TTokenKind = (tkEnd, tkWord, tkSymbol, tkText, tkNumber);

  TToken = class
  public
    Kind: TTokenKind;
    { una parola in minuscolo; un simbolo com'è }
    Value: string;
    { la parola come è scritta }
    Written: string;
  end;

  TValueKind = (tipoNessuno, tipoIntero, tipoBooleano, tipoTesto, tipoReale, tipoData, tipoOra, tipoDataOra,
    tipoIstante, tipoOggetto, tipoLista, tipoEnum);

  TParam = class
  public
    Name, TypeName: string;
    Kind: TValueKind;
  end;

  TMemberKind = (mkProcedure, mkFunction, mkProperty);

  TMember = class
  public
    Kind: TMemberKind;
    Name: string;
    Params: TList<TParam>;
    { il tipo del risultato o della proprietà }
    TypeName: string;
    ValueKind: TValueKind;
    Readable, Writable: Boolean;
  end;

  { Un metodo con [Transactional] davanti: ciò che serve per riscriverne l'intestazione in una
    sottoclasse e chiamare quello ereditato. }
  TTransactional = class
  public
    Name, Owner: string;
    { la sezione in cui è dichiarato: protected o public (published vale public) }
    Section: string;
    { i parametri com'erano scritti, con le parentesi; '' se non ne ha }
    ParamsText: string;
    { i nomi dei parametri, separati da virgole: gli argomenti della chiamata }
    Arguments: string;
    { il tipo del risultato; '' per una procedura }
    ResultType: string;
    { ciò che sta fra le parentesi dell'attributo; '' se non ce n'è }
    Options: string;
  end;

  TBeanClass = class
  public
    Name, Parent, UnitName, FileName: string;
    { non una classe ma un tipo enumerato (TNome = (…), TNome = enum … end) delle unità lette: una
      proprietà di quel tipo è, per pagine, JSON e moduli, il nome del suo valore. EnumUsed: una
      classe del sito lo usa, e l'unità generata ne ha le due funzioni }
    IsEnum, EnumUsed: Boolean;
    { i metodi [Transactional] dichiarati in questa classe (quelli ereditati: AllTransactional) }
    Transactional: TList<TTransactional>;
    { le unità della uses di interface dell'unità che la dichiara: i tipi dei parametri vengono da lì }
    UnitUses: TList<String>;
    Members: TList<TMember>;
    { le proprietà della sezione public che si leggono e si scrivono: le pagine non le vedono, chi
      conserva l'oggetto in una tabella sì (per lui sono colonne come le published) }
    Stored: TList<TMember>;
    IsBean: Boolean;
    { deriva da TPspController: i suoi metodi published sono azioni, non membri per le pagine }
    IsController: Boolean;
    { che cos'è per il file del sito, che la crea per nome e ne riempie le proprietà published:
      controller, interceptor, errorhandler, dao, service; '' se non è nessuno di questi }
    Role: string;
  end;

  EGenerate = class(Exception);

{ ---------- lettura del testo ---------- }

function IsLetter(Code: Int): Boolean;
begin
  Result := ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or (Code = 95) or (Code >= 128);
end;

function IsDigit(Code: Int): Boolean;
begin
  Result := (Code >= 48) and (Code <= 57);
end;

{ Il testo in parole e simboli, senza commenti. }
function Tokens(const Text: string): TList<TToken>;
var
  Position, Start, Code: Int;
  Token: TToken;
begin
  Result := TList<TToken>.Create();
  Position := 0;
  while Position < Length(Text) do
  begin
    Code := Text[Position];
    if Code <= 32 then
      Position := Position + 1
    else if Code = 123 then
    begin
      { un commento fra graffe }
      while (Position < Length(Text)) and (Text[Position] <> 125) do
        Position := Position + 1;
      Position := Position + 1;
    end
    else if (Code = 40) and (Position + 1 < Length(Text)) and (Text[Position + 1] = 42) then
    begin
      { un commento fra parentesi e asterisco }
      Position := Position + 2;
      while (Position + 1 < Length(Text)) and not ((Text[Position] = 42) and (Text[Position + 1] = 41)) do
        Position := Position + 1;
      Position := Position + 2;
    end
    else if (Code = 47) and (Position + 1 < Length(Text)) and (Text[Position + 1] = 47) then
    begin
      while (Position < Length(Text)) and (Text[Position] <> 10) do
        Position := Position + 1;
    end
    else if Code = 39 then
    begin
      Start := Position;
      Position := Position + 1;
      while (Position < Length(Text)) and (Text[Position] <> 39) do
        Position := Position + 1;
      Position := Position + 1;
      Token := TToken.Create();
      Token.Kind := tkText;
      Token.Written := Copy(Text, Start, Position - Start);
      Token.Value := Token.Written;
      Result.Add(Token);
    end
    else if IsLetter(Code) then
    begin
      Start := Position;
      { un nome può avere punti dentro (Generics.Collections), mai in fondo }
      while (Position < Length(Text)) and (IsLetter(Text[Position]) or IsDigit(Text[Position])
          or ((Text[Position] = 46) and (Position + 1 < Length(Text)) and IsLetter(Text[Position + 1]))) do
        Position := Position + 1;
      Token := TToken.Create();
      Token.Kind := tkWord;
      Token.Written := Copy(Text, Start, Position - Start);
      Token.Value := LowerCase(Token.Written);
      Result.Add(Token);
    end
    else if IsDigit(Code) or (Code = 36) or (Code = 35) then
    begin
      Start := Position;
      Position := Position + 1;
      while (Position < Length(Text)) and (IsLetter(Text[Position]) or IsDigit(Text[Position])) do
        Position := Position + 1;
      Token := TToken.Create();
      Token.Kind := tkNumber;
      Token.Written := Copy(Text, Start, Position - Start);
      Token.Value := Token.Written;
      Result.Add(Token);
    end
    else
    begin
      Token := TToken.Create();
      Token.Kind := tkSymbol;
      Token.Written := Copy(Text, Position, 1);
      Token.Value := Token.Written;
      Result.Add(Token);
      Position := Position + 1;
    end;
  end;
  Token := TToken.Create();
  Token.Kind := tkEnd;
  Token.Value := '';
  Token.Written := '';
  Result.Add(Token);
end;

type
  TReader = class
  public
    Items: TList<TToken>;
    Position: Int;
    FileName, UnitName: string;
    Classes: TList<TBeanClass>;
    UnitUses: TList<String>;
    function Peek: TToken;
    function PeekAt(Ahead: Int): TToken;
    function Next: TToken;
    function Is_(const Value: string): Boolean;
    function IsSymbol(const Value: string): Boolean;
    procedure Fail(const Where, What: string);
    procedure SkipToSemicolon;
    procedure SkipDirectives;
    function ReadTypeName(const Where: string): string;
    procedure ReadParams(Member: TMember; const Where: string);
    procedure ReadStoredProperty(Found: TBeanClass);
    procedure ReadTransactional(Found: TBeanClass; const Options, Section: string);
    procedure ReadClassBody(Found: TBeanClass);
    procedure ReadUnit(BodiesToo: Boolean);
  end;

function TReader.Peek: TToken;
begin
  Result := Items[Position];
end;

function TReader.PeekAt(Ahead: Int): TToken;
begin
  if Position + Ahead < Items.Count then
    Result := Items[Position + Ahead]
  else
    Result := Items[Items.Count - 1];
end;

function TReader.Next: TToken;
begin
  Result := Items[Position];
  if Position < Items.Count - 1 then
    Position := Position + 1;
end;

function TReader.Is_(const Value: string): Boolean;
begin
  Result := (Peek().Kind = tkWord) and (Peek().Value = Value);
end;

function TReader.IsSymbol(const Value: string): Boolean;
begin
  Result := (Peek().Kind = tkSymbol) and (Peek().Value = Value);
end;

procedure TReader.Fail(const Where, What: string);
begin
  raise EGenerate.Create(FileName + ': ' + Where + ': ' + What);
end;

{ Fino al punto e virgola che chiude la dichiarazione, saltando ciò che sta fra parentesi. }
procedure TReader.SkipToSemicolon;
var
  Depth: Int;
begin
  Depth := 0;
  while Peek().Kind <> tkEnd do
  begin
    if IsSymbol('(') or IsSymbol('[') then
      Depth := Depth + 1
    else if IsSymbol(')') or IsSymbol(']') then
      Depth := Depth - 1
    else if IsSymbol(';') and (Depth <= 0) then
    begin
      Next();
      Exit;
    end
    else if (Depth <= 0) and Is_('end') then
      Exit;
    Next();
  end;
end;

{ Le parole che possono seguire un metodo: virtual; override; e simili. }
procedure TReader.SkipDirectives;
begin
  while (Peek().Kind = tkWord) and (Pos(' ' + Peek().Value + ' ',
      ' virtual override abstract overload reintroduce static inline final dynamic ') >= 0)
      and (PeekAt(1).Kind = tkSymbol) and (PeekAt(1).Value = ';') do
  begin
    Next();
    Next();
  end;
end;

function TReader.ReadTypeName(const Where: string): string;
begin
  if Peek().Kind <> tkWord then
    Fail(Where, 'atteso il nome di un tipo, trovato «' + Peek().Written + '»');
  Result := Next().Written;
  { l'unico tipo generico ammesso: TList<TClasse>, e solo per una proprietà (lo decide CheckTypes) }
  if (LowerCase(Result) = 'tlist') and IsSymbol('<') and (PeekAt(1).Kind = tkWord) and (PeekAt(2).Written = '>') then
  begin
    Next();
    Result := 'TList<' + Next().Written + '>';
    Next();
    Exit;
  end;
  if IsSymbol('<') or IsSymbol('[') or Is_('of') then
    Fail(Where, 'il tipo «' + Result + '…» non è ammesso (niente array né tipi generici, tranne TList<TClasse> per una proprietà)');
end;

{ ( [const] A, B: Tipo; C: Tipo ) }
procedure TReader.ReadParams(Member: TMember; const Where: string);
var
  Names: TList<String>;
  Index: Int;
  TypeName: string;
  Param: TParam;
begin
  if not IsSymbol('(') then
    Exit;
  Next();
  while not IsSymbol(')') do
  begin
    if Peek().Kind = tkEnd then
      Fail(Where, 'parentesi non chiusa');
    if Is_('var') or Is_('out') then
      Fail(Where, 'il parametro «' + PeekAt(1).Written + '» è ' + Peek().Value
        + ': in questa versione i parametri passano solo per valore');
    if Is_('const') then
      Next();
    Names := TList<String>.Create();
    while True do
    begin
      if Peek().Kind <> tkWord then
        Fail(Where, 'atteso il nome di un parametro, trovato «' + Peek().Written + '»');
      Names.Add(Next().Written);
      if not IsSymbol(',') then
        Break;
      Next();
    end;
    if not IsSymbol(':') then
      Fail(Where, 'il parametro «' + Names[0] + '» non ha un tipo');
    Next();
    TypeName := ReadTypeName(Where);
    if IsSymbol('=') then
      Fail(Where, 'il parametro «' + Names[0] + '» ha un valore predefinito: non è ammesso');
    for Index := 0 to Names.Count - 1 do
    begin
      Param := TParam.Create();
      Param.Name := Names[Index];
      Param.TypeName := TypeName;
      Member.Params.Add(Param);
    end;
    if IsSymbol(';') then
      Next()
    else if not IsSymbol(')') then
      Fail(Where, 'atteso «;» o «)» dopo il parametro «' + Names[0] + '», trovato «' + Peek().Written + '»');
  end;
  Next();
end;

{ Una proprietà della sezione public di un oggetto del sito, da «property» al suo «;». Si tiene se
  ha un tipo di una parola sola e sia «read» sia «write»; ogni altra forma (con indice, di un tipo
  composto, di sola lettura) si salta senza errore: non è cosa per le pagine, e non si conserva. }
procedure TReader.ReadStoredProperty(Found: TBeanClass);
var
  Member: TMember;
  IsListType: Boolean;
begin
  Next();
  IsListType := (Peek().Kind = tkWord) and (PeekAt(1).Kind = tkSymbol) and (PeekAt(1).Value = ':')
    and (LowerCase(PeekAt(2).Written) = 'tlist') and (PeekAt(3).Written = '<') and (PeekAt(4).Kind = tkWord)
    and (PeekAt(5).Written = '>') and (PeekAt(6).Kind = tkWord);
  if not IsListType and ((Peek().Kind <> tkWord) or (PeekAt(1).Kind <> tkSymbol) or (PeekAt(1).Value <> ':')
      or (PeekAt(2).Kind <> tkWord) or (PeekAt(3).Kind <> tkWord)) then
  begin
    SkipToSemicolon();
    Exit;
  end;
  Member := TMember.Create();
  Member.Params := TList<TParam>.Create();
  Member.Kind := mkProperty;
  Member.Name := Next().Written;
  Next();
  Member.TypeName := Next().Written;
  if IsListType then
  begin
    { TList<TClasse>: una lista di oggetti, per chi la dichiara come legame (psporm) }
    Next();
    Member.TypeName := 'TList<' + Next().Written + '>';
    Next();
  end;
  while not IsSymbol(';') and (Peek().Kind <> tkEnd) do
  begin
    if Is_('read') then
      Member.Readable := True
    else if Is_('write') then
      Member.Writable := True;
    Next();
  end;
  Next();
  if Member.Readable and Member.Writable then
    Found.Stored.Add(Member);
end;

{ Dopo «class(…)»: le sezioni e i membri, fino a «end». Si tengono i membri published e, degli
  oggetti del sito, le proprietà public che si possono conservare. }
{ Aggiunge a Text un pezzo di dichiarazione com'era scritto, con gli spazi dove servono. }
function Joined(const Text, Written: string): string;
begin
  if (Text = '') or (Written = ',') or (Written = ';') or (Written = ':') or (Written = '<') or (Written = '>')
      or (Written = ')') or (Written = ']') or (Copy(Text, Length(Text) - 1, 1) = '(')
      or (Copy(Text, Length(Text) - 1, 1) = '<') or (Copy(Text, Length(Text) - 1, 1) = '[') then
    Result := Text + Written
  else
    Result := Text + ' ' + Written;
end;

{ Un metodo con [Transactional] davanti, da «procedure» o «function» fino alle sue direttive: lo
  si rilegge per intero, perché la sottoclasse ne ricopia l'intestazione così com'è (qui valgono
  tutti i tipi, anche quelli che le pagine non vedono). Chi chiama rimette poi il lettore
  all'inizio: se il metodo è published, è anche un membro per le pagine. }
procedure TReader.ReadTransactional(Found: TBeanClass; const Options, Section: string);
var
  Method: TTransactional;
  Token: TToken;
  Where, Keyword, Directive, Rest, Part: string;
  InNames, IsVirtual: Boolean;
  NamesInGroup, Index, Comma: Int;
begin
  Keyword := Next().Value;
  if Peek().Kind <> tkWord then
    Fail(Found.Name, 'atteso il nome di un metodo');
  Method := TTransactional.Create();
  Method.Name := Next().Written;
  Method.Owner := Found.Name;
  Method.Section := Section;
  Method.Options := Options;
  Method.ParamsText := '';
  Method.Arguments := '';
  Method.ResultType := '';
  Where := Found.Name + '.' + Method.Name;
  if (Found.Role <> 'dao') and (Found.Role <> 'service') then
    Fail(Where, '[Transactional] vale per i metodi di un DAO o di un servizio (una classe che deriva da TPspDao o da '
      + 'TPspService)');
  if Section = 'private' then
    Fail(Where, '[Transactional] su un metodo private: la transazione la apre una sottoclasse, che non lo vede; '
      + 'mettilo protected o public');
  { le stesse opzioni che legge PspTransactionEnter (pspdao), controllate qui perché l'errore
    arrivi alla build }
  Rest := Options;
  while Rest <> '' do
  begin
    Comma := Pos(',', Rest);
    if Comma < 0 then
    begin
      Part := Rest;
      Rest := '';
    end
    else
    begin
      Part := Copy(Rest, 0, Comma);
      Rest := Copy(Rest, Comma + 1, Length(Rest) - Comma - 1);
    end;
    Part := LowerCase(Trim(Part));
    if (Part <> 'read-only') and (Part <> 'requires-new') and not ((Copy(Part, 0, 3) = 'db=') and (Length(Part) > 3)) then
      Fail(Where, '[Transactional(''' + Options + ''')]: opzione sconosciuta «' + Part + '»: valgono read-only, '
        + 'requires-new e db=nome, separate da una virgola');
  end;
  for Index := 0 to Found.Transactional.Count - 1 do
    if LowerCase(Found.Transactional[Index].Name) = LowerCase(Method.Name) then
      Fail(Where, 'due metodi [Transactional] con lo stesso nome: il generatore non distingue gli overload');
  if IsSymbol('(') then
  begin
    Method.ParamsText := '(';
    Next();
    InNames := True;
    NamesInGroup := 0;
    while not IsSymbol(')') do
    begin
      if Peek().Kind = tkEnd then
        Fail(Where, 'parentesi non chiusa');
      Token := Next();
      if InNames then
      begin
        if (Token.Kind = tkSymbol) and (Token.Value = ':') then
          InNames := False
        else if (Token.Kind = tkWord) and (NamesInGroup = 0)
            and ((Token.Value = 'const') or (Token.Value = 'var') or (Token.Value = 'out')) then
        begin
          { come passa il parametro: resta nell'intestazione, non è un nome }
        end
        else if Token.Kind = tkWord then
        begin
          if Method.Arguments <> '' then
            Method.Arguments := Method.Arguments + ', ';
          Method.Arguments := Method.Arguments + Token.Written;
          NamesInGroup := NamesInGroup + 1;
        end
        else if not ((Token.Kind = tkSymbol) and (Token.Value = ',')) then
          Fail(Where, 'atteso il nome di un parametro, trovato «' + Token.Written + '»');
      end
      else if (Token.Kind = tkSymbol) and (Token.Value = '=') then
        Fail(Where, 'un parametro ha un valore predefinito: in un metodo [Transactional] non è ammesso')
      else if (Token.Kind = tkSymbol) and (Token.Value = ';') then
      begin
        InNames := True;
        NamesInGroup := 0;
      end;
      Method.ParamsText := Joined(Method.ParamsText, Token.Written);
    end;
    Next();
    Method.ParamsText := Method.ParamsText + ')';
  end;
  if Keyword = 'function' then
  begin
    if not IsSymbol(':') then
      Fail(Where, 'la funzione non ha un tipo di risultato');
    Next();
    while not IsSymbol(';') do
    begin
      if Peek().Kind = tkEnd then
        Fail(Where, 'atteso «;» dopo il tipo del risultato');
      Method.ResultType := Joined(Method.ResultType, Next().Written);
    end;
  end;
  if not IsSymbol(';') then
    Fail(Where, 'atteso «;», trovato «' + Peek().Written + '»');
  Next();
  IsVirtual := False;
  while (Peek().Kind = tkWord) and (Pos(' ' + Peek().Value + ' ',
      ' virtual override abstract overload reintroduce static inline final dynamic ') >= 0)
      and (PeekAt(1).Kind = tkSymbol) and (PeekAt(1).Value = ';') do
  begin
    Directive := Next().Value;
    Next();
    if (Directive = 'virtual') or (Directive = 'override') then
      IsVirtual := True;
    if Directive = 'overload' then
      Fail(Where, 'un metodo [Transactional] non può essere overload: il generatore non distingue gli overload');
    if (Directive = 'final') or (Directive = 'static') then
      Fail(Where, 'un metodo [Transactional] non può essere «' + Directive + '»: una sottoclasse deve ridefinirlo');
  end;
  if not IsVirtual then
    Fail(Where, 'un metodo [Transactional] dev''essere virtual: la transazione la apre una sottoclasse che lo ridefinisce');
  Found.Transactional.Add(Method);
end;

procedure TReader.ReadClassBody(Found: TBeanClass);
var
  IsPublished, IsPublic, PendingTransactional: Boolean;
  Member: TMember;
  Where, Keyword, PendingOptions, Section: string;
  Index, Saved: Int;
begin
  IsPublished := False;
  IsPublic := False;
  PendingTransactional := False;
  PendingOptions := '';
  Section := 'public';
  while True do
  begin
    if Peek().Kind = tkEnd then
      Fail(Found.Name, 'la classe non è chiusa da «end»');
    if PendingTransactional and not (Is_('procedure') or Is_('function') or IsSymbol('[')) then
      Fail(Found.Name, '[Transactional] va davanti a un metodo (procedure o function), trovato «' + Peek().Written + '»');
    if Is_('end') then
    begin
      Next();
      Exit;
    end;
    if Is_('strict') then
      Next()
    else if Is_('private') or Is_('protected') or Is_('public') then
    begin
      IsPublished := False;
      IsPublic := Is_('public');
      Section := Peek().Value;
      Next();
    end
    else if Is_('published') then
    begin
      IsPublished := True;
      IsPublic := False;
      Section := 'public';
      Next();
    end
    else if IsSymbol('[') then
    begin
      { un attributo, come [Unretained]; [Transactional] vale per il metodo che segue }
      if PeekAt(1).Value = 'transactional' then
      begin
        PendingTransactional := True;
        PendingOptions := '';
        if (PeekAt(2).Value = '(') and (PeekAt(3).Kind = tkText) then
          PendingOptions := Copy(PeekAt(3).Written, 1, Length(PeekAt(3).Written) - 2);
      end;
      while not IsSymbol(']') and (Peek().Kind <> tkEnd) do
        Next();
      Next();
    end
    else if Is_('class') and ((PeekAt(1).Value = 'procedure') or (PeekAt(1).Value = 'function')
        or (PeekAt(1).Value = 'var')) then
    begin
      if IsPublished then
        Fail(Found.Name, 'un membro «class» nella sezione published non si può offrire alle pagine');
      SkipToSemicolon();
      SkipDirectives();
    end
    else if Is_('procedure') or Is_('function') then
    begin
      if PendingTransactional then
      begin
        PendingTransactional := False;
        Saved := Position;
        ReadTransactional(Found, PendingOptions, Section);
        Position := Saved;
      end;
      Keyword := Next().Value;
      if Peek().Kind <> tkWord then
        Fail(Found.Name, 'atteso il nome di un metodo');
      if not IsPublished then
      begin
        SkipToSemicolon();
        SkipDirectives();
        Continue;
      end;
      Member := TMember.Create();
      Member.Params := TList<TParam>.Create();
      Member.Name := Next().Written;
      Where := Found.Name + '.' + Member.Name;
      for Index := 0 to Found.Members.Count - 1 do
        if LowerCase(Found.Members[Index].Name) = LowerCase(Member.Name) then
          Fail(Where, 'due membri con lo stesso nome: le pagine non distinguono gli overload');
      ReadParams(Member, Where);
      if Keyword = 'function' then
      begin
        Member.Kind := mkFunction;
        if not IsSymbol(':') then
          Fail(Where, 'la funzione non ha un tipo di risultato');
        Next();
        Member.TypeName := ReadTypeName(Where);
      end
      else
        Member.Kind := mkProcedure;
      if not IsSymbol(';') then
        Fail(Where, 'atteso «;», trovato «' + Peek().Written + '»');
      Next();
      SkipDirectives();
      Found.Members.Add(Member);
    end
    else if Is_('property') then
    begin
      if not IsPublished then
      begin
        if IsPublic and Found.IsBean then
          ReadStoredProperty(Found)
        else
          SkipToSemicolon();
        if Is_('default') then
          SkipToSemicolon();
        Continue;
      end;
      Next();
      Member := TMember.Create();
      Member.Params := TList<TParam>.Create();
      Member.Kind := mkProperty;
      if Peek().Kind <> tkWord then
        Fail(Found.Name, 'atteso il nome di una proprietà');
      Member.Name := Next().Written;
      Where := Found.Name + '.' + Member.Name;
      for Index := 0 to Found.Members.Count - 1 do
        if LowerCase(Found.Members[Index].Name) = LowerCase(Member.Name) then
          Fail(Where, 'due membri con lo stesso nome');
      if IsSymbol('[') then
        Fail(Where, 'le proprietà con indice non sono ammesse: usa un metodo');
      if not IsSymbol(':') then
        Fail(Where, 'la proprietà non ha un tipo');
      Next();
      Member.TypeName := ReadTypeName(Where);
      while not IsSymbol(';') and (Peek().Kind <> tkEnd) do
      begin
        if Is_('read') then
          Member.Readable := True
        else if Is_('write') then
          Member.Writable := True;
        Next();
      end;
      Next();
      if not Member.Readable and Found.IsBean then
        Fail(Where, 'una proprietà per le pagine deve avere «read»');
      Found.Members.Add(Member);
    end
    else if Is_('constructor') or Is_('destructor') then
    begin
      SkipToSemicolon();
      SkipDirectives();
    end
    else
    begin
      { un campo }
      if IsPublished and (Peek().Kind = tkWord) then
        Fail(Found.Name, 'il campo «' + Peek().Written + '» è nella sezione published: per le pagine serve una proprietà');
      SkipToSemicolon();
    end;
  end;
end;

function FindClass(Classes: TList<TBeanClass>; const Name: string): TBeanClass; forward;

{ Le classi dichiarate nella parte interface dell'unità. Si legge due volte: la prima solo nomi e
  genitori, per sapere quali classi sono del sito (anche se il genitore sta in un'altra unità);
  la seconda, con BodiesToo, i membri di quelle sole. Una classe che non deriva da TPspBean può
  dichiarare ciò che vuole: non la si guarda. }
procedure TReader.ReadUnit(BodiesToo: Boolean);
var
  Found: TBeanClass;
  Name: string;
begin
  if not Is_('unit') then
    Fail('inizio', 'non è un''unità (manca «unit»)');
  Next();
  if Peek().Kind <> tkWord then
    Fail('inizio', 'manca il nome dell''unità');
  UnitName := Next().Written;
  if UnitUses = nil then
    UnitUses := TList<String>.Create();
  while (Peek().Kind <> tkEnd) and not Is_('implementation') do
  begin
    if Is_('uses') and not BodiesToo then
    begin
      Next();
      while not IsSymbol(';') and (Peek().Kind <> tkEnd) do
      begin
        if Peek().Kind = tkWord then
          UnitUses.Add(Peek().Written);
        Next();
      end;
      Continue;
    end;
    { le classi lette per intero (ReadClassBody) l'attributo lo trovano da sé: se lo si incontra
      qui è dentro una classe che non è né un DAO né un servizio }
    if BodiesToo and IsSymbol('[') and (PeekAt(1).Value = 'transactional') then
      Fail('[Transactional]', 'vale per i metodi di un DAO o di un servizio (una classe che deriva da TPspDao o da '
        + 'TPspService)');
    { Nome = (uno, due) e Nome = enum uno = ('Uno'), due end: un tipo enumerato }
    if not BodiesToo and (Peek().Kind = tkWord) and (PeekAt(1).Kind = tkSymbol) and (PeekAt(1).Value = '=')
        and (PeekAt(3).Kind = tkWord)
        and (((PeekAt(2).Kind = tkSymbol) and (PeekAt(2).Value = '(')) or ((PeekAt(2).Kind = tkWord) and (PeekAt(2).Value = 'enum'))) then
    begin
      Found := TBeanClass.Create();
      Found.Name := Peek().Written;
      Found.Parent := '';
      Found.Role := '';
      Found.IsEnum := True;
      Found.UnitName := UnitName;
      Found.FileName := FileName;
      Found.Members := TList<TMember>.Create();
      Found.Stored := TList<TMember>.Create();
      Found.Transactional := TList<TTransactional>.Create();
      Found.UnitUses := UnitUses;
      Classes.Add(Found);
      Next();
      Continue;
    end;
    { Nome = class [(Genitore…)] … end; }
    if (Peek().Kind = tkWord) and (PeekAt(1).Kind = tkSymbol) and (PeekAt(1).Value = '=')
        and (PeekAt(2).Kind = tkWord) and (PeekAt(2).Value = 'class') then
    begin
      Name := Next().Written;
      Next();
      Next();
      if Is_('of') or IsSymbol(';') then
        Continue;
      if BodiesToo then
      begin
        Found := FindClass(Classes, Name);
        if IsSymbol('(') then
        begin
          while not IsSymbol(')') and (Peek().Kind <> tkEnd) do
            Next();
          Next();
        end;
        if (Found <> nil) and (Found.IsBean or Found.IsController or (Found.Role <> '')) and (Found.FileName = FileName)
            and not IsSymbol(';') then
          ReadClassBody(Found);
        Continue;
      end;
      Found := TBeanClass.Create();
      Found.Name := Name;
      Found.Parent := '';
      Found.Role := '';
      Found.UnitName := UnitName;
      Found.FileName := FileName;
      Found.Members := TList<TMember>.Create();
      Found.Stored := TList<TMember>.Create();
      Found.Transactional := TList<TTransactional>.Create();
      Found.UnitUses := UnitUses;
      if IsSymbol('(') then
      begin
        Next();
        if Peek().Kind = tkWord then
          Found.Parent := Peek().Written;
        while not IsSymbol(')') and (Peek().Kind <> tkEnd) do
          Next();
        Next();
      end;
      Classes.Add(Found);
    end
    else
      Next();
  end;
end;

{ ---------- dalle classi al testo ---------- }

function FindClass(Classes: TList<TBeanClass>; const Name: string): TBeanClass;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to Classes.Count - 1 do
    if LowerCase(Classes[Index].Name) = LowerCase(Name) then
      Exit(Classes[Index]);
end;

{ Vero se la classe deriva, anche per più passi, da TPspBean. }
function DescendsFromBean(Classes: TList<TBeanClass>; Found: TBeanClass): Boolean;
var
  Current: TBeanClass;
  Steps: Int;
begin
  Result := False;
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    { TPspRequestData è di pspbean come TPspBean: non è fra le unità lette }
    if (LowerCase(Current.Parent) = 'tpspbean') or (LowerCase(Current.Parent) = 'tpsprequestdata') then
      Exit(True);
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

{ Vero se la classe deriva, anche per più passi, da TPspController (che sta nel motore, non fra le
  unità date): è un controller, e non un oggetto per le pagine. Gli intercettori no. }
{ Vero per le classi dichiarate «fatte per essere riempite dalla richiesta»: le sole che
  un'azione può avere come argomento. }
function DescendsFromRequestData(Classes: TList<TBeanClass>; Found: TBeanClass): Boolean;
var
  Current: TBeanClass;
  Steps: Int;
begin
  Result := False;
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    if LowerCase(Current.Parent) = 'tpsprequestdata' then
      Exit(True);
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

{ Che cos'è la classe per il file del sito: dipende dalla classe del motore da cui deriva, anche
  per più passi. '' per le altre (gli oggetti per le pagine, le classi qualunque). }
function RoleOf(Classes: TList<TBeanClass>; Found: TBeanClass): string;
var
  Current: TBeanClass;
  Steps: Int;
  Parent: string;
begin
  Result := '';
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    Parent := LowerCase(Current.Parent);
    if Parent = 'tpspcontroller' then
      Exit('controller');
    if Parent = 'tpspinterceptor' then
      Exit('interceptor');
    if Parent = 'tpsperrorhandler' then
      Exit('errorhandler');
    if Parent = 'tpspdao' then
      Exit('dao');
    { il DAO generico (TPspEntityDao, psporm) è un DAO del motore: non è fra le unità lette }
    if Parent = 'tpspentitydao' then
      Exit('dao');
    if Parent = 'tpspservice' then
      Exit('service');
    { TPspAuth (pspauth) è un servizio del motore: non è fra le unità lette }
    if Parent = 'tpspauth' then
      Exit('service');
    { e così un controllo dello stato di salute (TPspHealthCheck, pspbean) }
    if Parent = 'tpsphealthcheck' then
      Exit('service');
    { e un lavoro in sottofondo (TPspJob, pspbean) }
    if Parent = 'tpspjob' then
      Exit('service');
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

function DescendsFromController(Classes: TList<TBeanClass>; Found: TBeanClass): Boolean;
var
  Current: TBeanClass;
  Steps: Int;
begin
  Result := False;
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    if LowerCase(Current.Parent) = 'tpspcontroller' then
      Exit(True);
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

function KindOfType(Classes: TList<TBeanClass>; const TypeName: string): TValueKind;
var
  Lower: string;
  Found: TBeanClass;
begin
  Lower := ' ' + LowerCase(TypeName) + ' ';
  if Pos(Lower, ' int integer int64 int32 int16 int8 uint8 uint16 uint32 byte word cardinal longint smallint shortint ') >= 0 then
    Exit(tipoIntero);
  if Lower = ' boolean ' then
    Exit(tipoBooleano);
  if Lower = ' string ' then
    Exit(tipoTesto);
  if (Lower = ' double ') or (Lower = ' float64 ') then
    Exit(tipoReale);
  { le date di Blaise (DateUtils) }
  if Lower = ' tdate ' then
    Exit(tipoData);
  if Lower = ' ttime ' then
    Exit(tipoOra);
  if Lower = ' tdatetime ' then
    Exit(tipoDataOra);
  if Lower = ' tinstant ' then
    Exit(tipoIstante);
  Found := FindClass(Classes, TypeName);
  if (Found <> nil) and Found.IsBean then
    Exit(tipoOggetto);
  if (Found <> nil) and Found.IsEnum then
  begin
    Found.EnumUsed := True;
    Exit(tipoEnum);
  end;
  Result := tipoNessuno;
end;

{ La classe degli elementi di «TList<TClasse>»; '' se il tipo non è scritto così. }
function ListItemType(const TypeName: string): string;
begin
  Result := '';
  if (LowerCase(Copy(TypeName, 0, 6)) = 'tlist<') and EndsStr('>', TypeName) then
    Result := Copy(TypeName, 6, Length(TypeName) - 7);
end;

{ Una proprietà che è un altro oggetto o una lista di oggetti: le pagine non la vedono (per loro
  resta il metodo), la leggono e la riempiono JSON e le richieste. }
function IsNested(Member: TMember): Boolean;
begin
  Result := (Member.Kind = mkProperty) and ((Member.ValueKind = tipoOggetto) or (Member.ValueKind = tipoLista));
end;

{ La classe dell'oggetto, o degli elementi della lista. }
function NestedClassName(Member: TMember): string;
begin
  Result := ListItemType(Member.TypeName);
  if Result = '' then
    Result := Member.TypeName;
end;

{ La parola che distingue le funzioni di pspdate e di pspbean per una data: PspToDate, PspActionTime… }
function DateWord(Kind: TValueKind): string;
begin
  case Kind of
    tipoData: Result := 'Date';
    tipoOra: Result := 'Time';
    tipoDataOra: Result := 'DateTime';
    tipoIstante: Result := 'Instant';
  else
    Result := '';
  end;
end;

{ I membri che le pagine vedono: quelli della classe e, sotto, quelli ereditati che lei non ridefinisce. }
function AllMembers(Classes: TList<TBeanClass>; Found: TBeanClass): TList<TMember>;
var
  Current: TBeanClass;
  Index, Other, Steps: Int;
  Known: Boolean;
begin
  Result := TList<TMember>.Create();
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    for Index := 0 to Current.Members.Count - 1 do
    begin
      Known := False;
      for Other := 0 to Result.Count - 1 do
        if LowerCase(Result[Other].Name) = LowerCase(Current.Members[Index].Name) then
          Known := True;
      if not Known then
        Result.Add(Current.Members[Index]);
    end;
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

{ Le proprietà public che si conservano: quelle della classe e quelle ereditate, di un tipo che sta
  in una colonna (un numero, un testo, un Boolean, una data). Un nome che è anche fra i membri per
  le pagine resta di quelli. }
function AllStored(Classes: TList<TBeanClass>; Found: TBeanClass): TList<TMember>;
var
  Current: TBeanClass;
  Shown: TList<TMember>;
  Member: TMember;
  Index, Other, Steps: Int;
  Known: Boolean;
begin
  Result := TList<TMember>.Create();
  Shown := AllMembers(Classes, Found);
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    for Index := 0 to Current.Stored.Count - 1 do
    begin
      Member := Current.Stored[Index];
      Member.ValueKind := KindOfType(Classes, Member.TypeName);
      Known := (Member.ValueKind = tipoNessuno) or (Member.ValueKind = tipoOggetto);
      for Other := 0 to Result.Count - 1 do
        if LowerCase(Result[Other].Name) = LowerCase(Member.Name) then
          Known := True;
      for Other := 0 to Shown.Count - 1 do
        if LowerCase(Shown[Other].Name) = LowerCase(Member.Name) then
          Known := True;
      if not Known then
        Result.Add(Member);
    end;
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

{ Vero per una classe del sito che è un oggetto e basta: non un controller, un DAO, un servizio. }
function IsPlainBean(Found: TBeanClass): Boolean;
begin
  Result := (Found <> nil) and Found.IsBean and not Found.IsController and (Found.Role = '');
end;

{ Le proprietà della sezione public di Found (e delle classi da cui deriva) che sono un altro
  oggetto del sito o una lista di oggetti del sito: le pagine, il JSON e le richieste non le
  vedono; chi conserva l'oggetto può dichiararle come legami (Reference, Children). Solo fra
  oggetti semplici: le proprietà con cui il file del sito inietta DAO e servizi non c'entrano. }
function AllStoredNested(Classes: TList<TBeanClass>; Found: TBeanClass): TList<TMember>;
var
  Current: TBeanClass;
  Shown: TList<TMember>;
  Member: TMember;
  Index, Other, Steps: Int;
  Known: Boolean;
  ItemName: string;
begin
  Result := TList<TMember>.Create();
  if not IsPlainBean(Found) then
    Exit;
  Shown := AllMembers(Classes, Found);
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    for Index := 0 to Current.Stored.Count - 1 do
    begin
      Member := Current.Stored[Index];
      ItemName := ListItemType(Member.TypeName);
      if ItemName <> '' then
      begin
        if not IsPlainBean(FindClass(Classes, ItemName)) then
          Continue;
        Member.ValueKind := tipoLista;
      end
      else
      begin
        if not IsPlainBean(FindClass(Classes, Member.TypeName)) then
          Continue;
        Member.ValueKind := tipoOggetto;
      end;
      Known := False;
      for Other := 0 to Result.Count - 1 do
        if LowerCase(Result[Other].Name) = LowerCase(Member.Name) then
          Known := True;
      for Other := 0 to Shown.Count - 1 do
        if LowerCase(Shown[Other].Name) = LowerCase(Member.Name) then
          Known := True;
      if not Known then
        Result.Add(Member);
    end;
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

procedure CheckTypes(Classes: TList<TBeanClass>; Found: TBeanClass);
var
  Index, ParamIndex: Int;
  Member: TMember;
  Item: TBeanClass;
  Where: string;
begin
  for Index := 0 to Found.Members.Count - 1 do
  begin
    Member := Found.Members[Index];
    Where := Found.FileName + ': ' + Found.Name + '.' + Member.Name + ': ';
    for ParamIndex := 0 to Member.Params.Count - 1 do
    begin
      Member.Params[ParamIndex].Kind := KindOfType(Classes, Member.Params[ParamIndex].TypeName);
      if Member.Params[ParamIndex].Kind = tipoNessuno then
        raise EGenerate.Create(Where + 'il tipo «' + Member.Params[ParamIndex].TypeName + '» del parametro «'
          + Member.Params[ParamIndex].Name + '» non è ammesso (interi, Boolean, string, Double, TDate, TTime, TDateTime, TInstant, tipi enumerati e classi del sito)');
    end;
    if Member.Kind <> mkProcedure then
    begin
      Member.ValueKind := KindOfType(Classes, Member.TypeName);
      if (Member.Kind = mkProperty) and (ListItemType(Member.TypeName) <> '') then
      begin
        Item := FindClass(Classes, ListItemType(Member.TypeName));
        if (Item = nil) or not Item.IsBean then
          raise EGenerate.Create(Where + 'una lista può contenere solo oggetti di una classe del sito (TList<TClasse>)');
        Member.ValueKind := tipoLista;
      end;
      if Member.ValueKind = tipoNessuno then
        raise EGenerate.Create(Where + 'il tipo «' + Member.TypeName + '» non è ammesso (interi, Boolean, string, Double'
          + ', TDate, TTime, TDateTime, TInstant, tipi enumerati e classi del sito)');
      { ciò che una richiesta riempie è fatto solo di classi dichiarate per questo, a ogni livello }
      if IsNested(Member) and DescendsFromRequestData(Classes, Found)
        and not DescendsFromRequestData(Classes, FindClass(Classes, NestedClassName(Member))) then
        raise EGenerate.Create(Where + 'la classe «' + NestedClassName(Member) + '» non deriva da TPspRequestData: '
          + 'la richiesta ne riempirebbe ogni proprietà');
    end;
  end;
end;

{ Il valore dell'argomento Index, nel tipo del parametro. }
function ArgumentText(Param: TParam; Index: Int; const What: string): string;
var
  Tail: string;
begin
  Tail := '(Args, ' + IntToStr(Index) + ', ' + What + ')';
  case Param.Kind of
    tipoIntero: Result := Param.TypeName + '(PspBeanInteger' + Tail + ')';
    tipoBooleano: Result := 'PspBeanBoolean' + Tail;
    tipoTesto: Result := 'PspBeanText' + Tail;
    tipoReale: Result := 'PspBeanFloat' + Tail;
    tipoData, tipoOra, tipoDataOra, tipoIstante:
      Result := 'PspTo' + DateWord(Param.Kind) + '(Args[' + IntToStr(Index) + '], ' + What + ')';
    tipoEnum: Result := 'PspEnumOf_' + Param.TypeName + Tail;
  else
    Result := Param.TypeName + '(PspBeanInstance(Args, ' + IntToStr(Index) + ', ''' + Param.TypeName + ''', ' + What + '))';
  end;
end;

{ Expression, che ha il tipo Kind, come valore per la pagina. }
function ResultText(Kind: TValueKind; const TypeName, Expression: string): string;
begin
  case Kind of
    tipoIntero: Result := 'PspInteger(Int64(' + Expression + '))';
    tipoBooleano: Result := 'PspBoolean(' + Expression + ')';
    tipoTesto: Result := 'PspText(' + Expression + ')';
    tipoReale: Result := 'PspFloat(' + Expression + ')';
    tipoData, tipoOra, tipoDataOra, tipoIstante: Result := 'PspFrom' + DateWord(Kind) + '(' + Expression + ')';
    tipoEnum: Result := 'PspEnumValue_' + TypeName + '(' + Expression + ')';
  else
    Result := 'PspBeanResult(Bean, ' + Expression + ', ''' + TypeName + ''')';
  end;
end;

function DeclarationText(Member: TMember): string;
var
  Index: Int;
begin
  case Member.Kind of
    mkProcedure: Result := 'procedure ' + Member.Name;
    mkFunction: Result := 'function ' + Member.Name;
  else
    Result := 'property ' + Member.Name;
  end;
  if Member.Params.Count > 0 then
  begin
    Result := Result + '(';
    for Index := 0 to Member.Params.Count - 1 do
    begin
      if Index > 0 then
        Result := Result + '; ';
      { per le pagine un valore enumerato è il suo nome: un testo }
      if Member.Params[Index].Kind = tipoEnum then
        Result := Result + Member.Params[Index].Name + ': string'
      else
        Result := Result + Member.Params[Index].Name + ': ' + Member.Params[Index].TypeName;
    end;
    Result := Result + ')';
  end;
  if (Member.Kind <> mkProcedure) and (Member.ValueKind = tipoEnum) then
    Result := Result + ': string'
  else if Member.Kind <> mkProcedure then
    Result := Result + ': ' + Member.TypeName;
  if Member.Kind = mkProperty then
  begin
    Result := Result + ' read';
    if Member.Writable then
      Result := Result + ' write';
  end;
  Result := Result + ';';
end;

function ClassText(Classes: TList<TBeanClass>; Found: TBeanClass): string;
var
  Members: TList<TMember>;
  Member: TMember;
  Index, ParamIndex: Int;
  Names, What, Call, Declarations: string;
  Everything, Nested, Stored, HiddenNested: TList<TMember>;
  ShownNested: Int;
  NestedLines, Children, Setters, Counts, Items, Adders, Cast, ItemClass, Lower: string;
  StoredLines, StoredGetters, StoredSetters, EnumNames: string;
  Assigned: TParam;
begin
  Everything := AllMembers(Classes, Found);
  Stored := AllStored(Classes, Found);
  { le proprietà di un tipo enumerato, mostrate o solo conservate: chi conserva l'oggetto vuole saperlo }
  EnumNames := '';
  for Index := 0 to Everything.Count - 1 do
    if (Everything[Index].Kind = mkProperty) and (Everything[Index].ValueKind = tipoEnum) then
      EnumNames := EnumNames + LowerCase(Everything[Index].Name) + ' ';
  for Index := 0 to Stored.Count - 1 do
    if Stored[Index].ValueKind = tipoEnum then
      EnumNames := EnumNames + LowerCase(Stored[Index].Name) + ' ';
  StoredLines := '';
  StoredGetters := '';
  StoredSetters := '';
  for Index := 0 to Stored.Count - 1 do
  begin
    Member := Stored[Index];
    What := '''' + Found.Name + '.' + Member.Name + '''';
    Assigned := TParam.Create();
    Assigned.Name := 'Value';
    Assigned.TypeName := Member.TypeName;
    Assigned.Kind := Member.ValueKind;
    StoredLines := StoredLines + '    + ''' + DeclarationText(Member) + ''' + #10' + LineEnd;
    StoredGetters := StoredGetters + '    ''' + LowerCase(Member.Name) + ''': Result := '
      + ResultText(Member.ValueKind, Member.TypeName, Found.Name + '(Bean).' + Member.Name) + ';' + LineEnd;
    StoredSetters := StoredSetters + '    ''' + LowerCase(Member.Name) + ''': ' + Found.Name + '(Bean).' + Member.Name + ' := '
      + ArgumentText(Assigned, 0, What) + ';' + LineEnd;
  end;
  Members := TList<TMember>.Create();
  Nested := TList<TMember>.Create();
  for Index := 0 to Everything.Count - 1 do
    if IsNested(Everything[Index]) then
      Nested.Add(Everything[Index])
    else
      Members.Add(Everything[Index]);
  { dopo quelle published, quelle della sezione public: descritte allo stesso modo, ma «hidden» }
  ShownNested := Nested.Count;
  HiddenNested := AllStoredNested(Classes, Found);
  for Index := 0 to HiddenNested.Count - 1 do
    Nested.Add(HiddenNested[Index]);
  NestedLines := '';
  Children := '';
  Setters := '';
  Counts := '';
  Items := '';
  Adders := '';
  Cast := Found.Name + '(Bean).';
  for Index := 0 to Nested.Count - 1 do
  begin
    Member := Nested[Index];
    ItemClass := NestedClassName(Member);
    Lower := LowerCase(Member.Name);
    if Member.ValueKind = tipoLista then
    begin
      NestedLines := NestedLines + '    + ''' + Member.Name + '=list:' + ItemClass;
      Counts := Counts + '  if (Name = ''' + Lower + ''') and (' + Cast + Member.Name + ' <> nil) then' + LineEnd
        + '    Result := ' + Cast + Member.Name + '.Count;' + LineEnd;
      Items := Items + '  if Name = ''' + Lower + ''' then' + LineEnd
        + '    Result := ' + Cast + Member.Name + '[Index];' + LineEnd;
      if Member.Writable then
        Adders := Adders + '  if Name = ''' + Lower + ''' then' + LineEnd
          + '  begin' + LineEnd
          + '    if ' + Cast + Member.Name + ' = nil then' + LineEnd
          + '      ' + Cast + Member.Name + ' := TList<' + ItemClass + '>.Create();' + LineEnd
          + '    ' + Cast + Member.Name + '.Add(' + ItemClass + '(Value));' + LineEnd
          + '  end;' + LineEnd;
    end
    else
    begin
      NestedLines := NestedLines + '    + ''' + Member.Name + '=object:' + ItemClass;
      Children := Children + '  if Name = ''' + Lower + ''' then' + LineEnd
        + '    Result := ' + Cast + Member.Name + ';' + LineEnd;
      if Member.Writable then
        Setters := Setters + '  if Name = ''' + Lower + ''' then' + LineEnd
          + '    ' + Cast + Member.Name + ' := ' + ItemClass + '(Value);' + LineEnd;
    end;
    if Member.Writable then
      NestedLines := NestedLines + ' write';
    if Index >= ShownNested then
      NestedLines := NestedLines + ' hidden';
    NestedLines := NestedLines + ''' + #10' + LineEnd;
  end;
  Names := ' ';
  Declarations := '';
  for Index := 0 to Members.Count - 1 do
  begin
    Names := Names + LowerCase(Members[Index].Name) + ' ';
    Declarations := Declarations + '    + ''' + DeclarationText(Members[Index]) + ''' + #10' + LineEnd;
  end;
  Result := 'type' + LineEnd
    + '  ' + Found.Name + '_Object = class(TPspBeanObject)' + LineEnd
    + '  public' + LineEnd
    + '    function HasMember(const Member: string): Boolean; override;' + LineEnd
    + '    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;' + LineEnd
    + '  end;' + LineEnd + LineEnd
    + '  ' + Found.Name + '_Class = class(TPspBeanClass)' + LineEnd
    + '  public' + LineEnd
    + '    function TypeName: string; override;' + LineEnd
    + '    function NewBean: TPspBean; override;' + LineEnd
    + '    function Wrap(Bean: TPspBean): TPspBeanObject; override;' + LineEnd
    + '    function Declarations: string; override;' + LineEnd;
  if EnumNames <> '' then
    Result := Result + '    function Enums: string; override;' + LineEnd;
  if Nested.Count > 0 then
    Result := Result
      + '    function Nested: string; override;' + LineEnd
      + '    function Child(Bean: TPspBean; const Name: string): TPspBean; override;' + LineEnd
      + '    procedure SetChild(Bean: TPspBean; const Name: string; Value: TPspBean); override;' + LineEnd
      + '    function ItemCount(Bean: TPspBean; const Name: string): Int; override;' + LineEnd
      + '    function Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean; override;' + LineEnd
      + '    procedure AddItem(Bean: TPspBean; const Name: string; Value: TPspBean); override;' + LineEnd;
  if Stored.Count > 0 then
    Result := Result
      + '    function Stored: string; override;' + LineEnd
      + '    function StoredGet(Bean: TPspBean; const Name: string): TPspValue; override;' + LineEnd
      + '    procedure StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>); override;' + LineEnd;
  Result := Result
    + '  end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Object.HasMember(const Member: string): Boolean;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := Pos('' '' + Member + '' '', ''' + Names + ''') >= 0;' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;' + LineEnd
    + 'var' + LineEnd
    + '  Target: ' + Found.Name + ';' + LineEnd
    + 'begin' + LineEnd
    + '  Result := PspNone();' + LineEnd
    + '  Target := ' + Found.Name + '(Bean);' + LineEnd
    + '  case Member of' + LineEnd;
  for Index := 0 to Members.Count - 1 do
  begin
    Member := Members[Index];
    What := '''' + Found.Name + '.' + Member.Name + '''';
    Result := Result + '    ''' + LowerCase(Member.Name) + ''':' + LineEnd;
    if Member.Kind = mkProperty then
    begin
      if Member.Writable then
      begin
        { il valore assegnato è l'unico argomento, e ha il tipo della proprietà }
        Member.Params.Clear();
        Member.Params.Add(TParam.Create());
        Member.Params[0].Name := 'Value';
        Member.Params[0].TypeName := Member.TypeName;
        Member.Params[0].Kind := Member.ValueKind;
        Result := Result
          + '      if IsAssignment then' + LineEnd
          + '      begin' + LineEnd
          + '        PspBeanNeedCount(Args, 1, ' + What + ');' + LineEnd
          + '        Target.' + Member.Name + ' := ' + ArgumentText(Member.Params[0], 0, What) + ';' + LineEnd
          + '      end' + LineEnd
          + '      else' + LineEnd
          + '      begin' + LineEnd
          + '        PspBeanNeedCount(Args, 0, ' + What + ');' + LineEnd
          + '        Result := ' + ResultText(Member.ValueKind, Member.TypeName, 'Target.' + Member.Name) + ';' + LineEnd
          + '      end;' + LineEnd;
        Member.Params.Clear();
      end
      else
        Result := Result
          + '      begin' + LineEnd
          + '        PspBeanReadOnly(IsAssignment, ' + What + ');' + LineEnd
          + '        PspBeanNeedCount(Args, 0, ' + What + ');' + LineEnd
          + '        Result := ' + ResultText(Member.ValueKind, Member.TypeName, 'Target.' + Member.Name) + ';' + LineEnd
          + '      end;' + LineEnd;
    end
    else
    begin
      Call := 'Target.' + Member.Name + '(';
      for ParamIndex := 0 to Member.Params.Count - 1 do
      begin
        if ParamIndex > 0 then
          Call := Call + ', ';
        Call := Call + ArgumentText(Member.Params[ParamIndex], ParamIndex, What);
      end;
      Call := Call + ')';
      if Member.Kind = mkFunction then
        Call := 'Result := ' + ResultText(Member.ValueKind, Member.TypeName, Call);
      Result := Result
        + '      begin' + LineEnd
        + '        PspBeanReadOnly(IsAssignment, ' + What + ');' + LineEnd
        + '        PspBeanNeedCount(Args, ' + IntToStr(Member.Params.Count) + ', ' + What + ');' + LineEnd
        + '        ' + Call + ';' + LineEnd
        + '      end;' + LineEnd;
    end;
  end;
  Result := Result
    + '  else' + LineEnd
    + '    PspBeanNoMember(''' + Found.Name + ''', Member);' + LineEnd
    + '  end;' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Class.TypeName: string;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ''' + Found.Name + ''';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Class.NewBean: TPspBean;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ' + Found.Name + '.Create();' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Class.Wrap(Bean: TPspBean): TPspBeanObject;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ' + Found.Name + '_Object.Create();' + LineEnd
    + '  Result.Bean := Bean;' + LineEnd
    + '  Result.TypeName := ''' + Found.Name + ''';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Class.Declarations: string;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ''''' + LineEnd
    + Declarations
    + '    ;' + LineEnd
    + 'end;' + LineEnd + LineEnd;
  if Nested.Count > 0 then
    Result := Result
      + 'function ' + Found.Name + '_Class.Nested: string;' + LineEnd
      + 'begin' + LineEnd
      + '  Result := ''''' + LineEnd
      + NestedLines
      + '    ;' + LineEnd
      + 'end;' + LineEnd + LineEnd
      + 'function ' + Found.Name + '_Class.Child(Bean: TPspBean; const Name: string): TPspBean;' + LineEnd
      + 'begin' + LineEnd
      + '  Result := nil;' + LineEnd
      + Children
      + 'end;' + LineEnd + LineEnd
      + 'procedure ' + Found.Name + '_Class.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);' + LineEnd
      + 'begin' + LineEnd
      + Setters
      + 'end;' + LineEnd + LineEnd
      + 'function ' + Found.Name + '_Class.ItemCount(Bean: TPspBean; const Name: string): Int;' + LineEnd
      + 'begin' + LineEnd
      + '  Result := 0;' + LineEnd
      + Counts
      + 'end;' + LineEnd + LineEnd
      + 'function ' + Found.Name + '_Class.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;' + LineEnd
      + 'begin' + LineEnd
      + '  Result := nil;' + LineEnd
      + Items
      + 'end;' + LineEnd + LineEnd
      + 'procedure ' + Found.Name + '_Class.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);' + LineEnd
      + 'begin' + LineEnd
      + Adders
      + 'end;' + LineEnd + LineEnd;  if EnumNames <> '' then
    Result := Result
      + 'function ' + Found.Name + '_Class.Enums: string;' + LineEnd
      + 'begin' + LineEnd
      + '  Result := '' ' + EnumNames + ''';' + LineEnd
      + 'end;' + LineEnd + LineEnd;
  if Stored.Count > 0 then
    Result := Result
      + 'function ' + Found.Name + '_Class.Stored: string;' + LineEnd
      + 'begin' + LineEnd
      + '  Result := ''''' + LineEnd
      + StoredLines
      + '    ;' + LineEnd
      + 'end;' + LineEnd + LineEnd
      + 'function ' + Found.Name + '_Class.StoredGet(Bean: TPspBean; const Name: string): TPspValue;' + LineEnd
      + 'begin' + LineEnd
      + '  Result := PspNone();' + LineEnd
      + '  case Name of' + LineEnd
      + StoredGetters
      + '  else' + LineEnd
      + '    PspBeanNoMember(''' + Found.Name + ''', Name);' + LineEnd
      + '  end;' + LineEnd
      + 'end;' + LineEnd + LineEnd
      + 'procedure ' + Found.Name + '_Class.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);' + LineEnd
      + 'begin' + LineEnd
      + '  case Name of' + LineEnd
      + StoredSetters
      + '  else' + LineEnd
      + '    PspBeanNoMember(''' + Found.Name + ''', Name);' + LineEnd
      + '  end;' + LineEnd
      + 'end;' + LineEnd + LineEnd;
end;

{ Le due funzioni di un tipo enumerato nell'unità generata. Sono le uniche a chiederne i nomi. }
function EnumText(const TypeName: string): string;
begin
  Result := 'function PspEnumValue_' + TypeName + '(Value: ' + TypeName + '): TPspValue;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := PspEnumValue(' + TypeName + '.NameOf(Value), Ord(Value));' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function PspEnumOf_' + TypeName + '(Args: TList<TPspValue>; Index: Int; const What: string): ' + TypeName + ';' + LineEnd
    + 'var' + LineEnd
    + '  Number: Int64;' + LineEnd
    + '  Name: string;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := Low(' + TypeName + ');' + LineEnd
    + '  if PspEnumGiven(Args, Index, What, Name, Number) then' + LineEnd
    + '  begin' + LineEnd
    + '    Result := ' + TypeName + '(Number);' + LineEnd
    + '    if PspEnumValue_' + TypeName + '(Result).Text = '''' then' + LineEnd
    + '      PspEnumRefused(What, IntToStr(Number), ''' + TypeName + ''');' + LineEnd
    + '  end' + LineEnd
    + '  else if (Name <> '''') and not ' + TypeName + '.TryFromName(Name, Result) then' + LineEnd
    + '    PspEnumRefused(What, Name, ''' + TypeName + ''');' + LineEnd
    + 'end;' + LineEnd + LineEnd;
end;

{ Le azioni di un controller: i metodi published, suoi ed ereditati. Devono essere procedure. }
procedure CheckActions(Classes: TList<TBeanClass>; Found: TBeanClass);
var
  Index, ParamIndex: Int;
  Member: TMember;
  Where: string;
begin
  for Index := 0 to Found.Members.Count - 1 do
  begin
    Member := Found.Members[Index];
    Where := Found.FileName + ': ' + Found.Name + '.' + Member.Name + ': ';
    { una proprietà published non è un'azione: la riempie il file del sito (WiringText) }
    if Member.Kind = mkProperty then
      Continue;
    if Member.Kind <> mkProcedure then
      raise EGenerate.Create(Where + 'nella sezione published di un controller stanno le azioni, che sono procedure, '
        + 'e le proprietà che il file del sito riempie');
    { i parametri si riempiono dalla richiesta, per nome: solo tipi che un testo può dare }
    for ParamIndex := 0 to Member.Params.Count - 1 do
    begin
      Member.Params[ParamIndex].Kind := KindOfType(Classes, Member.Params[ParamIndex].TypeName);
      if (Member.Params[ParamIndex].Kind = tipoNessuno) or (Member.Params[ParamIndex].Kind = tipoEnum) then
        raise EGenerate.Create(Where + 'il tipo «' + Member.Params[ParamIndex].TypeName + '» del parametro «'
          + Member.Params[ParamIndex].Name + '» non è ammesso in un''azione (interi, Boolean, string, Float64, TDate, TTime, TDateTime, '
          + 'oppure una classe che deriva da TPspRequestData, descritta al generatore)');
      if Member.Params[ParamIndex].Kind = tipoIstante then
        raise EGenerate.Create(Where + 'il parametro «' + Member.Params[ParamIndex].Name + '» è un TInstant: una richiesta '
          + 'porta date e ore scritte (TDate, TTime, TDateTime), non un punto nel tempo');
      { una classe arriva intera, con ogni proprietà scrivibile riempita dalla richiesta: dev'essere
        nata per questo, non il modello che si salva nella base di dati }
      if (Member.Params[ParamIndex].Kind = tipoOggetto)
        and not DescendsFromRequestData(Classes, FindClass(Classes, Member.Params[ParamIndex].TypeName)) then
        raise EGenerate.Create(Where + 'la classe «' + Member.Params[ParamIndex].TypeName + '» del parametro «'
          + Member.Params[ParamIndex].Name + '» non deriva da TPspRequestData: la richiesta ne riempirebbe ogni '
          + 'proprietà scrivibile, anche quelle che il modulo non mostra. Come argomento va una classe fatta '
          + 'per il modulo, con solo i campi che chi invia può decidere');
    end;
  end;
end;

{ L'argomento di un'azione, letto dalla richiesta col nome del parametro. }
function ActionArgumentText(Param: TParam): string;
var
  Tail: string;
begin
  Tail := '(Controller, ''' + Param.Name + ''')';
  case Param.Kind of
    tipoIntero: Result := Param.TypeName + '(PspActionInteger' + Tail + ')';
    tipoBooleano: Result := 'PspActionBoolean' + Tail;
    tipoReale: Result := 'PspActionFloat' + Tail;
    tipoData, tipoOra, tipoDataOra: Result := 'PspAction' + DateWord(Param.Kind) + Tail;
    tipoOggetto: Result := Param.TypeName + '(PspActionObject(Controller, ' + Param.TypeName + '.Create()))';
  else
    Result := 'PspActionText' + Tail;
  end;
end;

{ La classe che sa chiamare per nome le azioni di un controller. }
{ Le azioni di un controller: le sue procedure published, anche ereditate. }
function ActionMembers(Classes: TList<TBeanClass>; Found: TBeanClass): TList<TMember>;
var
  Members: TList<TMember>;
  Index: Int;
begin
  Result := TList<TMember>.Create();
  Members := AllMembers(Classes, Found);
  for Index := 0 to Members.Count - 1 do
    if Members[Index].Kind = mkProcedure then
      Result.Add(Members[Index]);
end;

{ Per il file del sito: come creare un oggetto della classe e riempirne per nome le proprietà
  published scrivibili (anche ereditate). Un valore (testo, intero, Boolean, reale) si scrive nel
  file; un oggetto è un DAO o un servizio dichiarato lì. }
{ I metodi [Transactional] di una classe, compresi quelli ereditati da un'altra classe del sito:
  l'attributo vale anche per chi deriva (e per chi ridefinisce il metodo senza ripeterlo). }
function AllTransactional(Classes: TList<TBeanClass>; Found: TBeanClass): TList<TTransactional>;
var
  Current: TBeanClass;
  Steps, Index, Other: Int;
  Known: Boolean;
begin
  Result := TList<TTransactional>.Create();
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    for Index := 0 to Current.Transactional.Count - 1 do
    begin
      Known := False;
      for Other := 0 to Result.Count - 1 do
        if LowerCase(Result[Other].Name) = LowerCase(Current.Transactional[Index].Name) then
          Known := True;
      if not Known then
        Result.Add(Current.Transactional[Index]);
    end;
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
end;

{ La sottoclasse che apre le transazioni: TClasse_Transactional ridefinisce ogni metodo
  [Transactional] e lo chiama dentro PspTransactionEnter … Leave (pspdao). È lei che il file del
  sito crea (TClasse_Create, qui sotto). '' se la classe non ha metodi così. }
function TransactionalText(Classes: TList<TBeanClass>; Found: TBeanClass): string;
var
  Methods: TList<TTransactional>;
  Method: TTransactional;
  Index: Int;
  Section, Keyword, Tail, Declarations, Bodies, Database, Call: string;
begin
  Result := '';
  Methods := AllTransactional(Classes, Found);
  if Methods.Count = 0 then
    Exit;
  { un DAO sa su quale base lavora; un servizio usa l'unica del sito }
  if Found.Role = 'dao' then
    Database := 'Self.TransactionDatabase()'
  else
    Database := '''''';
  Declarations := '';
  Bodies := '';
  Section := '';
  for Index := 0 to Methods.Count - 1 do
  begin
    Method := Methods[Index];
    if Method.Section <> Section then
    begin
      Section := Method.Section;
      Declarations := Declarations + '  ' + Section + LineEnd;
    end;
    Call := 'inherited ' + Method.Name + '(' + Method.Arguments + ')';
    Keyword := 'procedure ';
    Tail := Method.Name + Method.ParamsText;
    if Method.ResultType <> '' then
    begin
      Keyword := 'function ';
      Tail := Tail + ': ' + Method.ResultType;
      Call := 'Result := ' + Call;
    end;
    Declarations := Declarations + '    ' + Keyword + Tail + '; override;' + LineEnd;
    Bodies := Bodies
      + Keyword + Found.Name + '_Transactional.' + Tail + ';' + LineEnd
      + 'var' + LineEnd
      + '  Scope_: TPspTransactionScope;' + LineEnd
      + 'begin' + LineEnd
      + '  Scope_ := nil;' + LineEnd
      + '  try' + LineEnd
      + '    Scope_ := PspTransactionEnter(Self.Db(), ' + Database + ', ''' + Method.Owner + '.' + Method.Name + ''', '''
      + Method.Options + ''');' + LineEnd
      + '    ' + Call + ';' + LineEnd
      + '    PspTransactionLeave(Scope_);' + LineEnd
      + '  except' + LineEnd
      + '    on Error_: Exception do' + LineEnd
      + '    begin' + LineEnd
      + '      PspTransactionFail(Scope_, Error_);' + LineEnd
      + '      raise;' + LineEnd
      + '    end;' + LineEnd
      + '  end;' + LineEnd
      + 'end;' + LineEnd + LineEnd;
  end;
  Result := 'type' + LineEnd
    + '  ' + Found.Name + '_Transactional = class(' + Found.Name + ')' + LineEnd
    + Declarations
    + '  end;' + LineEnd + LineEnd
    + Bodies;
end;

function WiringText(Classes: TList<TBeanClass>; Found: TBeanClass): string;
var
  Members: TList<TMember>;
  Member: TMember;
  Current, PropertyClass: TBeanClass;
  Index, Steps, PropertyNumber: Int;
  Lineage, Properties, References, Values, Where, KindName, ClassReference, NewText: string;
begin
  Lineage := ' ';
  Current := Found;
  Steps := 0;
  while (Current <> nil) and (Steps < 50) do
  begin
    Lineage := Lineage + LowerCase(Current.Name) + ' ';
    if FindClass(Classes, Current.Parent) = nil then
      Lineage := Lineage + LowerCase(Current.Parent) + ' ';
    Current := FindClass(Classes, Current.Parent);
    Steps := Steps + 1;
  end;
  Properties := '';
  PropertyNumber := 0;
  References := '';
  Values := '';
  Members := AllMembers(Classes, Found);
  for Index := 0 to Members.Count - 1 do
  begin
    Member := Members[Index];
    if (Member.Kind <> mkProperty) or not Member.Writable then
      Continue;
    Where := Found.FileName + ': ' + Found.Name + '.' + Member.Name + ': ';
    case KindOfType(Classes, Member.TypeName) of
      tipoTesto:
        begin
          KindName := 'text';
          Values := Values + '    ''' + LowerCase(Member.Name) + ''': ' + Found.Name + '(Target).' + Member.Name
            + ' := Text;' + LineEnd;
        end;
      tipoIntero:
        begin
          KindName := 'integer';
          Values := Values + '    ''' + LowerCase(Member.Name) + ''': ' + Found.Name + '(Target).' + Member.Name
            + ' := ' + Member.TypeName + '(PspWiringInteger(Text));' + LineEnd;
        end;
      tipoBooleano:
        begin
          KindName := 'boolean';
          Values := Values + '    ''' + LowerCase(Member.Name) + ''': ' + Found.Name + '(Target).' + Member.Name
            + ' := PspWiringBoolean(Text);' + LineEnd;
        end;
      tipoReale:
        begin
          KindName := 'float';
          Values := Values + '    ''' + LowerCase(Member.Name) + ''': ' + Found.Name + '(Target).' + Member.Name
            + ' := PspWiringFloat(Text);' + LineEnd;
        end;
    else
      begin
        PropertyClass := FindClass(Classes, Member.TypeName);
        if (PropertyClass = nil) or ((PropertyClass.Role <> 'dao') and (PropertyClass.Role <> 'service')) then
          raise EGenerate.Create(Where + 'il tipo «' + Member.TypeName + '» non è ammesso in una proprietà che il file '
            + 'del sito riempie: un testo, un intero, un Boolean, un Float64, oppure un DAO o un servizio (una classe '
            + 'che deriva da TPspDao o da TPspService, descritta al generatore)');
        KindName := 'object:' + PropertyClass.Name;
        References := References + '    ' + IntToStr(PropertyNumber) + ': ' + Found.Name + '(Target).' + Member.Name
          + ' := ' + PropertyClass.Name + '(Value);' + LineEnd;
      end;
    end;
    Properties := Properties + '''' + Member.Name + '=' + KindName + ''' + #10 + ';
    PropertyNumber := PropertyNumber + 1;
  end;
  ClassReference := '';
  KindName := 'wkService';
  NewText := Found.Name + '.Create()';
  if Found.Role = 'controller' then
  begin
    KindName := 'wkController';
    ClassReference := 'ControllerClass: TPspControllerClass';
  end
  else if Found.Role = 'interceptor' then
  begin
    KindName := 'wkInterceptor';
    ClassReference := 'InterceptorClass: TPspInterceptorClass';
  end
  else if Found.Role = 'errorhandler' then
  begin
    KindName := 'wkErrorHandler';
    ClassReference := 'ErrorHandlerClass: TPspErrorHandlerClass';
  end
  else if Found.Role = 'dao' then
  begin
    KindName := 'wkDao';
    NewText := Found.Name + '.Create(Session)';
  end;
  { una classe con metodi [Transactional] nasce dalla sottoclasse che apre le transazioni }
  if AllTransactional(Classes, Found).Count > 0 then
    NewText := Found.Name + '_Transactional' + Copy(NewText, Length(Found.Name), Length(NewText) - Length(Found.Name));
  { due funzioni semplici, che il registro chiama a ogni richiesta tramite il loro indirizzo: un
    oggetto nuovo, e l'oggetto Value nella proprietà che in Properties ha il posto Index }
  Result := TransactionalText(Classes, Found)
    + 'function ' + Found.Name + '_Create(Session: TPspDbSession): TObject;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ' + NewText + ';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'procedure ' + Found.Name + '_Assign(Target, Value: TObject; Index: Int);' + LineEnd
    + 'begin' + LineEnd;
  if References <> '' then
    Result := Result
      + '  case Index of' + LineEnd
      + References
      + '  end;' + LineEnd;
  Result := Result
    + 'end;' + LineEnd + LineEnd
    + 'type' + LineEnd
    + '  ' + Found.Name + '_Wiring = class(TPspWiring)' + LineEnd
    + '  public' + LineEnd
    + '    function TypeName: string; override;' + LineEnd
    + '    function Kind: TPspWiringKind; override;' + LineEnd
    + '    function Lineage: string; override;' + LineEnd
    + '    function Properties: string; override;' + LineEnd
    + '    function Creator: TPspCreateFunction; override;' + LineEnd
    + '    function Setter: TPspAssignProcedure; override;' + LineEnd
    + '    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;' + LineEnd;
  if ClassReference <> '' then
    Result := Result + '    function ' + ClassReference + '; override;' + LineEnd;
  Result := Result
    + '  end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Wiring.TypeName: string;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ''' + Found.Name + ''';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Wiring.Kind: TPspWiringKind;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ' + KindName + ';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Wiring.Lineage: string;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ''' + Lineage + ''';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Wiring.Properties: string;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ' + Properties + ''''';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Wiring.Creator: TPspCreateFunction;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := @' + Found.Name + '_Create;' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Wiring.Setter: TPspAssignProcedure;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := @' + Found.Name + '_Assign;' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;' + LineEnd
    + 'begin' + LineEnd;
  if Values = '' then
    Result := Result + '  Result := False;' + LineEnd
  else
    Result := Result
      + '  Result := True;' + LineEnd
      + '  case Name of' + LineEnd
      + Values
      + '  else' + LineEnd
      + '    Result := False;' + LineEnd
      + '  end;' + LineEnd;
  Result := Result + 'end;' + LineEnd + LineEnd;
  if ClassReference <> '' then
    Result := Result
      + 'function ' + Found.Name + '_Wiring.' + ClassReference + ';' + LineEnd
      + 'begin' + LineEnd
      + '  Result := ' + Found.Name + ';' + LineEnd
      + 'end;' + LineEnd + LineEnd;
end;

function ActionsText(Classes: TList<TBeanClass>; Found: TBeanClass): string;
var
  Members: TList<TMember>;
  Index, ParamIndex: Int;
  Names, Call: string;
begin
  Members := ActionMembers(Classes, Found);
  Names := ' ';
  for Index := 0 to Members.Count - 1 do
    Names := Names + LowerCase(Members[Index].Name) + ' ';
  Result := 'type' + LineEnd
    + '  ' + Found.Name + '_Actions = class(TPspActionSet)' + LineEnd
    + '  public' + LineEnd
    + '    function TypeName: string; override;' + LineEnd
    + '    function NewController: TPspController; override;' + LineEnd
    + '    function HasAction(const Action: string): Boolean; override;' + LineEnd
    + '    procedure Call(Controller: TPspController; const Action: string); override;' + LineEnd
    + '  end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Actions.TypeName: string;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ''' + Found.Name + ''';' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Actions.NewController: TPspController;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := ' + Found.Name + '.Create();' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'function ' + Found.Name + '_Actions.HasAction(const Action: string): Boolean;' + LineEnd
    + 'begin' + LineEnd
    + '  Result := (Pos('' '', Action) < 0) and (Pos('' '' + Action + '' '', ''' + Names + ''') >= 0);' + LineEnd
    + 'end;' + LineEnd + LineEnd
    + 'procedure ' + Found.Name + '_Actions.Call(Controller: TPspController; const Action: string);' + LineEnd
    + 'var' + LineEnd
    + '  Target: ' + Found.Name + ';' + LineEnd
    + 'begin' + LineEnd
    + '  Target := ' + Found.Name + '(Controller);' + LineEnd
    + '  case Action of' + LineEnd;
  for Index := 0 to Members.Count - 1 do
  begin
    Call := '';
    for ParamIndex := 0 to Members[Index].Params.Count - 1 do
    begin
      if ParamIndex > 0 then
        Call := Call + ', ';
      Call := Call + ActionArgumentText(Members[Index].Params[ParamIndex]);
    end;
    Result := Result
      + '    ''' + LowerCase(Members[Index].Name) + ''':' + LineEnd
      + '      Target.' + Members[Index].Name + '(' + Call + ');' + LineEnd;
  end;
  Result := Result
    + '  else' + LineEnd
    + '    PspBeanNoMember(''' + Found.Name + ''', Action);' + LineEnd
    + '  end;' + LineEnd
    + 'end;' + LineEnd + LineEnd;
end;

function PspGenerateBeans(Sources: TList<TPspBeanSource>; const UnitName: string; out Output, Problem: string): Boolean;
var
  Classes: TList<TBeanClass>;
  Units: TList<String>;
  Reader: TReader;
  Index, Other, Count, Position: Int;
  Body, Uses_, Setup, Wanted, Fixed: string;
  Items: TList<TToken>;
  AnyTransactional: Boolean;
begin
  Result := False;
  Output := '';
  Problem := '';
  Classes := TList<TBeanClass>.Create();
  Units := TList<String>.Create();
  try
    for Index := 0 to Sources.Count - 1 do
    begin
      Reader := TReader.Create();
      Reader.Items := Tokens(Sources[Index].Text);
      Reader.Position := 0;
      Reader.FileName := Sources[Index].FileName;
      Reader.Classes := Classes;
      Count := Classes.Count;
      Reader.ReadUnit(False);
      for Other := Count to Classes.Count - 1 do
        if FindClass(Classes, Classes[Other].Name) <> Classes[Other] then
          raise EGenerate.Create(Sources[Index].FileName + ': la classe ' + Classes[Other].Name + ' è dichiarata anche in '
            + FindClass(Classes, Classes[Other].Name).FileName);
    end;
    for Index := 0 to Classes.Count - 1 do
    begin
      Classes[Index].IsBean := DescendsFromBean(Classes, Classes[Index]);
      Classes[Index].IsController := DescendsFromController(Classes, Classes[Index]);
      Classes[Index].Role := RoleOf(Classes, Classes[Index]);
    end;
    for Index := 0 to Sources.Count - 1 do
    begin
      Reader := TReader.Create();
      Reader.Items := Tokens(Sources[Index].Text);
      Reader.Position := 0;
      Reader.FileName := Sources[Index].FileName;
      Reader.Classes := Classes;
      Reader.ReadUnit(True);
    end;
    { una classe con metodi [Transactional] creata a mano è la classe com'è scritta, senza la
      sottoclasse che apre le transazioni: i suoi metodi girerebbero senza, e nessuno avviserebbe }
    AnyTransactional := False;
    for Index := 0 to Classes.Count - 1 do
      if AllTransactional(Classes, Classes[Index]).Count > 0 then
      begin
        AnyTransactional := True;
        Wanted := LowerCase(Classes[Index].Name) + '.create';
        for Other := 0 to Sources.Count - 1 do
        begin
          Items := Tokens(Sources[Other].Text);
          for Position := 0 to Items.Count - 1 do
            if (Items[Position].Kind = tkWord) and (Items[Position].Value = Wanted) then
              raise EGenerate.Create(Sources[Other].FileName + ': ' + Classes[Index].Name + '.Create: la classe ha metodi '
                + '[Transactional], e la transazione la apre solo l''oggetto che crea il file del sito (<bean>): creato '
                + 'a mano girerebbe senza. Fattelo consegnare in una proprietà published');
        end;
      end;
    Body := '';
    Setup := '';
    Count := 0;
    for Index := 0 to Classes.Count - 1 do
      if Classes[Index].IsBean then
      begin
        CheckTypes(Classes, Classes[Index]);
        Count := Count + 1;
      end;
    for Index := 0 to Classes.Count - 1 do
      if Classes[Index].IsBean then
      begin
        Body := Body + ClassText(Classes, Classes[Index]);
        Setup := Setup + '  PspBeans().Provide(' + Classes[Index].Name + '_Class.Create());' + LineEnd;
      end;
    { i controller che hanno azioni (anche solo ereditate): gli altri restano come sono, con Get e Post }
    for Index := 0 to Classes.Count - 1 do
      if Classes[Index].IsController then
      begin
        CheckActions(Classes, Classes[Index]);
        Classes[Index].IsController := ActionMembers(Classes, Classes[Index]).Count > 0;
      end;
    for Index := 0 to Classes.Count - 1 do
      if Classes[Index].IsController then
      begin
        Count := Count + 1;
        Body := Body + ActionsText(Classes, Classes[Index]);
        Setup := Setup + '  PspBeans().ProvideActions(' + Classes[Index].Name + '_Actions.Create());' + LineEnd;
      end;
    { per il file del sito: controller, intercettori, classe degli errori, DAO e servizi }
    for Index := 0 to Classes.Count - 1 do
      if Classes[Index].Role <> '' then
      begin
        Count := Count + 1;
        Body := Body + WiringText(Classes, Classes[Index]);
        Setup := Setup + '  PspBeans().ProvideWiring(' + Classes[Index].Name + '_Wiring.Create());' + LineEnd;
      end;
    if Count = 0 then
      raise EGenerate.Create('nessuna classe che derivi da TPspBean nella parte interface delle unità date');
    { per ogni tipo enumerato che una classe usa: dal valore al nome (col numero accanto, per chi
      conserva per numero) e ritorno, da un nome o da un numero }
    Fixed := '';
    for Index := 0 to Classes.Count - 1 do
      if Classes[Index].IsEnum and Classes[Index].EnumUsed then
        Fixed := Fixed + EnumText(Classes[Index].Name);
    if (Fixed <> '') and (Pos('.', UnitName) >= 0) then
      raise EGenerate.Create('l''unità ' + UnitName + ' ha un punto nel nome e una classe usa un tipo enumerato: '
        + 'Blaise sbaglia i nomi di un''enumerazione chiesti da un''unità così; serve un nome senza punti');
    Body := Fixed + Body;
    Uses_ := '';
    for Index := 0 to Classes.Count - 1 do
      if Classes[Index].IsBean or Classes[Index].IsController or (Classes[Index].Role <> '')
        or (Classes[Index].IsEnum and Classes[Index].EnumUsed) then
      begin
        Count := 0;
        for Other := 0 to Units.Count - 1 do
          if LowerCase(Units[Other]) = LowerCase(Classes[Index].UnitName) then
            Count := 1;
        if Count = 0 then
        begin
          Units.Add(Classes[Index].UnitName);
          Uses_ := Uses_ + ', ' + Classes[Index].UnitName;
        end;
      end;
    { le sottoclasse dei metodi [Transactional] ricopiano le intestazioni: servono pspdao e le unità
      da cui l'unità della classe prende i suoi tipi }
    if AnyTransactional then
    begin
      Fixed := ' sysutils generics.collections dateutils pspscript pspdate pspdb pspbean ';
      Units.Add('pspdao');
      Uses_ := Uses_ + ', pspdao';
      for Index := 0 to Classes.Count - 1 do
        for Position := 0 to Classes[Index].UnitUses.Count - 1 do
        begin
          if Classes[Index].Transactional.Count = 0 then
            Break;
          Wanted := Classes[Index].UnitUses[Position];
          Count := 0;
          if Pos(' ' + LowerCase(Wanted) + ' ', Fixed) >= 0 then
            Count := 1;
          for Other := 0 to Units.Count - 1 do
            if LowerCase(Units[Other]) = LowerCase(Wanted) then
              Count := 1;
          if Count = 0 then
          begin
            Units.Add(Wanted);
            Uses_ := Uses_ + ', ' + Wanted;
          end;
        end;
    end;
    Output := '{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.' + LineEnd
      + '  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }' + LineEnd
      + 'unit ' + UnitName + ';' + LineEnd + LineEnd
      + 'interface' + LineEnd + LineEnd
      + 'implementation' + LineEnd + LineEnd
      + 'uses' + LineEnd
      + '  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean' + Uses_ + ';' + LineEnd + LineEnd
      + Body
      + 'initialization' + LineEnd
      + Setup + LineEnd
      + 'end.' + LineEnd;
    Result := True;
  except
    on E: EGenerate do
      Problem := E.Message;
  end;
end;

end.
