{ GET /admin/errori: le righe dei registri del programma finite nella base (avvisi ed errori),
  dalla più recente; solo per l'amministratore. ?livello= restringe l'elenco. Le righe le scrive
  l'appender Database dei registri (file dei registri, --log-config) nella tabella app_logs, che
  è del sito (migrazioni/014_app_logs.sql): senza quell'appender la tabella resta vuota. }
unit adminerroricontroller;

interface

uses
  basecontroller, admincontroller, applogdao;

type
  TAdminErroriController = class(TAdminController)
  private
    FRighe: TAppLogDao;
  protected
    procedure Get; override;
  published
    property Righe: TAppLogDao read FRighe write FRighe;
  end;

implementation

uses
  SysUtils, pspform, psptable, opzionimodel;

const
  RIGHE_PER_PAGINA = 30;
  LIVELLI: array[0..2] of string = ('WARN', 'ERROR', 'FATAL');

procedure TAdminErroriController.Get;
var
  Tabella: TPspTable;
  Scelte: TOpzioni;
  Scelto, Indirizzo, Quando, Livello, Logger, Richiesta, Messaggio: string;
  Indice, Riga: Int;
begin
  { il livello vale solo se è uno di quelli noti }
  Scelto := '';
  { l'elenco di scelte è lo stesso oggetto che altrove porta i ruoli: qui porta i livelli }
  Scelte := TOpzioni(Bean('Ruoli'));
  for Indice := 0 to High(LIVELLI) do
  begin
    Scelte.Aggiungi(LIVELLI[Indice], LowerCase(LIVELLI[Indice]), '', 0);
    if UpperCase(QueryString('livello')) = LIVELLI[Indice] then
      Scelto := LIVELLI[Indice];
  end;
  Scelte.Scelta := Scelto;
  Indirizzo := '/admin/errori';
  if Scelto <> '' then
    Indirizzo := Indirizzo + '?livello=' + LowerCase(Scelto);
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup(Indirizzo, RIGHE_PER_PAGINA);
  Tabella.AddColumn('quando', 'Quando', False);
  Tabella.AddColumn('livello', 'Livello', False);
  Tabella.AddColumn('logger', 'Chi scrive', False);
  Tabella.AddColumn('richiesta', 'Richiesta', False);
  Tabella.AddColumn('messaggio', 'Messaggio', False);
  Tabella.ReadRequest('quando');
  Tabella.Total := Righe.Quante(Scelto);
  Righe.Elenco(Scelto, Tabella.Offset, Tabella.PageSize);
  while Righe.Prossima(Quando, Livello, Logger, Richiesta, Messaggio) do
  begin
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'quando', Quando);
    Tabella.SetCell(Riga, 'livello', Livello);
    Tabella.SetCell(Riga, 'logger', Logger);
    Tabella.SetCell(Riga, 'richiesta', Richiesta);
    Tabella.SetCell(Riga, 'messaggio', Messaggio);
  end;
  Mostra('Errori', 'admin/errori');
end;

end.
