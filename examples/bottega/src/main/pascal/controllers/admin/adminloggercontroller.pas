{ I registri del programma visti dall'area riservata. GET /admin/logger: i logger creati finora,
  col livello di ognuno (Elenco); POST: cambia il livello di uno mentre il server gira (Cambia).
  Il cambio non tocca il file dei registri: vale finché il programma gira e fino alla prossima
  rilettura del file. Solo per l'amministratore (la zona «logger» non è di nessun altro ruolo).
  L'idea è la pagina dei livelli di openutils-log4j (Log4jConfigurationServlet). }
unit adminloggercontroller;

interface

uses
  basecontroller, admincontroller;

type
  TAdminLoggerController = class(TAdminController)
  private
    procedure MostraElenco;
  published
    procedure Elenco;
    procedure Cambia(const Logger, Livello: string);
  end;

implementation

uses
  SysUtils, Generics.Collections, pspform, psplog, opzionimodel;

{ L'elenco viaggia nell'oggetto delle scelte: il codice è il nome del logger, il nome il livello
  in vigore, la nota il livello suo (vuota se lo prende da sopra). Dove scrive sta nel modulo. }
procedure TAdminLoggerController.MostraElenco;
var
  Elenco: TOpzioni;
  Dati: TPspForm;
  Tutti: TList<TPspLoggerInfo>;
  Indice: Int;
  Scrive: string;
begin
  Elenco := TOpzioni(Bean('Ruoli'));
  Dati := TPspForm(Bean('Modulo'));
  Tutti := PspLogLoggers();
  for Indice := 0 to Tutti.Count - 1 do
  begin
    Elenco.Aggiungi(Tutti[Indice].Name, Tutti[Indice].Level, Tutti[Indice].OwnLevel, 0);
    Scrive := Tutti[Indice].Appenders;
    if (Scrive <> '') and Tutti[Indice].Additive and (Indice > 0) then
      Scrive := Scrive + ', e dove scrive chi sta sopra'
    else if (Scrive = '') and not Tutti[Indice].Additive then
      Scrive := 'da nessuna parte'
    else if Scrive = '' then
      Scrive := 'dove scrive chi sta sopra';
    Dati.SetValue('scrive-' + IntToStr(Indice), Scrive);
  end;
  Mostra('Logger', 'admin/logger');
end;

procedure TAdminLoggerController.Elenco;
begin
  MostraElenco();
end;

procedure TAdminLoggerController.Cambia(const Logger, Livello: string);
var
  Motivo, Detto: string;
begin
  Motivo := '';
  if PspLogSetLevel(Trim(Logger), Livello, Chi().Nome, Motivo) then
  begin
    Detto := LowerCase(Trim(Livello));
    if Detto = '' then
      Detto := 'da sopra';
    Registra('logger.livello', Trim(Logger), Detto);
    Flash('avviso', 'Livello di ' + Trim(Logger) + ': ' + Detto + '. Vale finché il server gira e fino alla prossima rilettura del file dei registri.');
  end
  else
    Flash('avviso', 'Livello non cambiato: ' + Motivo + '.');
  Redirect('/admin/logger');
end;

end.
