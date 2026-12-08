unit NotaModel;

{ Un appunto. Le proprietà published sono ciò che le viste vedono, e ciò che il DAO riempie
  dalle colonne con lo stesso nome. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

type
  TNota = class(TPspBean)
  private
    FId: Integer;
    FTitolo, FTesto, FCreata: string;
  published
    property Id: Integer read FId write FId;
    property Titolo: string read FTitolo write FTitolo;
    property Testo: string read FTesto write FTesto;
    property Creata: string read FCreata write FCreata;
  end;

implementation

end.
