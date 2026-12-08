unit RigaModel;

{ Una riga del carrello. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

type
  TRiga = class(TPspBean)
  private
    FId, FQuanti, FPrezzo, FGiacenza: Integer;
    FNome, FIndirizzo: string;
    function GetImporto: Integer;
  published
    property Id: Integer read FId write FId;
    property Nome: string read FNome write FNome;
    property Indirizzo: string read FIndirizzo write FIndirizzo;
    property Quanti: Integer read FQuanti write FQuanti;
    property Prezzo: Integer read FPrezzo write FPrezzo;
    property Giacenza: Integer read FGiacenza write FGiacenza;
    property Importo: Integer read GetImporto;
  end;

implementation

function TRiga.GetImporto: Integer;
begin
  Result := FQuanti * FPrezzo;
end;

end.
