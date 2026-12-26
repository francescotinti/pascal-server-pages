{ La scheda tecnica di un prodotto: le sue caratteristiche («Materiale: ferro»), nell'ordine in cui
  si mostrano. TSchedaTecnica è il prodotto visto solo come padrone di quella lista: la lista sta
  nella sezione public, quindi è un legame per chi conserva (psporm), non per le viste né per il
  JSON. Come le due classi stanno nelle tabelle lo dice il file del sito (<entity>). }
unit schedatecnicamodel;

interface

uses
  SysUtils, Generics.Collections, pspbean;

type
  TCaratteristica = class(TPspBean)
  private
    FId, FProdottoId, FOrdine: Int;
    FNome, FValore: string;
  published
    property Id: Int read FId write FId;
    property ProdottoId: Int read FProdottoId write FProdottoId;
    property Ordine: Int read FOrdine write FOrdine;
    property Nome: string read FNome write FNome;
    property Valore: string read FValore write FValore;
  end;

  { Un'etichetta che un prodotto può avere («regalo», «fatto a mano»): una riga della tabella
    etichette. La stessa etichetta sta su più prodotti. }
  TEtichetta = class(TPspBean)
  private
    FId: Int;
    FNome: string;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
  end;

  TSchedaTecnica = class(TPspBean)
  private
    FId: Int;
    FVoci: TList<TCaratteristica>;
    FEtichette: TList<TEtichetta>;
  public
    { le etichette: un legame molti a molti (context.xml), attraverso la tabella prodotti_etichette }
    property Etichette: TList<TEtichetta> read FEtichette write FEtichette;
    { le caratteristiche: un legame con cascata (context.xml), che le viste non vedono }
    property Voci: TList<TCaratteristica> read FVoci write FVoci;
  published
    property Id: Int read FId write FId;
  end;

implementation

end.
