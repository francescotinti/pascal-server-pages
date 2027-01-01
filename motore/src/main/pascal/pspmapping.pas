{ Come una classe del sito sta in una tabella: la dichiarazione che la classe fa col metodo Mapping
  (o il file del sito, con <entity>), letta dal DAO generico (psporm.pas).

  Il lavoro lo fa la libreria pasbernate (pasbernate.mapping): qui restano i nomi con cui lo conosce
  il motore, e i testi italiani dei suoi messaggi (la libreria dà a ogni errore un codice e le sue
  parti, e il testo inglese; chi la ospita può dare i suoi: OrmUseTexts).

    procedure TCategoria.Mapping(Into: TPspMapping);
    begin
      Into.Table('categorie');
      Into.Database('bottega');
    end;

  Senza dipendenze dal motore. }
unit pspmapping;

interface

uses
  SysUtils, Generics.Collections, pasbernate.faults, pasbernate.mapping;

type
  { Un'associazione dichiarata e la dichiarazione di una classe: i tipi della libreria. }
  TPspAssociation = TOrmAssociation;
  TPspMapping = TOrmMapping;

  { I testi italiani dei messaggi della libreria, per codice. }
  TPspOrmTexts = class(TOrmTexts)
  private
    FByFault: TDictionary<string, string>;
  public
    constructor Create;
    function Compose(const Fault: string; Parts: TList<String>): string; override;
  end;

{ La dichiarazione del file del sito per una classe ('TCategoria'), senza badare a maiuscole.
  PspDeclareMapping la crea (o la rifà da capo); PspDeclaredMapping dà nil se non c'è. Si dichiara
  prima di avviare il server. }
function PspDeclareMapping(const ClassName: string): TPspMapping;
function PspDeclaredMapping(const ClassName: string): TPspMapping;
procedure PspResetMappings;

{ PrezzoCent diventa prezzo_cent, Id id, CodiceIVA codice_iva. }
function PspColumnName(const PropertyName: string): string;
{ Vero se Name può stare com'è nel testo di un'istruzione SQL: una lettera o un trattino basso,
  poi lettere, cifre e trattini bassi; al più 63. }
function PspIsSqlName(const Name: string): Boolean;

implementation

constructor TPspOrmTexts.Create;
begin
  FByFault := TDictionary<string, string>.Create();
  FByFault.Add('to-remove', 'da togliere');
  FByFault.Add('word-criterion', 'criterio');
  FByFault.Add('word-order', 'ordinamento');
  FByFault.Add('word-group', 'raggruppamento');
  FByFault.Add('no-connection', 'non c''è una connessione alla base di dati di nome «%1»');
  FByFault.Add('no-statement', 'non è stata preparata nessuna istruzione');
  FByFault.Add('group-only-criteria', '%1: un gruppo di alternative (AnyOf) porta solo criteri: niente esempio, ordine, Fetch o altri gruppi');
  FByFault.Add('sum-not-number', '%1.%2: la proprietà «%3» di %4 non è un numero del tipo chiesto');
  FByFault.Add('path-too-deep', '%1: %2: «%3» attraversa più di un legame: se ne segue uno solo');
  FByFault.Add('path-no-link', '%1: %2: «%3»: la classe %4 non ha un oggetto legato «%5» (si dichiara con Reference)');
  FByFault.Add('path-through-list', '%1: %2: «%3» attraversa la lista «%4»: si attraversa solo un oggetto legato (Reference)');
  FByFault.Add('related-not-described', '%1.%2: la classe %3 non è fra quelle descritte dal generatore');
  FByFault.Add('related-no-table', '%1.%2: la classe %3 non dichiara una tabella');
  FByFault.Add('link-not-key-of', '%1.%2: il legame «%3» non è una proprietà intera o di testo con una colonna della classe %4');
  FByFault.Add('link-kind-of', '%1.%2: il legame «%3» della classe %4 e la chiave di %1 non sono dello stesso tipo (numero, testo)');
  FByFault.Add('link-kind', '%1.%2: il legame «%3» e la chiave della classe %4 non sono dello stesso tipo (numero, testo)');
  FByFault.Add('order-not-column', '%1.%2: l''ordine «%3» non è una proprietà con una colonna della classe %4');
  FByFault.Add('not-described', 'la classe %1 non è fra quelle descritte (nessuno ne conosce le proprietà)');
  FByFault.Add('bad-table-name', '%1: «%2» non è il nome di una tabella (lettere, cifre e trattini bassi)');
  FByFault.Add('no-database', '%1: manca la base di dati della tabella %2 (Database nel metodo Mapping, db nel file del sito)');
  FByFault.Add('no-such-property', '%1: la classe non ha una proprietà «%2» da conservare');
  FByFault.Add('read-only-column', '%1: la proprietà «%2» è di sola lettura, non può avere una colonna');
  FByFault.Add('unstorable-type', '%1: la proprietà «%2» è di un tipo che non si conserva in una colonna: va esclusa (Skip)');
  FByFault.Add('bad-column-name', '%1: «%2» (proprietà %3) non è il nome di una colonna (lettere, cifre e trattini bassi)');
  FByFault.Add('same-column', '%1: le proprietà «%2» e «%3» hanno la stessa colonna, %4');
  FByFault.Add('key-not-writable', '%1: la chiave «%2» non è una proprietà scrivibile della classe');
  FByFault.Add('no-such-link', '%1: la classe non ha una proprietà «%2» che sia un oggetto o una lista di oggetti del sito');
  FByFault.Add('object-not-list', '%1: la proprietà «%2» è un oggetto, non una lista: si dichiara con Reference');
  FByFault.Add('list-not-object', '%1: la proprietà «%2» è una lista, non un oggetto: si dichiara con Children');
  FByFault.Add('link-read-only', '%1: la proprietà «%2» è di sola lettura: il DAO non potrebbe riempirla');
  FByFault.Add('reference-cascade', '%1.%2: per un oggetto legato (Reference) la cascata è solo «save»: togliere una riga non toglie quella a cui punta');
  FByFault.Add('orphans-need-list', '%1.%2: «orphans» vale per una lista (Children) dichiarata con cascade');
  FByFault.Add('link-not-key', '%1.%2: il legame «%3» non è una proprietà intera o di testo con una colonna della classe');
  FByFault.Add('key-nullable', '%1: la chiave «%2» non può essere NULL');
  FByFault.Add('bad-through', '%1.%2: la tabella di mezzo e le sue due colonne devono essere nomi SQL (lettere, cifre e trattini bassi)');
  FByFault.Add('through-no-cascade', '%1.%2: una lista molti a molti non ha cascata: i suoi elementi non si scrivono mai');
  FByFault.Add('through-item-unsaved', '%1.%2: nella lista c''è un oggetto %3 che non ha ancora una riga: va salvato prima di Flush');
  FByFault.Add('hql-syntax', 'query, colonna %1: atteso %2, trovato %3');
  FByFault.Add('hql-word-end', 'la fine della query');
  FByFault.Add('hql-word-text', 'un testo fra apici');
  FByFault.Add('hql-word-number', 'un numero di al più 18 cifre');
  FByFault.Add('hql-word-quote', 'l''apice che chiude');
  FByFault.Add('hql-word-param', 'il nome di un parametro');
  FByFault.Add('hql-word-query', 'una parola della query');
  FByFault.Add('hql-word-comment', 'la fine del commento («*/»)');
  FByFault.Add('hql-word-escape', 'un testo fra apici o un parametro');
  FByFault.Add('hql-word-rows', 'un numero intero o un parametro');
  FByFault.Add('hql-word-value', 'un valore (una proprietà, un numero, un testo, un parametro)');
  FByFault.Add('hql-word-name', 'il nome di una proprietà');
  FByFault.Add('hql-word-class', 'il nome di una classe');
  FByFault.Add('hql-word-alias', 'un alias');
  FByFault.Add('hql-word-sub', 'una sottoquery («select … from …»)');
  FByFault.Add('hql-word-no-fetch', 'una join senza «fetch» (una sottoquery non dà oggetti)');
  FByFault.Add('hql-sub-one', 'query, colonna %1: una sottoquery usata come valore sceglie un valore solo («select x from …»)');
  FByFault.Add('hql-sub-no-table', 'query, colonna %1: la classe «%2» della sottoquery non ha una tabella');
  FByFault.Add('hql-sub-database', 'query, colonna %1: la classe «%2» della sottoquery sta in un''altra base di dati');
  FByFault.Add('hql-sub-filter', 'un filtro fisso non può avere una sottoquery: va scritta in una formula');
  FByFault.Add('hql-wrong-class', '%1: la query parla di %2, non di %3');
  FByFault.Add('hql-no-property', 'query, colonna %1: la classe %2 non ha una proprietà «%3»');
  FByFault.Add('hql-through-list', 'query, colonna %1: «%2» è una lista: un punto non la attraversa (ci vuole una join)');
  FByFault.Add('hql-entity-path', 'query, colonna %1: «%2» è un oggetto legato, non un valore: va detta una sua proprietà');
  FByFault.Add('hql-type', 'query, colonna %1: %2 e %3 non vanno insieme');
  FByFault.Add('hql-not-condition', 'query, colonna %1: qui ci vuole una condizione (un confronto, like, in, between, is null)');
  FByFault.Add('hql-not-value', 'query, colonna %1: qui ci vuole un valore, non una condizione');
  FByFault.Add('hql-null-compare', 'query, colonna %1: null si prova con «is null» e «is not null»');
  FByFault.Add('hql-unknown-function', 'query, colonna %1: funzione sconosciuta «%2» (ci sono %3)');
  FByFault.Add('hql-one-character', 'query, colonna %1: «%2» vuole qui un carattere solo');
  FByFault.Add('hql-arguments', 'query, colonna %1: %2 vuole %3');
  FByFault.Add('hql-alias-twice', 'query, colonna %1: l''alias «%2» è già preso');
  FByFault.Add('hql-join-value', 'query, colonna %1: «%2» non è un oggetto legato né una lista: non si può fare una join');
  FByFault.Add('hql-fetch-list', 'query, colonna %1: la lista «%2» si carica con «join fetch» solo dalla classe della query, e senza «with»');
  FByFault.Add('hql-fetch-with', 'query, colonna %1: «join fetch» di «%2» non vuole una condizione: lascerebbe vuoto un legame che c''è (va scritta in «where»)');
  FByFault.Add('hql-fetch-right', 'query, colonna %1: «right join» non va con «fetch»: un oggetto senza padrone non ha dove stare (ci vuole «left join fetch»)');
  FByFault.Add('hql-fetch-select', 'query, colonna %1: «join fetch» vale per una query che dà gli oggetti della sua classe: qui «select» ne sceglie altri');
  FByFault.Add('hql-right-root', 'query, colonna %1: «right join» dopo una virgola: le classi prima vanno unite con «join … on» o «cross join»');
  FByFault.Add('hql-join-on', 'query, colonna %1: una join con la classe «%2» vuole una condizione («on …»), oppure «cross join»');
  FByFault.Add('hql-ambiguous', 'query, colonna %1: «%2» è una proprietà di più classi della query (%3): va scritto davanti il suo alias');
  FByFault.Add('hql-class-no-table', 'query, colonna %1: la classe «%2» non ha una tabella');
  FByFault.Add('hql-class-database', 'query, colonna %1: la classe «%2» non sta nella base di dati della classe %3: una query legge una base sola');
  FByFault.Add('hql-fetch-parent', 'query, colonna %1: «join fetch» parte dalla classe della query o da un oggetto caricato prima');
  FByFault.Add('hql-sub-many', 'query, colonna %1: la sottoquery sceglie %3 valori, e si confronta con %2');
  FByFault.Add('hql-sub-limit', 'su MySQL e MariaDB una sottoquery con un «limit» dopo «in», «all» o «any» (o con «nulls first» o «nulls last» su una «union») non può nominare la query di fuori: qui nomina %1');
  FByFault.Add('hql-elements', 'query, colonna %1: «elements()» va dopo «in», «exists», «all», «any», oppure da solo dentro «max()» e «min()»');
  FByFault.Add('hql-tuple-place', 'query, colonna %1: più valori fra parentesi si confrontano con altrettanti, o vanno davanti a «in»');
  FByFault.Add('hql-tuple-size', 'query, colonna %1: %2 valori confrontati con %3');
  FByFault.Add('hql-group-position', 'query, colonna %1: «group by %2»: un numero qui è la posizione, da 1, di ciò che si sceglie, che non può essere un conto, una somma e simili');
  FByFault.Add('hql-set-all', 'query, colonna %1: «%2 all» non c''è: SQLite non lo ha');
  FByFault.Add('hql-set-mixed', 'query, colonna %1: «%2» e «%3» uno dopo l''altro: quale viene prima si dice con le parentesi');
  FByFault.Add('hql-set-size', 'query, colonna %1: le query messe insieme scelgono tanti valori quanti la prima: lei ne ha %2, questa %3');
  FByFault.Add('hql-set-order', 'query, colonna %1: più query messe insieme si ordinano per ciò che sceglie la prima: il suo nome, la sua posizione, o una proprietà di un oggetto');
  FByFault.Add('hql-set-fetch', 'query, colonna %1: «join fetch» non va con «union», «intersect» ed «except»');
  FByFault.Add('hql-not-list', 'query, colonna %1: qui ci vuole una lista (alias.Lista)');
  FByFault.Add('hql-aggregate-where', 'query, colonna %1: %2 non sta in «where» né in una join: va in «select», «having», «order by»');
  FByFault.Add('hql-not-entities', '%1: la query sceglie valori, non oggetti: si legge con Rows o FirstRow');
  FByFault.Add('hql-not-values', '%1: la query dà oggetti, non valori: si legge con List o First');
  FByFault.Add('hql-count-grouped', '%1: Count vale per una query che dà oggetti, da soli o con valori accanto: questa sceglie solo valori');
  FByFault.Add('hql-distinct-order', 'query, colonna %1: con «select distinct» l''ordine è una proprietà degli oggetti scelti, o di uno a cui sono legati: %2 può averne più d''uno per ciascuno (ci vuole «group by», con l''ordine per il suo min o max)');
  FByFault.Add('hql-change', '%1: la query è un «update» o un «delete»: si esegue con Execute, e non ha righe da leggere, da contare o da limitare');
  FByFault.Add('hql-not-change', '%1: Execute vale per un «update» o un «delete»: questa query si legge con List, First, Rows o FirstRow');
  FByFault.Add('hql-change-pending', '%1.Execute: %2 ha cambiamenti non ancora scritti, e la sessione sta per dimenticarlo: prima Flush, oppure tutto in una transazione');
  FByFault.Add('hql-set-path', 'query, colonna %1: «set %2»: si cambia una proprietà o un oggetto legato della classe stessa');
  FByFault.Add('hql-set-key', 'query, colonna %1: «%2» è la chiave: non si cambia');
  FByFault.Add('hql-set-computed', 'query, colonna %1: «%2» è calcolata (Formula): non si può scrivere');
  FByFault.Add('hql-set-twice', 'query, colonna %1: «%2» è cambiata più d''una volta');
  FByFault.Add('hql-no-version', 'query, colonna %1: «update versioned»: la classe %2 non ha una versione');
  FByFault.Add('hql-row-object', 'il valore %1 della riga non è un oggetto');
  FByFault.Add('hql-row-name', 'la riga non ha un valore di nome «%1»');
  FByFault.Add('named-query', '%1: la query «%2»: %3');
  FByFault.Add('no-named-query', '%1.NamedQuery: la classe %2 non dichiara una query «%3» (NamedQuery nel metodo Mapping, <query> nel file del sito)');
  FByFault.Add('where-filter', '%1: il filtro fisso «%2»: %3');
  FByFault.Add('where-own', 'un filtro fisso guarda solo le proprietà della sua classe, non attraverso un legame');
  FByFault.Add('where-value', 'in un filtro fisso un valore è un numero intero, true o false: ogni altro è un parametro (:nome), dato una volta per richiesta');
  FByFault.Add('where-refused', '«%1» non ha posto in un filtro fisso');
  FByFault.Add('formula-param', 'formula: il parametro «%1» non ha un valore (si dà una volta per richiesta: FormulaInteger, FormulaText, FormulaDate)');
  FByFault.Add('formula-not-stored', '%1: «%2» è calcolata (Formula): non può essere la chiave né la colonna di un legame');
  FByFault.Add('length-not-text', '%1: la proprietà «%2» ha una lunghezza, ma la sua colonna non è un testo');
  FByFault.Add('length-too-short', '%1: la lunghezza della proprietà «%2» dev''essere almeno 1 (è %3)');
  FByFault.Add('constraint-computed', '%1: «%2» è calcolata (Formula): non ha una colonna a cui dare una lunghezza, «not null» o «unique»');
  FByFault.Add('foreign-key-not-link', '%1: chiave esterna: «%2» non è un legame dichiarato con Reference, Children o ManyToMany');
  FByFault.Add('foreign-key-database', '%1.%2: una chiave esterna non esce dalla sua base: %1 sta in «%3», %4 in «%5»');
  FByFault.Add('schema-no-table', '%1: nella base «%2» manca la tabella %3');
  FByFault.Add('schema-no-middle', '%1: nella base «%2» manca la tabella %3 (la tabella di mezzo del legame)');
  FByFault.Add('schema-no-column', '%1: nella tabella %3 della base «%2» manca la colonna %4');
  FByFault.Add('schema-no-columns', '%1: nella tabella %3 della base «%2» mancano le colonne %4');
  FByFault.Add('schema-not-entity', 'schema: «%1» non è una classe conservata (nessuno la descrive, o non dichiara una tabella)');
  FByFault.Add('schema-two-types', 'schema: la colonna %2 della tabella %1 è %3 per una classe e %4 per un''altra');
  FByFault.Add('session-no-class', 'la sessione non conosce la classe «%1»: nessuno la descrive');
  FByFault.Add('hql-unknown-class', 'query, colonna %1: non c''è una classe «%2»');
  FByFault.Add('hql-param-unknown', 'la query non ha un parametro «:%1»');
  FByFault.Add('hql-list-param', 'query, colonna %1: il parametro «:%2» è una lista: va solo dopo «in»');
  FByFault.Add('hql-escape', 'query, colonna %1: dopo «escape» va un carattere solo, e con «ilike» non una lettera');
  FByFault.Add('hql-order-position', 'query, colonna %1: «order by %2»: un numero qui è la posizione, da 1, di ciò che si sceglie');
  FByFault.Add('hql-param-missing', 'il parametro «:%1» della query non ha un valore');
  FByFault.Add('hql-kind-text', 'un testo');
  FByFault.Add('hql-kind-integer', 'un intero');
  FByFault.Add('hql-kind-float', 'un numero con decimali');
  FByFault.Add('hql-kind-boolean', 'un Boolean');
  FByFault.Add('hql-kind-date', 'una data');
  FByFault.Add('hql-kind-time', 'un''ora');
  FByFault.Add('hql-kind-datetime', 'una data con ora');
  FByFault.Add('hql-kind-instant', 'un istante');
  FByFault.Add('hql-kind-other', 'un valore di un altro tipo');
  FByFault.Add('hql-one-text', 'un testo');
  FByFault.Add('hql-two-or-more', 'due o più valori');
  FByFault.Add('boolean-texts', '%1: «%2» è conservata come testo: dev''essere un Boolean, con due testi diversi e non vuoti');
  FByFault.Add('read-only-class', '%1 si legge soltanto: %2 è rifiutato');
  FByFault.Add('version-not-integer', '%1: la versione «%2» dev''essere una colonna intera, non la chiave, mai NULL');
  FByFault.Add('converter-not', '%1: il convertitore della proprietà «%2» non è un TOrmConverter');
  FByFault.Add('converter-kind', '%1: il convertitore della proprietà «%2» deve dare una colonna di un tipo semplice');
  FByFault.Add('converter-and-texts', '%1: la proprietà «%2» ha un convertitore e i due testi di un Boolean: o l''uno o gli altri');
  FByFault.Add('enum-not', '%1: la proprietà «%2» non è di un tipo enumerato: EnumByName ed EnumByNumber sono per quelle');
  FByFault.Add('enum-unknown', '%1: «%3» non è un valore della proprietà «%2»');
  FByFault.Add('key-kind', '%1: la chiave «%2» dev''essere un numero intero o un testo');
  FByFault.Add('key-missing', '%1: la chiave «%2» è un testo e la dà il programma: è vuota');
  FByFault.Add('key-is-text', '%1.%2: la chiave della classe è un testo: il metodo è %2ByText');
  FByFault.Add('key-is-integer', '%1.%2: la chiave della classe è un numero: il metodo è quello senza «ByText»');
  FByFault.Add('dao-no-table', '%1: la classe %2 non dichiara una tabella (il metodo Mapping, o <entity> nel file del sito)');
  FByFault.Add('no-entity', '%1.%2: manca l''oggetto');
  FByFault.Add('other-class', '%1.%2: questo DAO conserva %3, non %4');
  FByFault.Add('no-column-for', '%1: %2: la classe %3 non ha una colonna per la proprietà «%4»');
  FByFault.Add('criterion-type', '%1: il criterio sulla proprietà «%2» di %3 ha un valore di un altro tipo');
  FByFault.Add('text-only-compare', '%1: «contiene» e «comincia con» valgono solo per i testi, non per la proprietà «%2» di %3');
  FByFault.Add('negative-range', '%1.FindSome: righe da saltare e da prendere non possono essere negative');
  FByFault.Add('no-list-declared', '%1.%2: la classe %3 non dichiara una lista «%4» (Children nel metodo Mapping, <children> nel file del sito)');
  FByFault.Add('no-reference-declared', '%1.%2: la classe %3 non dichiara un oggetto legato «%4» (Reference nel metodo Mapping, <reference> nel file del sito)');
  FByFault.Add('list-not-empty', '%1.LoadChildren: la lista «%2» di %3 ha già degli elementi: si carica in un oggetto appena letto');
  FByFault.Add('key-changed', '%1: la chiave di un oggetto seguito non si cambia (era %2)');
  FByFault.Add('row-gone', '%1: la riga con %2 = %3 non c''è più: ciò che è cambiato nell''oggetto non si può scrivere');
  FByFault.Add('list-item-clash', '%1.%2: nella lista c''è un oggetto %3 con la chiave %4, ma la sessione ne segue già un altro per quella riga');
  FByFault.Add('not-managed', '%1.%2: l''oggetto non è seguito dalla sessione (lo è quello che viene da Find, Require, Query)');
  FByFault.Add('no-row', '%1: nessuna riga con %2 = %3');
  FByFault.Add('row-stale', '%1: la riga con %2 = %3 è stata scritta da qualcun altro dopo la lettura (aveva la versione %4)');
  FByFault.Add('already-managed', '%1.Persist: l''oggetto è già seguito dalla sessione: ciò che cambia lo scrive Flush');
  FByFault.Add('persist-clash', '%1.Persist: la sessione segue già un altro oggetto per la riga %2');
  FByFault.Add('bad-cascade', 'cascade «%1»: vale «save» oppure «all»');
  FByFault.Add('cascade-undeclared', 'cascade: «%1» non è dichiarata con Reference o Children');
  FByFault.Add('orphans-undeclared', 'orphans: «%1» non è dichiarata con Children');
end;

function TPspOrmTexts.Compose(const Fault: string; Parts: TList<String>): string;
var
  Template: string;
begin
  Result := '';
  if FByFault.TryGetValue(Fault, Template) then
    Result := OrmFill(Template, Parts);
end;

function PspDeclareMapping(const ClassName: string): TPspMapping;
begin
  Result := OrmDeclareMapping(ClassName);
end;

function PspDeclaredMapping(const ClassName: string): TPspMapping;
begin
  Result := OrmDeclaredMapping(ClassName);
end;

procedure PspResetMappings;
begin
  OrmResetMappings();
end;

function PspColumnName(const PropertyName: string): string;
begin
  Result := OrmColumnName(PropertyName);
end;

function PspIsSqlName(const Name: string): Boolean;
begin
  Result := OrmIsSqlName(Name);
end;

initialization
  OrmUseTexts(TPspOrmTexts.Create());

end.
