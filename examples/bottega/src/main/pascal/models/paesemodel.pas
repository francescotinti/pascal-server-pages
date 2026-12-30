{ Un paese servito: una riga della tabella paesi. La chiave è il codice (IT, FR), un testo che dà
  il sito e non la base (context.xml: key="Codice"). Un'entità che il sito legge e basta: la zona
  di consegna la usa TSpedizioneDao, il nome lo mostra l'ordine (il legame TOrdine.Nazione). }
unit paesemodel;

interface

uses
  SysUtils, pspbean;

type
  TPaese = class(TPspBean)
  private
    FCodice, FNome, FZona: string;
  published
    property Codice: string read FCodice write FCodice;
    property Nome: string read FNome write FNome;
    { la zona di consegna (IT, UE, MONDO): le tariffe sono per zona }
    property Zona: string read FZona write FZona;
  end;

implementation

end.
