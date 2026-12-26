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
  FByFault.Add('group-only-criteria', '%1: un gruppo di alternative (AnyOf) porta solo criteri: niente esempio, ordine, Fetch o altri gruppi');
  FByFault.Add('sum-not-number', '%1.%2: la proprietà «%3» di %4 non è un numero del tipo chiesto');
  FByFault.Add('path-too-deep', '%1: %2: «%3» attraversa più di un legame: se ne segue uno solo');
  FByFault.Add('path-no-link', '%1: %2: «%3»: la classe %4 non ha un oggetto legato «%5» (si dichiara con Reference)');
  FByFault.Add('path-through-list', '%1: %2: «%3» attraversa la lista «%4»: si attraversa solo un oggetto legato (Reference)');
  FByFault.Add('related-not-described', '%1.%2: la classe %3 non è fra quelle descritte dal generatore');
  FByFault.Add('related-no-table', '%1.%2: la classe %3 non dichiara una tabella');
  FByFault.Add('link-not-integer-of', '%1.%2: il legame «%3» non è una proprietà intera con una colonna della classe %4');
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
  FByFault.Add('link-not-integer', '%1.%2: il legame «%3» non è una proprietà intera con una colonna della classe');
  FByFault.Add('key-nullable', '%1: la chiave «%2» non può essere NULL');
  FByFault.Add('bad-through', '%1.%2: la tabella di mezzo e le sue due colonne devono essere nomi SQL (lettere, cifre e trattini bassi)');
  FByFault.Add('through-no-cascade', '%1.%2: una lista molti a molti non ha cascata: i suoi elementi non si scrivono mai');
  FByFault.Add('through-item-unsaved', '%1.%2: nella lista c''è un oggetto %3 che non ha ancora una riga: va salvato prima di Flush');
  FByFault.Add('boolean-texts', '%1: «%2» è conservata come testo: dev''essere un Boolean, con due testi diversi e non vuoti');
  FByFault.Add('read-only-class', '%1 si legge soltanto: %2 è rifiutato');
  FByFault.Add('version-not-integer', '%1: la versione «%2» dev''essere una colonna intera, non la chiave, mai NULL');
  FByFault.Add('key-not-integer', '%1: la chiave «%2» dev''essere un numero intero');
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
