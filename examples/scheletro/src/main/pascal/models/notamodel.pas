{ Un appunto. Le proprietà published sono ciò che le viste vedono, e ciò che il DAO riempie
  dalle colonne con lo stesso nome. }
unit notamodel;

interface

uses
  DateUtils, pspbean;

type
  TNota = class(TPspBean)
  private
    FId: Int;
    FTitolo, FTesto: string;
    FCreata: TDateTime;
  published
    property Id: Int read FId write FId;
    property Titolo: string read FTitolo write FTitolo;
    property Testo: string read FTesto write FTesto;
    property Creata: TDateTime read FCreata write FCreata;
  end;

implementation

end.
