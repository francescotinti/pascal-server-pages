{ Una tariffa di spedizione: una riga della tabella tariffe. Un'entità che il sito legge e basta
  (context.xml); il costo per un carrello lo calcola TSpedizioneDao. }
unit tariffamodel;

interface

uses
  SysUtils, pspbean;

type
  TTariffa = class(TPspBean)
  private
    FId, FBaseCent, FKgCent, FGratisDaCent, FGiorni: Int;
    FZona, FCodice, FNome, FDescrizione: string;
  published
    property Id: Int read FId write FId;
    { la zona di consegna (IT, IT-ISOLE, UE…) e il codice della tariffa in quella zona (standard…) }
    property Zona: string read FZona write FZona;
    property Codice: string read FCodice write FCodice;
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
    { il costo: una base, più un tanto per ogni chilo oltre il primo; gratis da una spesa in su (0: mai) }
    property BaseCent: Int read FBaseCent write FBaseCent;
    property KgCent: Int read FKgCent write FKgCent;
    property GratisDaCent: Int read FGratisDaCent write FGratisDaCent;
    property Giorni: Int read FGiorni write FGiorni;
  end;

implementation

end.
