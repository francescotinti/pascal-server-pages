unit BaseDao;

{ Ciò che ogni DAO ha: la sessione della base di dati su cui lavora. I DAO sono l'unico posto
  dove c'è SQL; riempiono i model e non sanno nulla di richieste, sessioni e viste. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, pspdb;

const
  { il nome della base, come è dato al server con --db=bottega=… }
  BASE = 'bottega';

type
  TBaseDao = class
  private
    FDb: TPspDbSession;
  protected
    property Db: TPspDbSession read FDb;
    function Oggi: string;
  public
    { La sessione è quella della richiesta in corso (il Db del controller): il DAO vive quanto lei. }
    constructor Create(ADb: TPspDbSession);
  end;

implementation

constructor TBaseDao.Create(ADb: TPspDbSession);
begin
  inherited Create;
  FDb := ADb;
end;

function TBaseDao.Oggi: string;
begin
  Result := FormatDateTime('yyyy-mm-dd', Now);
end;

end.
