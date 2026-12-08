unit AdminRegistroController;

{ GET /admin/registro: chi ha fatto che cosa nell'area riservata, dal più recente; solo per
  l'amministratore. ?utente= e ?gruppo= restringono l'elenco. }

{$mode objfpc}{$H+}

interface

uses
  BaseController, AdminController;

type
  TAdminRegistroController = class(TAdminController)
  protected
    procedure Get; override;
  end;

implementation

uses
  SysUtils, pspform, psptable, pspengine, ModelBase, OpzioniModel;

const
  RIGHE_PER_PAGINA = 30;

procedure TAdminRegistroController.Get;
var
  Tabella: TPspTable;
  Gruppi: TOpzioni;
  Dati: TPspForm;
  Utente, Gruppo, Indirizzo, Quando, UtenteNome, Azione, Oggetto, Dettaglio, Da: string;
  Indice, Riga: Integer;
begin
  { i due filtri vengono dall'indirizzo: il gruppo vale solo se è uno di quelli noti, il nome
    viaggia soltanto come parametro di un'istruzione }
  Utente := Copy(LowerCase(Trim(QueryString('utente'))), 1, 40);
  Gruppo := '';
  { l'elenco di scelte è lo stesso oggetto che altrove porta i ruoli: qui porta i gruppi }
  Gruppi := TOpzioni(Bean('Ruoli'));
  for Indice := 0 to High(GRUPPI_REGISTRO) do
  begin
    Gruppi.Aggiungi(GRUPPI_REGISTRO[Indice], GRUPPI_REGISTRO[Indice], '', 0);
    if QueryString('gruppo') = GRUPPI_REGISTRO[Indice] then
      Gruppo := GRUPPI_REGISTRO[Indice];
  end;
  Gruppi.Scelta := Gruppo;
  Dati := TPspForm(Bean('Modulo'));
  Dati.SetValue('utente', Utente);
  Indirizzo := '/admin/registro';
  if (Utente <> '') or (Gruppo <> '') then
    Indirizzo := Indirizzo + '?utente=' + PspUrlEncode(Utente) + '&gruppo=' + Gruppo;
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup(Indirizzo, RIGHE_PER_PAGINA);
  Tabella.AddColumn('quando', 'Quando', False);
  Tabella.AddColumn('chi', 'Chi', False);
  Tabella.AddColumn('azione', 'Azione', False);
  Tabella.AddColumn('oggetto', 'Su che cosa', False);
  Tabella.AddColumn('dettaglio', 'Dettaglio', False);
  Tabella.AddColumn('da', 'Da', False);
  Tabella.ReadRequest('quando');
  Tabella.Total := Registro.Quante(Utente, Gruppo);
  Registro.Elenco(Utente, Gruppo, Tabella.Offset, Tabella.PageSize);
  while Registro.Prossima(Quando, UtenteNome, Azione, Oggetto, Dettaglio, Da) do
  begin
    Riga := Tabella.AddRow;
    Tabella.SetCell(Riga, 'quando', Quando);
    Tabella.SetCell(Riga, 'chi', UtenteNome);
    Tabella.SetCell(Riga, 'azione', Azione);
    Tabella.SetCell(Riga, 'oggetto', Oggetto);
    Tabella.SetCell(Riga, 'dettaglio', Dettaglio);
    Tabella.SetCell(Riga, 'da', Da);
  end;
  Mostra('Registro', 'admin/registro');
end;

end.
