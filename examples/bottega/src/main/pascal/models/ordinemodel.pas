{ Un ordine e le sue righe. TOrdine è insieme l'entità (una riga della tabella ordini: come sta
  nella tabella lo dice il suo metodo Mapping, e la legge l'ORM in ordinedao) e ciò che le viste
  mostrano: alle viste arriva dentro TRicevuta. Le righe sono un legame (una lista di TRigaOrdine). }
unit ordinemodel;

interface

uses
  SysUtils, Generics.Collections, DateUtils, pspbean, pspmapping;

const
  { i dati del cliente raccolti dal checkout }
  CAMPI_CLIENTE: array[0..9] of string = ('nome', 'cognome', 'email', 'telefono', 'indirizzo', 'cap', 'citta',
    'provincia', 'paese', 'note');
  (* il nome del paese, dalla tabella dei paesi; il codice stesso se quel paese non c'è più *)
  NOME_DEL_PAESE = 'coalesce((select paesi.nome from paesi where paesi.codice = {alias}.paese), {alias}.paese)';

type
  { Una riga di un ordine: il prodotto com'era quel giorno (nome e prezzo restano anche se cambiano). }
  TRigaOrdine = class(TPspBean)
  private
    FId, FOrdineId, FProdottoId, FQuanti, FPrezzoCent: Int;
    FNome: string;
  published
    property Id: Int read FId write FId;
    property OrdineId: Int read FOrdineId write FOrdineId;
    property ProdottoId: Int read FProdottoId write FProdottoId;
    property Nome: string read FNome write FNome;
    property Quanti: Int read FQuanti write FQuanti;
    property PrezzoCent: Int read FPrezzoCent write FPrezzoCent;
  end;

  TOrdine = class(TPspBean)
  private
    FId: Int;
    FCreato: TDateTime;
    FCodice, FStato, FEmail, FSpedizione, FPagamento: string;
    FNome, FCognome, FTelefono, FIndirizzo, FCap, FCitta, FProvincia, FPaese, FNote, FPaeseNome: string;
    FSpedizioneCent, FSupplementoCent, FMerceCent, FTotaleCent: Int;
    FVoci: TList<TRigaOrdine>;
    function GetRighe: Int;
    function GetDestinatario: string;
    function GetRecapito: string;
    function Voce(Indice: Int): TRigaOrdine;
  public
    procedure Mapping(Into: TPspMapping); override;
    { conservati, non mostrati: le viste vedono Destinatario e Recapito, composti da questi }
    property Nome: string read FNome write FNome;
    property Cognome: string read FCognome write FCognome;
    property Telefono: string read FTelefono write FTelefono;
    property Indirizzo: string read FIndirizzo write FIndirizzo;
    property Cap: string read FCap write FCap;
    property Citta: string read FCitta write FCitta;
    property Provincia: string read FProvincia write FProvincia;
    { il codice del paese (IT); il nome lo calcola la base }
    property Paese: string read FPaese write FPaese;
    property PaeseNome: string read FPaeseNome write FPaeseNome;
    property Note: string read FNote write FNote;
    { le righe: un legame, caricato da chi legge un ordine intero (join fetch) }
    property Voci: TList<TRigaOrdine> read FVoci write FVoci;
  published
    function RigaNome(Indice: Int): string;
    function RigaQuanti(Indice: Int): Int;
    function RigaImporto(Indice: Int): Int;
    { quante righe; zero se non sono state caricate (l'elenco dell'area) }
    property Righe: Int read GetRighe;
    property Id: Int read FId write FId;
    property Codice: string read FCodice write FCodice;
    property Stato: string read FStato write FStato;
    property Creato: TDateTime read FCreato write FCreato;
    property Destinatario: string read GetDestinatario;
    property Recapito: string read GetRecapito;
    property Email: string read FEmail write FEmail;
    property Spedizione: string read FSpedizione write FSpedizione;
    property Pagamento: string read FPagamento write FPagamento;
    property SpedizioneCent: Int read FSpedizioneCent write FSpedizioneCent;
    property SupplementoCent: Int read FSupplementoCent write FSupplementoCent;
    property MerceCent: Int read FMerceCent write FMerceCent;
    property TotaleCent: Int read FTotaleCent write FTotaleCent;
  end;

  { L'ordine che una vista mostra (la pagina di ringraziamento, la scheda dell'area): il motore
    crea questo oggetto per la vista, il controller ci mette l'ordine letto. }
  TRicevuta = class(TPspBean)
  private
    FOrdine: TOrdine;
  public
    procedure Imposta(Letto: TOrdine);
  published
    function Ordine: TOrdine;
  end;

implementation

procedure TOrdine.Mapping(Into: TPspMapping);
begin
  Into.Table('ordini');
  { finché l'ordine non ha il suo codice la colonna resta NULL (è unica) }
  Into.EmptyIsNull('Codice');
  Into.Formula('PaeseNome', NOME_DEL_PAESE);
  { il legame: le righe hanno il numero dell'ordine in ordine_id, e si leggono nell'ordine in cui sono nate }
  Into.Children('Voci', 'OrdineId', 'Id');
  { la cascata: chi dà alla sessione un ordine nuovo le dà anche le sue righe }
  Into.Cascade('Voci', 'save');
end;

function TOrdine.GetRighe: Int;
begin
  Result := 0;
  if FVoci <> nil then
    Result := FVoci.Count;
end;

function TOrdine.GetDestinatario: string;
begin
  Result := FNome + ' ' + FCognome;
end;

function TOrdine.GetRecapito: string;
begin
  Result := FIndirizzo + ', ' + FCap + ' ' + FCitta;
  if FProvincia <> '' then
    Result := Result + ' (' + FProvincia + ')';
  Result := Result + ', ' + FPaeseNome;
end;

function TOrdine.Voce(Indice: Int): TRigaOrdine;
begin
  if (Indice < 0) or (Indice >= GetRighe()) then
    raise Exception.Create('Ordine: nessuna riga ' + IntToStr(Indice));
  Result := FVoci[Indice];
end;

function TOrdine.RigaNome(Indice: Int): string;
begin
  Result := Voce(Indice).Nome;
end;

function TOrdine.RigaQuanti(Indice: Int): Int;
begin
  Result := Voce(Indice).Quanti;
end;

function TOrdine.RigaImporto(Indice: Int): Int;
begin
  Result := Voce(Indice).Quanti * Voce(Indice).PrezzoCent;
end;

procedure TRicevuta.Imposta(Letto: TOrdine);
begin
  FOrdine := Letto;
end;

function TRicevuta.Ordine: TOrdine;
begin
  if FOrdine = nil then
    raise Exception.Create('Ricevuta: nessun ordine');
  Result := FOrdine;
end;

end.
