{ Ciò che ogni DAO ha: la sessione della base di dati su cui lavora e, da TPspDao, la riga
  corrente messa in un model (MapRow), le transazioni (InTransaction) e gli errori della base
  in una forma sola (EPspDataError). I DAO sono l'unico posto dove c'è SQL; riempiono i model e
  non sanno nulla di richieste, sessioni e viste. }
unit basedao;

interface

uses
  SysUtils, DateUtils, pspdao;

const
  { il nome della base, come è dato al server con --db=bottega=… }
  BASE = 'bottega';

type
  { Si crea con Create(Db): la sessione è quella della richiesta in corso (il Db del
    controller), e il DAO vive quanto lei. }
  TBaseDao = class(TPspDao)
  protected
    { Le date sono quelle di Blaise (DateUtils), nell'ora del posto; alla base vanno con
      ParamDate e ParamDateTime, e tornano con FieldDate e FieldDateTime. }
    function Oggi: TDate;
    { Senza frazioni di secondo: nella base resta «2026-12-19 18:05:09». }
    function Adesso: TDateTime;
    function FraMinuti(Minuti: Int): TDateTime;
    { La colonna come data e ora; la data zero (anno 0) se è nulla o vuota. }
    function MomentoDi(const Colonna: string): TDateTime;
    { I primi MaxLength byte di Text, senza lasciare mezzo carattere in fondo: PostgreSQL e MySQL
      rifiutano un testo che non è UTF-8 intero. }
    function ShortenedText(const Text: string; MaxLength: Int): string;
  end;

implementation

function TBaseDao.Oggi: TDate;
begin
  Result := LocalNow(SystemOffset()).Date;
end;

function TBaseDao.Adesso: TDateTime;
begin
  Result := LocalNow(SystemOffset());
  Result.Time.Nanosecond := 0;
end;

function TBaseDao.FraMinuti(Minuti: Int): TDateTime;
var
  Ora: TDateTime;
begin
  { il conto passa per un istante: qui l'ora del posto fa da ora universale, e torna tale }
  Ora := Adesso();
  Result := MakeInstantUtc(Ora.Date, Ora.Time).AddDuration(MakeDurationSeconds(Int64(Minuti) * 60)).ToUtcDateTime();
end;

function TBaseDao.MomentoDi(const Colonna: string): TDateTime;
begin
  Result := MakeDateTime(MakeDate(0, 0, 0), MakeTime(0, 0, 0));
  if not Db().FieldIsNull(Colonna) and (Db().Field(Colonna) <> '') then
    Result := Db().FieldDateTime(Colonna);
end;

function TBaseDao.ShortenedText(const Text: string; MaxLength: Int): string;
var
  TextEnd: Int;
begin
  if Length(Text) <= MaxLength then
    Exit(Text);
  { il primo byte lasciato fuori è a metà di un carattere (10xxxxxx): si torna al suo inizio }
  TextEnd := MaxLength;
  while (TextEnd > 0) and ((Text[TextEnd] and 192) = 128) do
    TextEnd := TextEnd - 1;
  Result := Copy(Text, 0, TextEnd);
end;

end.
