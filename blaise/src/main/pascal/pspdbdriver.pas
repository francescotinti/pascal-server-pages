{ Ciò che pspdb chiede a un motore di dati: una connessione e le sue istruzioni. Ogni motore
  (pspsqlite, psppg) ne dà la sua versione; pspdb non sa con quale parla.

  I valori di una riga si leggono come li classifica SQLite (intero, reale, testo, nullo): un
  motore con tipi veri dice in più, con ColumnDeclaredType, un nome di tipo che PspFieldKindOf
  di pspdb riconosce. }
unit pspdbdriver;

interface

uses
  SysUtils;

const
  DriverInteger = 1;
  DriverFloat = 2;
  DriverText = 3;
  DriverBlob = 4;
  DriverNull = 5;

type
  TPspDriverStatement = class
  public
    procedure Finalize; virtual; abstract;
    { La posizione del parametro :Name, senza badare a maiuscole e minuscole; 0 se non c'è. }
    function ParamIndex(const Name: string): Int; virtual; abstract;
    procedure BindText(Index: Int; const Value: string); virtual; abstract;
    procedure BindInteger(Index: Int; Value: Int64); virtual; abstract;
    procedure BindFloat(Index: Int; Value: Float64); virtual; abstract;
    { Un booleano: per SQLite è 0 o 1, un motore con tipi veri può volerlo dichiarato. }
    procedure BindBoolean(Index: Int; Value: Boolean); virtual; abstract;
    procedure BindNull(Index: Int); virtual; abstract;
    { Un passo: vero se c'è una riga da leggere, falso se l'istruzione è finita. }
    function Step: Boolean; virtual; abstract;
    function ColumnCount: Int; virtual; abstract;
    function ColumnName(Column: Int): string; virtual; abstract;
    function ColumnDeclaredType(Column: Int): string; virtual; abstract;
    { Il tipo del valore nella riga corrente: DriverInteger … DriverNull. }
    function ColumnType(Column: Int): Int; virtual; abstract;
    function ColumnText(Column: Int): string; virtual; abstract;
    function ColumnInteger(Column: Int): Int64; virtual; abstract;
    function ColumnFloat(Column: Int): Float64; virtual; abstract;
    { Per una colonna data: giorni da aggiungere al momento letto da ColumnText (frazioni di
      secondo, fuso orario). Zero per chi non ne ha. }
    function ColumnMomentShift(Column: Int): Float64; virtual;
  end;

  TPspDriverConnection = class
  public
    procedure Close; virtual; abstract;
    { Una o più istruzioni senza parametri e senza righe da leggere. }
    procedure Exec(const Sql: string); virtual; abstract;
    { Un'istruzione con parametri :nome; un errore di SQL può arrivare qui o al primo Step. }
    function Prepare(const Sql: string): TPspDriverStatement; virtual; abstract;
    { Le righe toccate dall'ultima istruzione eseguita. }
    function Changes: Int; virtual; abstract;
    { L'identificativo generato dall'ultimo insert; un'eccezione se non ce n'è stato uno. }
    function LastRowId: Int64; virtual; abstract;
  end;

implementation

function TPspDriverStatement.ColumnMomentShift(Column: Int): Float64;
begin
  Result := 0.0;
end;

end.
