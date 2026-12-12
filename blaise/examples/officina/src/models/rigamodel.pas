{ Una riga del carrello. }
unit rigamodel;

interface

uses
  pspbean;

type
  TRiga = class(TPspBean)
  private
    FId, FQuanti, FPrezzo, FGiacenza: Int;
    FNome, FIndirizzo: string;
    function GetImporto: Int;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    property Indirizzo: string read FIndirizzo write FIndirizzo;
    property Quanti: Int read FQuanti write FQuanti;
    property Prezzo: Int read FPrezzo write FPrezzo;
    property Giacenza: Int read FGiacenza write FGiacenza;
    property Importo: Int read GetImporto;
  end;

implementation

function TRiga.GetImporto: Int;
begin
  Result := FQuanti * FPrezzo;
end;

end.
